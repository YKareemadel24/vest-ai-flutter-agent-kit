-- Run as postgres against a disposable migrated database. Fixtures roll back.
begin;
insert into auth.users(id) values ('00000000-0000-4000-8000-00000000000a'),('00000000-0000-4000-8000-00000000000b');
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-00000000000a',true);
create function pg_temp.key_for(n int) returns uuid language sql immutable as $$
  select ('11111111-1111-4111-8111-' || lpad(n::text,12,'0'))::uuid
$$;
create function pg_temp.photo(n int) returns text language sql stable as $$
  select auth.uid()::text||'/'||pg_temp.key_for(0)::text||'/'||pg_temp.key_for(n)::text||'.png'
$$;
create function pg_temp.claim(n int,retry boolean default false) returns jsonb language sql as $$
  select public.claim_clothing_job(auth.uid(),pg_temp.key_for(0),pg_temp.key_for(n),pg_temp.photo(n),retry,true)
$$;
insert into storage.objects(bucket_id,name,metadata,created_at)
  select 'wardrobe-media',pg_temp.photo(n),'{"mimetype":"image/png","size":100}',now()-interval '2 days'
  from generate_series(1,7) n;

set local role service_role;
do $$
declare first_claim jsonb; duplicate jsonb; j uuid;
begin
  first_claim:=pg_temp.claim(1);
  if first_claim->>'claimed' is distinct from 'true' then raise exception 'No worker lease: %',first_claim; end if;
  duplicate:=pg_temp.claim(1,true);
  if duplicate->>'claimed' is distinct from 'false' or duplicate#>>'{job,id}'<>first_claim#>>'{job,id}'
    then raise exception 'Duplicate worker'; end if;
  if pg_temp.claim(2)->>'claimed' is distinct from 'true' or pg_temp.claim(3)->>'error' is distinct from 'rate_limited'
    then raise exception 'Concurrent worker limit'; end if;
  if public.claim_clothing_job(auth.uid(),pg_temp.key_for(9),pg_temp.key_for(1),pg_temp.photo(1),false,true)->>'error'
    is distinct from 'storage_not_owned' then raise exception 'Canonical path required'; end if;
  if pg_temp.claim(99)->>'error' is distinct from 'photo_missing' then raise exception 'Missing original accepted'; end if;
  j:=(first_claim#>>'{job,id}')::uuid;
  update public.processing_jobs set updated_at=now()-interval '3 minutes' where id=j;
  if pg_temp.claim(1,true)#>>'{job,attempts}' is distinct from '2' then raise exception 'No retry'; end if;
  if public.finish_clothing_job(auth.uid(),j,1,'provider_timeout',null,null,null) then raise exception 'Stale worker accepted'; end if;
  perform public.finish_clothing_job(auth.uid(),j,2,'provider_timeout',null,null,null);
  if pg_temp.claim(1)->>'claimed' is distinct from 'false' then raise exception 'Implicit paid retry'; end if;
  perform pg_temp.claim(1,true);
  perform public.finish_clothing_job(auth.uid(),j,3,'provider_timeout',null,null,null);
  if pg_temp.claim(1,true)->>'error' is distinct from 'attempts_exhausted' then raise exception 'Retry limit'; end if;
  select id into j from public.processing_jobs where idempotency_key=pg_temp.key_for(2);
  begin
    perform public.finish_clothing_job(auth.uid(),j,1,null,pg_temp.photo(4),pg_temp.photo(99),'{}');
    raise exception 'Missing thumbnail accepted';
  exception when raise_exception then if sqlerrm<>'Generated photos unavailable' then raise; end if; end;
  if not public.finish_clothing_job(auth.uid(),j,1,null,pg_temp.photo(4),pg_temp.photo(5),'{"category":"Tops"}')
    then raise exception 'Failed publication'; end if;
  if (select attempts from public.processing_usage where user_id=auth.uid())<>4 then raise exception 'Quota accounting'; end if;
  update public.processing_usage set attempts=10 where user_id=auth.uid();
  if pg_temp.claim(3)->>'error' is distinct from 'rate_limited' then raise exception 'Daily limit'; end if;
  update public.processing_usage set usage_day=usage_day-1 where user_id=auth.uid();
  if pg_temp.claim(3)->>'claimed' is distinct from 'true' then raise exception 'Daily reset'; end if;
end $$;

set local role authenticated;
do $$ begin
  if exists(select from public.unused_wardrobe_media() p where p in (pg_temp.photo(2),pg_temp.photo(4),pg_temp.photo(5))) then
    raise exception 'Cleanup selected review media'; end if;
  begin update public.processing_jobs set status='completed'; raise exception 'Client wrote job';
    exception when insufficient_privilege then null; end;
  begin perform pg_temp.claim(3); raise exception 'Client claimed paid work directly';
    exception when insufficient_privilege then null; end;
  begin update public.processing_usage set attempts=0; raise exception 'Client reset quota';
    exception when insufficient_privilege then null; end;
end $$;

set local role service_role;
update public.processing_jobs set updated_at=now()-interval '25 hours' where idempotency_key=pg_temp.key_for(2);
set local role authenticated;
create function pg_temp.save(path text, revision bigint default 0) returns bigint language sql as $$
  select public.save_wardrobe(auth.uid(),revision,
    jsonb_build_object('items',jsonb_build_array(jsonb_build_object('id',pg_temp.key_for(0),'photo',true)),
      'outfits','[]'::jsonb,'plans','{}'::jsonb,'history','{}'::jsonb),
    jsonb_build_object(pg_temp.key_for(0)::text,path))
$$;
do $$ begin
  begin perform pg_temp.save(pg_temp.photo(4)); raise exception 'Expired draft saved';
    exception when raise_exception then if sqlerrm<>'Processed photo expired or unavailable' then raise; end if; end;
  if (select count(*) from public.unused_wardrobe_media() p where p in (pg_temp.photo(2),pg_temp.photo(4),pg_temp.photo(5)))<>3 then
    raise exception 'Abandoned draft protected indefinitely'; end if;
end $$;
set local role service_role;
update public.processing_jobs set updated_at=now() where idempotency_key=pg_temp.key_for(2);
set local role authenticated;
select pg_temp.save(pg_temp.photo(2));
do $$ begin
  if (select status from public.processing_jobs where idempotency_key=pg_temp.key_for(2))<>'review_required' then
    raise exception 'Original marked as processed'; end if;
  begin perform pg_temp.save(pg_temp.photo(4),0); raise exception 'Stale confirmation saved';
    exception when serialization_failure then null; end;
end $$;
select pg_temp.save(pg_temp.photo(4),1);
do $$ begin
  if (select status from public.processing_jobs where idempotency_key=pg_temp.key_for(2))<>'completed' then
    raise exception 'Missing confirmation'; end if;
  if public.read_wardrobe(auth.uid())->'thumbnails'->>(pg_temp.key_for(0)::text) is distinct from pg_temp.photo(5) then
    raise exception 'Missing thumbnail mapping'; end if;
  if exists(select from public.unused_wardrobe_media() p where p in (pg_temp.photo(4),pg_temp.photo(5))) then
    raise exception 'Cleanup selected confirmed image'; end if;
  if not exists(select from public.unused_wardrobe_media() p where p=pg_temp.photo(2)) then
    raise exception 'Unselected original retained'; end if;
  delete from storage.objects where name=pg_temp.photo(5);
  if not exists(select from storage.objects where name=pg_temp.photo(5)) then raise exception 'Removed active thumbnail'; end if;
end $$;
select pg_temp.save(pg_temp.photo(4),2);
set constraints all immediate;
do $$ begin
  if not exists(select from public.processing_jobs where status='completed') then raise exception 'Lost job on snapshot rewrite'; end if;
end $$;
select public.save_wardrobe(auth.uid(),3,'{"items":[],"outfits":[],"plans":{},"history":{}}','{}');
do $$ begin
  if exists(select from public.processing_jobs where status='completed') then raise exception 'Retained removed garment job'; end if;
  if not exists(select from public.unused_wardrobe_media() p where p=pg_temp.photo(5)) then raise exception 'Retained removed garment thumbnail'; end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-00000000000b',true);
do $$ begin
  if exists(select from public.processing_jobs) then raise exception 'Other account read jobs'; end if;
  if exists(select from storage.objects where bucket_id='wardrobe-media') then raise exception 'Other account read artifacts'; end if;
  if public.read_wardrobe('00000000-0000-4000-8000-00000000000a') is not null then raise exception 'Other account read thumbnail map'; end if;
end $$;
set local role anon;
do $$ begin
  begin perform * from public.processing_jobs; raise exception 'Anonymous read jobs';
    exception when insufficient_privilege then null; end;
end $$;
reset role;
delete from auth.users where id='00000000-0000-4000-8000-00000000000a';
do $$ begin
  if exists(select from public.processing_jobs) or exists(select from public.processing_usage) then
    raise exception 'Account deletion retained jobs'; end if;
end $$;
rollback;
