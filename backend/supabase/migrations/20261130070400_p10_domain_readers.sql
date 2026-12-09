-- P-10: 会員状態と滞在の読み取りも共通の領域判定を使う。
create or replace function private.account_access(person_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare m private.members; p private.profiles; agreed boolean; missing text[] := '{}'; hidden text[] := '{}';
 state text; restriction timestamptz;
begin
 select * into m from private.members where id = person_id;
 select * into p from private.profiles where id = person_id;
 agreed := exists(select 1 from private.consents c join private.policy v on v.version = c.policy_version where c.id = person_id);
 if p.name is null then missing := array_append(missing, 'name'); end if;
 if p.avatar_path is null then missing := array_append(missing, 'avatar'); end if;
 if not exists(select 1 from private.street_icons i join private.streets s on s.id = i.street_id
  where i.owner_id = person_id and private.visible_domain(person_id,s.id) and (i.published or i.hidden) and i.path is not null)
 then missing := array_append(missing, 'street_icon'); end if;
 if p.avatar_hidden then hidden := array_append(hidden, 'avatar'); end if;
 if exists(select 1 from private.street_icons i where i.owner_id = person_id and i.hidden)
 then hidden := array_append(hidden, 'street_icon'); end if;
 state := case when m.withdrawn_at is not null then 'withdrawn'
 when m.suspended_at is not null then 'suspended' when m.id is null then 'unregistered'
 when not agreed then 'consent_required' when cardinality(missing) > 0 then 'setup_required' else 'active' end;
 select until_at into restriction from private.restrictions where id = person_id and until_at > now();
 return jsonb_build_object('status', state, 'restricted_until', private.utc(restriction),
  'operator', coalesce(m.operator,false), 'review', coalesce(m.review,false), 'consented', agreed, 'hidden_images', to_jsonb(hidden))
  || case when state = 'setup_required' then jsonb_build_object('missing', to_jsonb(missing)) else '{}'::jsonb end;
end $$;

create or replace function private.visit_current(person_id uuid) returns private.visits
language sql stable security definer set search_path='' as $$
 select v.* from private.members m join private.visits v on v.id=m.latest_visit_id where m.id=$1 and private.visible_domain($1,v.street_id,v.person_id);
$$;
