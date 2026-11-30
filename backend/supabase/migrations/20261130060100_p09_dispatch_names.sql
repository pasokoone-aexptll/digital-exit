-- P-09: PL/pgSQL の変数と列を明示して区別する。
create or replace function private.visit_dispatch(person_id uuid, operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare sid uuid:=(auth.jwt()->>'session_id')::uuid; m private.members; v private.visits; a private.checkin_attempts;
 s private.stickers; street private.streets; id uuid; reply jsonb; verdict text; entered boolean; total bigint; previous timestamptz;
 c jsonb:=private.constants(); t timestamptz:=pg_catalog.statement_timestamp(); ghost boolean; mode bigint;
begin
 select * into m from private.members where members.id=person_id;
 v:=private.visit_current(person_id);
 -- 期限切れを読み取りで明示し、書き込みでも再開させない。清掃は P-16。
 if operation='visit_get' then return private.visit_status(person_id,sid); end if;
 if operation='presence_mode_set' then
  id:=private.input_uuid(payload,'request_id');
  select r.result into reply from private.presence_mode_requests r where r.person_id=visit_dispatch.person_id and request_id=id;
  if found then return reply; end if;
  mode:=private.input_integer(payload,'mode_version');
  if pg_catalog.jsonb_typeof(payload->'ghost') is distinct from 'boolean' then perform private.fail('invalid_input'); end if;
  ghost:=(payload->>'ghost')::boolean;
  if v.state='active' and v.expires_at>t and v.writer_session<>sid then perform private.fail('wrong_writer'); end if;
  if mode<>m.mode_version then perform private.fail('version_conflict'); end if;
  if v.state='active' and v.expires_at>t and not ghost then
   perform private.visit_observation(v,payload,sid,true);
  elsif payload ?| array['visit_id','seq','area_version','observed_at','accuracy_m','verdict','point'] then
   if v.id is not null and (v.state<>'active' or v.expires_at<=t) then perform private.fail('inactive_visit'); end if;
   perform private.fail('invalid_input');
  end if;
  update private.members set ghost_preference=ghost,mode_version=members.mode_version+1 where members.id=person_id;
  if v.state='active' and v.expires_at>t then
   update private.visits set ghost=visit_dispatch.ghost,mode_version=m.mode_version+1 where visits.id=v.id;
  end if;
  if ghost then delete from private.presence where presence.person_id=visit_dispatch.person_id; end if;
  reply:=private.visit_status(person_id,sid);
  insert into private.presence_mode_requests values(person_id,id,reply);
  return reply;
 end if;
 if operation in ('visit_observe','visit_end') then
  id:=private.input_uuid(payload,'visit_id');
  select * into v from private.visits where visits.id=visit_dispatch.id and visits.person_id=visit_dispatch.person_id;
  if operation='visit_observe' then
   verdict:=private.visit_observation(v,payload,sid);
   select * into v from private.visits where visits.id=visit_dispatch.id;
   return pg_catalog.jsonb_build_object('result',verdict,'visit',private.visit_json(v,sid));
  end if;
  if payload->>'reason' is null or payload->>'reason' not in ('manual','logout','outside') then perform private.fail('invalid_input'); end if;
  if v.id is null then return '{"ended":true}'::jsonb; end if;
  if v.writer_session<>sid then perform private.fail('wrong_writer'); end if;
  perform private.visit_finish(v.id,case when v.expires_at<=t then 'expired' else payload->>'reason' end);
  select * into v from private.visits where visits.id=visit_dispatch.id;
  return pg_catalog.jsonb_build_object('ended',true,'visit',private.visit_json(v,sid));
 end if;
 if operation='checkin_prepare' then
  if pg_catalog.jsonb_typeof(payload->'sticker_id') is distinct from 'string'
   or payload->>'sticker_id' !~ ('^DX1-[0-9A-Z]{'||(c->>'sticker_id_length')||'}$') then perform private.fail('invalid_input'); end if;
  select st.* into street from private.streets st where st.review=m.review for share;
  select * into s from private.stickers where sticker_id=payload->>'sticker_id' and street_id=street.id;
  if s.id is null or s.state<>'published' then perform private.fail('inactive_sticker'); end if;
  if street.area_version is null or street.area_lat_lon is null then perform private.fail('area_unpublished'); end if;
  if (select count(*) from private.checkin_attempts ca where ca.person_id=visit_dispatch.person_id
   and created_at>t-(c->>'attempt_rate_seconds')::int*interval '1 second') >= (c->>'attempt_rate_limit')::int then perform private.fail('rate_limited'); end if;
  if v.state='active' and v.expires_at<=t then
   perform private.visit_finish(v.id,'expired');
   select * into m from private.members where members.id=person_id;
  end if;
  insert into private.checkin_attempts(person_id,session_id,sticker_id,created_at,accept_until,visit_version)
   values(person_id,sid,s.id,t,t+(c->>'attempt_seconds')::int*interval '1 second',m.visit_version) returning * into a;
  return pg_catalog.jsonb_build_object('attempt_id',a.id,'accept_until',private.utc(a.accept_until),'sticker_name',s.name);
 end if;
 id:=private.input_uuid(payload,'attempt_id');
 select * into a from private.checkin_attempts ca where ca.id=visit_dispatch.id and ca.person_id=visit_dispatch.person_id and session_id=sid;
 if not found then perform private.fail('not_found'); end if;
 if operation='checkin_result' then
  if a.visit_id is not null then select * into v from private.visits where visits.id=a.visit_id; end if;
  return pg_catalog.jsonb_build_object('state',case when a.state='pending' and a.accept_until<t then 'expired' else a.state end,'visit',private.visit_json(v,sid));
 end if;
 if operation='checkin_cancel' then
  if a.accept_until<t then return pg_catalog.jsonb_build_object('canceled',false,'visit',private.visit_json(v,sid)); end if;
  if a.state='pending' then update private.checkin_attempts set state='canceled' where checkin_attempts.id=a.id;
  elsif a.state='succeeded' and a.entered then
   select * into v from private.visits where visits.id=a.visit_id;
   if v.writer_session=sid then perform private.visit_finish(v.id,'canceled'); end if;
  end if;
  return pg_catalog.jsonb_build_object('canceled',true,'visit',private.visit_json(private.visit_current(person_id),sid));
 end if;
 if a.state='succeeded' then return a.result; end if;
 if a.state<>'pending' or a.accept_until<t then perform private.fail('attempt_expired'); end if;
 if m.visit_version<>a.visit_version or (v.state='active' and v.expires_at<=t) then perform private.fail('version_conflict'); end if;
 select st.* into street from private.streets st join private.stickers sk on sk.street_id=st.id where sk.id=a.sticker_id for share of st;
 select * into s from private.stickers where stickers.id=a.sticker_id;
 if s.state<>'published' then perform private.fail('inactive_sticker'); end if;
 entered:=v.id is null or v.state<>'active' or v.street_id<>s.street_id;
 if entered then
  if v.state='active' then perform private.visit_finish(v.id,'other_street'); end if;
  select max(entered_at) into previous from private.visits where visits.person_id=visit_dispatch.person_id and street_id=s.street_id;
  insert into private.visits(person_id,street_id,writer_session,expires_at,ghost,mode_version,entered_at)
   values(person_id,s.street_id,sid,t+(c->>'visit_seconds')::int*interval '1 second',m.ghost_preference,m.mode_version,t) returning * into v;
  update private.members set latest_visit_id=v.id,visit_version=members.visit_version+1 where members.id=person_id;
  insert into private.visit_counts(person_id,street_id,count) values(person_id,s.street_id,1)
   on conflict on constraint visit_counts_pkey do update set count=private.visit_counts.count+1;
  if not v.ghost and (previous is null or t-previous>(c->>'arrival_suppression_seconds')::int*interval '1 second') then
   insert into private.messages(street_id,author_id,kind,created_at) values(s.street_id,person_id,'arrival',t);
  end if;
 else
  update private.visits set writer_session=sid where visits.id=v.id returning * into v;
 end if;
 select count into total from private.visit_counts vc where vc.person_id=visit_dispatch.person_id and street_id=s.street_id;
 reply:=pg_catalog.jsonb_build_object('visit',private.visit_json(v,sid),'entered',entered,'visit_count',total);
 update private.checkin_attempts set state='succeeded',result=reply,visit_id=v.id,entered=visit_dispatch.entered where checkin_attempts.id=a.id;
 return reply;
end $$;
