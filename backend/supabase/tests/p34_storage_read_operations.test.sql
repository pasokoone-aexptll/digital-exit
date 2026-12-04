begin;
select no_plan();
-- 一時的な合成会員だけを使い、識別子を結果に出さず、末尾で元に戻す。
create temp table readers as
 select label,gen_random_uuid() as id from unnest(array['member','operator','review','suspended','unregistered']) label;
insert into auth.users(id) select id from readers;
insert into auth.sessions(id,user_id) select id,id from readers;
insert into private.members(id,operator,review,suspended_at)
 select id,label='operator',label='review',case when label='suspended' then now() end from readers where label<>'unregistered';
insert into private.consents
 select id,'18_plus',false,(select version from private.policy),now() from readers where label<>'unregistered';
insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version,avatar_upload_path)
 select id,'試験'||label,'試験'||label,id||'/avatar.jpg',now(),id||'/'||gen_random_uuid()||'.jpg'
 from readers where label<>'unregistered';
insert into private.street_icons(owner_id,street_id,path,published,published_at)
 select r.id,s.id,r.id||'/icon.jpg',true,now() from readers r join private.streets s on s.review=(r.label='review')
 where r.label<>'unregistered';
create temp table images(bucket text,path text,reported boolean);
insert into images
 select 'avatars',p.avatar_path,false from private.profiles p join readers r on r.id=p.id where r.label='member'
 union all select 'street-icons',i.path,false from private.street_icons i join readers r on r.id=i.owner_id where r.label='member'
 union all select b,gen_random_uuid()||'/retired.jpg',true from unnest(array['avatars','street-icons']) b;
insert into storage.objects(bucket_id,name) select bucket,path from images;
-- 現在の公開画像と異なる通報保存画像。p06 では読めず、p14 の許可だけを検証できる。
insert into private.reports(reporter_id,target_kind,target_id,target_owner_id,target_version,reason,description,evidence,image_bucket,image_path)
 select reporter.id,case when i.bucket='avatars' then 'avatar' else 'street_icon' end,gen_random_uuid(),owner.id,
 'test-version','other','','{}',i.bucket,i.path
 from images i cross join readers reporter cross join readers owner
 where i.reported and reporter.label='operator' and owner.label='member';

create function pg_temp.check_reads() returns setof text language plpgsql as $$
declare reader record; img record; op text; actual bigint; expected bigint;
begin
 foreach op in array array['object.get_authenticated','object.get_authenticated_info',
  'storage.object.get_authenticated','storage.object.get_authenticated_info','object.list','object.sign','object.get_authenticated_info.extra',''] loop
  perform set_config('storage.operation',op,true);
  for reader in select * from readers loop
   perform set_config('request.jwt.claims',jsonb_build_object('sub',reader.id,'session_id',reader.id,'role','authenticated')::text,true);
   for img in select * from images loop
    expected:=case when op in ('object.get_authenticated','object.get_authenticated_info','storage.object.get_authenticated','storage.object.get_authenticated_info')
     and (reader.label='operator' or (reader.label='member' and not img.reported)) then 1 else 0 end;
    -- 関数は invoker。所有者の RLS 回避を使わず、アプリと同じロールで実際に読む。
    set local role authenticated;
    select count(*) into actual from storage.objects o where o.bucket_id=img.bucket and o.name=img.path;
    reset role;
    return next is(actual,expected,op||' / '||reader.label||' / '||img.bucket||case when img.reported then ' 通報保存画像' else ' 公開画像' end);
   end loop;
  end loop;
 end loop;
end $$;
select * from pg_temp.check_reads();
select * from finish();
rollback;
