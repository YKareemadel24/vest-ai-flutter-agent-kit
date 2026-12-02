-- Run in an isolated development database as postgres. All fixtures roll back.
begin;
insert into auth.users(id) values ('00000000-0000-4000-8000-00000000000a'),('00000000-0000-4000-8000-00000000000b');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-00000000000a',true);
select public.save_wardrobe(auth.uid(),0,
  '{"items":[{"id":"a-only","photo":false}],"outfits":[{"id":"look","name":"A","pieces":[{"slot":"Top","item":"a-only"}]}],"plans":{"2026-11-27":"look"},"history":{"a-only":["2026-11-26"]}}','{}');
insert into public.user_preferences values(auth.uid(),'style','{}');
insert into storage.objects(bucket_id,name) values ('wardrobe-media',auth.uid()::text||'/a-only/00000000-0000-4000-8000-000000000001.png');
do $$ begin
  if public.read_wardrobe(auth.uid())#>>'{wardrobe,plans,2026-11-27}' is distinct from 'look' then raise exception 'Missing plan'; end if;
  begin
    perform public.save_wardrobe(auth.uid(),0,'{}','{}');
    raise exception 'Stale revision accepted';
  exception when serialization_failure then null; end;
end $$;

do $$
declare data jsonb:=public.read_wardrobe(auth.uid())->'wardrobe';
  path text:=auth.uid()::text||'/a-only/00000000-0000-4000-8000-000000000001.png';
begin
  data:=jsonb_set(data,'{items,0,photo}','true');
  perform public.save_wardrobe(auth.uid(),1,data,jsonb_build_object('a-only',path));
  if public.read_wardrobe(auth.uid())#>>'{media,a-only}' is distinct from path then raise exception 'Missing private photo'; end if;
  begin
    perform public.save_wardrobe(auth.uid(),2,data,'{}'); raise exception 'Missing upload accepted';
  exception when raise_exception then
    if sqlerrm <> 'Photo unavailable' then raise; end if;
  end;
  if public.read_wardrobe(auth.uid())->>'revision' is distinct from '2' then raise exception 'Failed write changed revision'; end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-00000000000b',true);
do $$
declare t text; touched integer; a uuid:='00000000-0000-4000-8000-00000000000a';
begin
  foreach t in array array['profiles','user_preferences','wardrobe_items','outfits','outfit_pieces','planned_outfits','wear_logs'] loop
    execute format('select count(*) from public.%I where user_id=$1',t) into touched using a;
    if touched<>0 then raise exception 'Read isolation: %',t; end if;
    execute format('update public.%I set user_id=user_id where user_id=$1',t) using a;
    get diagnostics touched=row_count; if touched<>0 then raise exception 'Update isolation: %',t; end if;
    execute format('delete from public.%I where user_id=$1',t) using a;
    get diagnostics touched=row_count; if touched<>0 then raise exception 'Delete isolation: %',t; end if;
  end loop;
  if public.read_wardrobe(a) is not null then raise exception 'Read RPC isolation'; end if;
  begin perform public.save_wardrobe(a,1,'{}','{}'); raise exception 'Write RPC isolation';
    exception when insufficient_privilege then null; end;
  insert into public.outfits values(auth.uid(),'my-look','{}');
  begin insert into public.outfit_pieces values(auth.uid(),'my-look','a-only','Top',0); raise exception 'Cross-owner garment accepted';
    exception when foreign_key_violation then null; end;
  begin insert into public.planned_outfits values(auth.uid(),current_date,'look'); raise exception 'Cross-owner plan accepted';
    exception when foreign_key_violation then null; end;
  begin insert into public.user_preferences values(a,'city','{}'); raise exception 'Cross-owner preference accepted';
    exception when insufficient_privilege then null; end;
  if exists(select from storage.objects where bucket_id='wardrobe-media') then raise exception 'Storage read isolation'; end if;
  begin insert into storage.objects(bucket_id,name) values('wardrobe-media',a::text||'/a-only/00000000-0000-4000-8000-000000000002.png');
    raise exception 'Storage insert isolation'; exception when insufficient_privilege then null; end;
end $$;
set local role anon;
do $$ begin
  begin perform public.read_wardrobe('00000000-0000-4000-8000-00000000000a');
    raise exception 'Anonymous RPC access'; exception when insufficient_privilege then null; end;
end $$;
rollback;

