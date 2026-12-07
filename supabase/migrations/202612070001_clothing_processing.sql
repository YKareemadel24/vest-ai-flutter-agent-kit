create table public.processing_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users on delete cascade,
  client_item_id uuid not null,
  idempotency_key uuid not null,
  original_path text not null,
  status text not null check (status in ('processing','failed','review_required','completed')),
  attempts integer not null check (attempts between 1 and 3),
  failure_code text,
  cutout_path text,
  thumbnail_path text,
  suggested_attributes jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id,idempotency_key),
  check (original_path=user_id::text||'/'||client_item_id::text||'/'||idempotency_key::text||'.png')
);
create index processing_jobs_item on public.processing_jobs(user_id,client_item_id);
alter table public.processing_jobs enable row level security;
revoke all on public.processing_jobs from public,anon,authenticated;
grant select on public.processing_jobs to authenticated;
create policy read_own_jobs on public.processing_jobs for select to authenticated
  using (user_id=(select auth.uid()));

-- One row per account serializes admissions and counts attempts across jobs,
-- including retries of yesterday's jobs. Clients cannot reset their budget.
create table public.processing_usage (
  user_id uuid primary key references auth.users on delete cascade,
  usage_day date not null,
  attempts integer not null check (attempts between 0 and 10)
);
alter table public.processing_usage enable row level security;
revoke all on public.processing_usage from public,anon,authenticated;
grant select,insert,update,delete on public.processing_jobs,public.processing_usage to service_role;

create function public.claim_clothing_job(owner_id uuid,item_id uuid,photo_key uuid,source_path text,
  retry boolean,processing_enabled boolean) returns jsonb
language plpgsql security invoker set search_path='' as $$
declare
  j public.processing_jobs;
  usage public.processing_usage;
  today date := (now() at time zone 'utc')::date;
  uploaded jsonb;
begin
  if source_path is distinct from (owner_id::text||'/'||item_id::text||'/'||photo_key::text||'.png') then
    return jsonb_build_object('error','storage_not_owned');
  end if;
  insert into public.processing_usage values (owner_id,today,0) on conflict do nothing;
  select * into strict usage from public.processing_usage where user_id=owner_id for update;
  select * into j from public.processing_jobs where user_id=owner_id and idempotency_key=photo_key for update;
  if found then
    if j.client_item_id<>item_id then return jsonb_build_object('error','idempotency_conflict'); end if;
    if not retry or j.status in ('review_required','completed') or
        (j.status='processing' and j.updated_at>now()-interval '2 minutes') then
      return jsonb_build_object('job',to_jsonb(j),'claimed',false);
    end if;
    if j.created_at<=now()-interval '1 day' then return jsonb_build_object('error','draft_expired'); end if;
    if j.attempts>=3 then return jsonb_build_object('error','attempts_exhausted'); end if;
  end if;
  if not processing_enabled then return jsonb_build_object('error','processing_disabled'); end if;
  if exists(select from public.wardrobe_items where user_id=owner_id and id=item_id::text) then
    return jsonb_build_object('error','item_exists');
  end if;
  select metadata into uploaded from storage.objects where bucket_id='wardrobe-media' and name=source_path;
  if not found then return jsonb_build_object('error','photo_missing'); end if;
  if uploaded->>'mimetype' is distinct from 'image/png' then
    return jsonb_build_object('error','unsupported_media_type');
  end if;
  if (uploaded->>'size')::bigint>5242880 then return jsonb_build_object('error','file_too_large'); end if;
  if (usage.usage_day=today and usage.attempts>=10) or
      (select count(*) from public.processing_jobs where user_id=owner_id and status='processing'
        and updated_at>now()-interval '2 minutes')>=2 then
    return jsonb_build_object('error','rate_limited');
  end if;
  update public.processing_usage set usage_day=today,
    attempts=case when usage_day=today then attempts+1 else 1 end where user_id=owner_id;
  insert into public.processing_jobs(user_id,client_item_id,idempotency_key,original_path,status,attempts)
  values(owner_id,item_id,photo_key,source_path,'processing',1)
  on conflict(user_id,idempotency_key) do update set status='processing',failure_code=null,
    attempts=public.processing_jobs.attempts+1,updated_at=now() returning * into j;
  return jsonb_build_object('job',to_jsonb(j),'claimed',true);
end $$;

-- Only the current, unexpired attempt can publish. Workers use fresh object
-- names on each attempt, so a timed-out worker cannot replace a newer image.
create function public.finish_clothing_job(owner_id uuid,job_id uuid,attempt integer,
  failure text,cutout text,thumbnail text,attributes jsonb) returns boolean
language plpgsql security invoker set search_path='' as $$
declare j public.processing_jobs; path_pattern text;
begin
  select * into j from public.processing_jobs where user_id=owner_id and id=job_id for update;
  if not found or j.status<>'processing' or j.attempts<>attempt or j.updated_at<=now()-interval '2 minutes' then
    return false;
  end if;
  if failure is not null then
    update public.processing_jobs set status='failed',failure_code=failure,updated_at=now() where id=j.id;
  else
    path_pattern:='^'||owner_id::text||'/'||j.client_item_id::text||'/[0-9a-f-]{36}\.png$';
    if cutout is null or thumbnail is null or cutout=thumbnail or j.original_path in (cutout,thumbnail)
      or cutout !~ path_pattern or thumbnail !~ path_pattern or jsonb_typeof(attributes) is distinct from 'object'
      or (select count(*) from storage.objects where bucket_id='wardrobe-media' and name in (cutout,thumbnail))<>2 then
      raise exception 'Generated photos unavailable';
    end if;
    update public.processing_jobs set status='review_required',cutout_path=cutout,thumbnail_path=thumbnail,
      suggested_attributes=attributes,updated_at=now() where id=j.id;
  end if;
  return true;
end $$;
revoke all on function public.claim_clothing_job(uuid,uuid,uuid,text,boolean,boolean),
  public.finish_clothing_job(uuid,uuid,integer,text,text,text,jsonb) from public,anon,authenticated;
grant execute on function public.claim_clothing_job(uuid,uuid,uuid,text,boolean,boolean),
  public.finish_clothing_job(uuid,uuid,integer,text,text,text,jsonb) to service_role;

-- The existing revision-checked save inserts the explicitly chosen media
-- reference. Any later validation failure rolls back this confirmation too.
create function public.confirm_clothing_cutout() returns trigger
language plpgsql security definer set search_path='' as $$
declare j public.processing_jobs;
begin
  select * into j from public.processing_jobs where user_id=new.user_id
    and client_item_id::text=new.id and cutout_path=new.media_path for update;
  if not found then return new; end if;
  if j.status not in ('review_required','completed') or
    (j.status='review_required' and j.updated_at<=now()-interval '1 day') or
    (select count(*) from storage.objects where bucket_id='wardrobe-media' and name in (j.cutout_path,j.thumbnail_path))<>2 then
    raise exception 'Processed photo expired or unavailable';
  end if;
  if j.status='review_required' then
    update public.processing_jobs set status='completed',updated_at=now() where id=j.id;
  end if;
  return new;
end $$;
revoke all on function public.confirm_clothing_cutout() from public,anon,authenticated;
create trigger confirm_clothing_cutout after insert or update of media_path on public.wardrobe_items
  for each row when (new.media_path is not null) execute function public.confirm_clothing_cutout();

-- save_wardrobe replaces snapshot rows inside one transaction. Check the
-- final selection before dropping a removed garment's job and suggested tags.
create function public.forget_removed_cutout() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  delete from public.processing_jobs j where j.user_id=old.user_id and j.client_item_id::text=old.id
    and j.cutout_path=old.media_path and j.status='completed' and not exists(
      select from public.wardrobe_items i where i.user_id=old.user_id and i.id=old.id and i.media_path=old.media_path);
  return null;
end $$;
revoke all on function public.forget_removed_cutout() from public,anon,authenticated;
create constraint trigger forget_removed_cutout after delete or update on public.wardrobe_items
  deferrable initially deferred for each row when (old.media_path is not null)
  execute function public.forget_removed_cutout();

-- Preserve active drafts for a day. After confirmation, keep the thumbnail
-- for exactly as long as the wardrobe item still references this cutout.
create function public.clothing_media_in_use(object_path text) returns boolean
language sql stable security invoker set search_path='' as $$
  select exists(select from public.processing_jobs j where j.user_id=auth.uid()
    and ((j.status<>'completed' and j.updated_at>now()-interval '1 day' and
          object_path in (j.original_path,j.cutout_path,j.thumbnail_path))
      or (j.status='completed' and object_path=j.thumbnail_path and exists(
        select from public.wardrobe_items i where i.user_id=j.user_id and i.id=j.client_item_id::text
          and i.media_path=j.cutout_path))))
$$;
revoke all on function public.clothing_media_in_use(text) from public,anon;
grant execute on function public.clothing_media_in_use(text) to authenticated;
alter policy wardrobe_cleanup on storage.objects using (
  bucket_id='wardrobe-media' and split_part(name,'/',1)=(select auth.uid())::text
  and not public.clothing_media_in_use(name)
  and not exists(select from public.wardrobe_items i where i.user_id=(select auth.uid()) and i.media_path=name));

create or replace function public.unused_wardrobe_media() returns setof text
language sql stable security invoker set search_path='' as $$
  select s.name from storage.objects s where s.bucket_id='wardrobe-media'
    and split_part(s.name,'/',1)=auth.uid()::text and s.created_at<now()-interval '1 day'
    and not public.clothing_media_in_use(s.name)
    and not exists(select from public.wardrobe_items i where i.user_id=auth.uid() and i.media_path=s.name)
  limit 100
$$;

alter function public.read_wardrobe(uuid) rename to read_wardrobe_snapshot;
create function public.read_wardrobe(expected_owner uuid) returns jsonb
language sql stable security invoker set search_path='' as $$
  select public.read_wardrobe_snapshot(expected_owner) || jsonb_build_object('thumbnails',
    coalesce((select jsonb_object_agg(i.id,j.thumbnail_path) from public.wardrobe_items i
      join public.processing_jobs j on j.user_id=i.user_id and j.client_item_id::text=i.id and j.cutout_path=i.media_path
      where i.user_id=expected_owner and j.status='completed'),'{}'))
  where expected_owner=auth.uid()
$$;
revoke all on function public.read_wardrobe(uuid) from public,anon;
grant execute on function public.read_wardrobe(uuid) to authenticated;
