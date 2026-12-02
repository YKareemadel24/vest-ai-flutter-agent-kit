create table public.profiles (
  user_id uuid primary key references auth.users on delete cascade,
  revision bigint not null default 0
);
create table public.user_preferences (
  user_id uuid not null references auth.users on delete cascade,
  key text not null check (key in ('city','style')),
  value jsonb not null check (jsonb_typeof(value) = 'object'),
  primary key (user_id,key)
);
-- Text item IDs preserve existing offline wardrobes and encrypted backups.
create table public.wardrobe_items (
  user_id uuid not null references auth.users on delete cascade,
  id text not null check (id ~ '^[a-zA-Z0-9_-]{1,128}$'),
  garment jsonb not null,
  media_path text,
  primary key (user_id,id),
  check (media_path is null or
    media_path ~ ('^' || user_id::text || '/' || id || '/[0-9a-f-]{36}\.png$'))
);
create table public.outfits (
  user_id uuid not null references auth.users on delete cascade,
  id text not null, details jsonb not null,
  primary key (user_id,id)
);
create table public.outfit_pieces (
  user_id uuid not null, outfit_id text not null, item_id text not null,
  slot text not null, position integer not null,
  primary key (user_id,outfit_id,slot), unique (user_id,outfit_id,item_id),
  foreign key (user_id,outfit_id) references public.outfits on delete cascade,
  foreign key (user_id,item_id) references public.wardrobe_items on delete cascade
);
create table public.planned_outfits (
  user_id uuid not null, local_date date not null, outfit_id text not null,
  primary key (user_id,local_date),
  foreign key (user_id,outfit_id) references public.outfits on delete cascade
);
create table public.wear_logs (
  user_id uuid not null, item_id text not null, local_date date not null,
  primary key (user_id,item_id,local_date),
  foreign key (user_id,item_id) references public.wardrobe_items on delete cascade
);
do $$
declare t text;
begin
  foreach t in array array['profiles','user_preferences','wardrobe_items','outfits',
    'outfit_pieces','planned_outfits','wear_logs'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on public.%I from public, anon, authenticated',t);
    execute format('grant select,insert,update,delete on public.%I to authenticated',t);
    execute format('create policy owner_only on public.%I to authenticated
      using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()))',t);
  end loop;
end $$;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('wardrobe-media','wardrobe-media',false,5242880,array['image/png']);

create policy wardrobe_read on storage.objects for select to authenticated
  using (bucket_id='wardrobe-media' and split_part(name,'/',1)=(select auth.uid())::text);
create policy wardrobe_upload on storage.objects for insert to authenticated
  with check (bucket_id='wardrobe-media' and
    name ~ ('^' || (select auth.uid())::text || '/[a-zA-Z0-9_-]{1,128}/[0-9a-f-]{36}\.png$'));
create policy wardrobe_cleanup on storage.objects for delete to authenticated
  using (bucket_id='wardrobe-media' and split_part(name,'/',1)=(select auth.uid())::text
    and not exists(select 1 from public.wardrobe_items i where i.user_id=(select auth.uid()) and i.media_path=name));

create function public.read_wardrobe(expected_owner uuid) returns jsonb
language sql stable security invoker set search_path='' as $$
  select jsonb_build_object(
    'revision',coalesce((select revision from public.profiles where user_id=expected_owner),0),
    'media',coalesce((select jsonb_object_agg(id,media_path) from public.wardrobe_items
      where user_id=expected_owner and media_path is not null),'{}'),
    'wardrobe',jsonb_build_object(
      'items',coalesce((select jsonb_agg(garment order by id) from public.wardrobe_items where user_id=expected_owner),'[]'),
      'outfits',coalesce((select jsonb_agg(details || jsonb_build_object('pieces',coalesce((
        select jsonb_agg(jsonb_build_object('slot',p.slot,'item',p.item_id) order by p.position)
        from public.outfit_pieces p where p.user_id=o.user_id and p.outfit_id=o.id),'[]')) order by id)
        from public.outfits o where user_id=expected_owner),'[]'),
      'plans',coalesce((select jsonb_object_agg(local_date,outfit_id) from public.planned_outfits where user_id=expected_owner),'{}'),
      'history',coalesce((select jsonb_object_agg(item_id,days) from
        (select item_id,jsonb_agg(local_date order by local_date) days from public.wear_logs where user_id=expected_owner group by item_id) h),'{}')))
  where expected_owner=auth.uid()
$$;

-- Serialize a whole user action, including backup restore and ten-day fills.
-- A stale revision rolls back before any rows or existing plans change.
create function public.save_wardrobe(expected_owner uuid, expected_revision bigint, wardrobe jsonb, media jsonb)
returns bigint language plpgsql security invoker set search_path='' as $$
declare owner_id uuid := auth.uid(); new_revision bigint;
begin
  if owner_id is null or expected_owner is distinct from owner_id then
    raise exception 'Account changed' using errcode='42501';
  end if;
  insert into public.profiles(user_id) values(owner_id) on conflict do nothing;
  update public.profiles set revision=revision+1 where user_id=owner_id and revision=expected_revision
    returning revision into new_revision;
  if not found then raise exception 'Wardrobe changed' using errcode='40001'; end if;
  delete from public.outfits where user_id=owner_id;
  delete from public.wardrobe_items where user_id=owner_id;
  insert into public.wardrobe_items select owner_id,i->>'id',i,media->>(i->>'id')
    from jsonb_array_elements(wardrobe->'items') i;
  if exists (select from public.wardrobe_items i where i.user_id=owner_id and
    ((i.garment->>'photo')::boolean is distinct from (i.media_path is not null) or
    (i.media_path is not null and not exists(select from storage.objects s where s.bucket_id='wardrobe-media' and s.name=i.media_path)))) then
    raise exception 'Photo unavailable';
  end if;
  insert into public.outfits select owner_id,o->>'id',o-'pieces' from jsonb_array_elements(wardrobe->'outfits') o;
  insert into public.outfit_pieces select owner_id,o->>'id',p->>'item',p->>'slot',n
    from jsonb_array_elements(wardrobe->'outfits') o,
    lateral jsonb_array_elements(o->'pieces') with ordinality pieces(p,n);
  insert into public.planned_outfits select owner_id,key::date,value from jsonb_each_text(wardrobe->'plans');
  insert into public.wear_logs select owner_id,key,d::date from jsonb_each(wardrobe->'history'),
    lateral jsonb_array_elements_text(value) dates(d);
  return new_revision;
end $$;

-- Interrupted uploads are collected on a subsequent signed-in launch.
create function public.unused_wardrobe_media() returns setof text
language sql stable security invoker set search_path='' as $$
  select s.name from storage.objects s where s.bucket_id='wardrobe-media'
  and split_part(s.name,'/',1)=auth.uid()::text and s.created_at < now()-interval '1 day'
  and not exists(select from public.wardrobe_items i where i.user_id=auth.uid() and i.media_path=s.name)
  limit 100
$$;
revoke all on function public.read_wardrobe(uuid), public.save_wardrobe(uuid,bigint,jsonb,jsonb),
  public.unused_wardrobe_media() from public, anon;
grant execute on function public.read_wardrobe(uuid), public.save_wardrobe(uuid,bigint,jsonb,jsonb),
  public.unused_wardrobe_media() to authenticated;

