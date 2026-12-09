-- P-04: アプリに公開しない業務データと、6操作の入口。
create schema private;
revoke all on schema private from public, anon, authenticated;
alter default privileges in schema private revoke execute on functions from public;
alter default privileges in schema private revoke all on tables from anon, authenticated;

create function private.constants() returns jsonb
language sql immutable security definer set search_path = '' as $$
 select '{"payload_bytes":16384,"invite_length":16,"filter_word_min":1,"filter_word_max":30,"filter_words_max":1000}'::jsonb;
$$;

create table private.members (
 id uuid primary key references auth.users(id),
 suspended_at timestamptz, withdrawn_at timestamptz,
 operator boolean not null default false, review boolean not null default false,
 created_at timestamptz not null default now()
);
create table private.consents (
 id uuid primary key references auth.users(id) on delete cascade,
 age_band text not null check (age_band in ('13_17','18_plus')),
 guardian_declared boolean not null,
 policy_version text not null, accepted_at timestamptz not null default now(),
 check (age_band <> '13_17' or guardian_declared)
);
create table private.policy (
 singleton boolean primary key default true check (singleton),
 version text not null, terms_url text not null, privacy_url text not null
);
create table private.filter_words (
 word text primary key,
 created_at timestamptz not null default now(),
 check (char_length(word) between (private.constants()->>'filter_word_min')::int
                                    and (private.constants()->>'filter_word_max')::int)
);
-- 一括投入も含めた一覧の上限。並行する投入の件数確認を直列化。
create function private.check_filter_capacity() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('private.filter_words',0));
 if (select count(*) from private.filter_words) > (private.constants()->>'filter_words_max')::int then
  raise check_violation using message = 'invalid_input';
 end if;
 return null;
end $$;
create trigger filter_capacity after insert on private.filter_words
for each statement execute function private.check_filter_capacity();

create table private.streets (
 id uuid primary key default gen_random_uuid(), name text not null,
 review boolean not null default false,
 area_version timestamptz, area_lat_lon jsonb, area_xy jsonb
);
create table private.profiles (
 id uuid primary key references private.members(id),
 name text, name_normalized text unique,
 avatar_path text, avatar_version timestamptz,
 avatar_hidden boolean not null default false
);
create table private.street_icons (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references private.members(id),
 street_id uuid not null references private.streets(id),
 path text, published boolean not null default false,
 hidden boolean not null default false, created_at timestamptz not null default now()
);
create index on private.street_icons(owner_id, street_id);
create table private.restrictions (
 id uuid primary key references private.members(id), until_at timestamptz not null
);

do $$ declare t text; begin
 foreach t in array array['members','consents','policy','filter_words','streets','profiles','street_icons','restrictions'] loop
  execute format('alter table private.%I enable row level security', t);
 end loop;
end $$;
revoke all on all tables in schema private from public, anon, authenticated;

-- Unicode 17.0.0 の P/S/Z と Unicode 空白の範囲（Python unicodedata で生成）。
create function private.filter_normalize(value text) returns text
language sql immutable strict security definer set search_path = '' as $$
 select pg_catalog.regexp_replace(pg_catalog.lower(pg_catalog.normalize(value, 'NFKC')), U&'[\0009-\000d\001c-/:-@\\[-`{-~ -©«-¬®-±´¶-¸»¿×÷˂-˅˒-˟˥-˫˭˯-˿͵;΄-΅·϶҂՚-՟։-֊֍-֏־׀׃׆׳-״؆-؏؛؝-؟٪-٭۔۞۩۽-۾܀-܍߶-߹߾-߿࠰-࠾࡞࢈।-॥॰৲-৳৺-৻৽੶૰-૱୰௳-௺౷౿಄൏൹෴฿๏๚-๛༁-༗༚-༟༴༶༸༺-༽྅྾-࿅࿇-࿌࿎-࿚၊-၏႞-႟჻፠-፨᎐-᎙᐀᙭-᙮ ᚛-᚜᛫-᛭᜵-᜶។-៖៘-៛᠀-᠊᥀᥄-᥅᧞-᧿᨞-᨟᪠-᪦᪨-᪭᭎-᭏᭚-᭪᭴-᭿᯼-᯿᰻-᰿᱾-᱿᳀-᳇᳓᾽᾿-῁῍-῏῝-῟῭-`´-῾ - ‐-  - ⁺-⁾₊-₎₠-⃁℀-℁℃-℆℈-℉℔№-℘℞-℣℥℧℩℮℺-℻⅀-⅄⅊-⅍⅏↊-↋←-␩⑀-⑊⒜-ⓩ─-❵➔-⭳⭶-⯿⳥-⳪⳹-⳼⳾-⳿⵰⸀-⸮⸰-⹝⺀-⺙⺛-⻳⼀-⿕⿰-〄〈-〠〰〶-〷〽-〿゛-゜゠・㆐-㆑㆖-㆟㇀-㇥㇯㈀-㈞㈪-㉇㉐㉠-㉿㊊-㊰㋀-㏿䷀-䷿꒐-꓆꓾-꓿꘍-꘏꙳꙾꛲-꛷꜀-꜖꜠-꜡꞉-꞊꠨-꠫꠶-꠹꡴-꡷꣎-꣏꣸-꣺꣼꤮-꤯꥟꧁-꧍꧞-꧟꩜-꩟꩷-꩹꫞-꫟꫰-꫱꭛꭪-꭫꯫﬩﮲-﯒﴾-﵏﶐-﶑﷈-﷏﷼-﷿︐-︙︰-﹒﹔-﹦﹨-﹫！-／：-＠［-｀｛-･￠-￦￨-￮￼-�𐄀-𐄂𐄷-𐄿𐅹-𐆉𐆌-𐆎𐆐-𐆜𐆠𐇐-𐇼𐎟𐏐𐕯𐡗𐡷-𐡸𐤟𐤿𐩐-𐩘𐩿𐫈𐫰-𐫶𐬹-𐬿𐮙-𐮜𐵮𐶎-𐶏𐺭𐻐-𐻘𐽕-𐽙𐾆-𐾉𑁇-𑁍𑂻-𑂼𑂾-𑃁𑅀-𑅃𑅴-𑅵𑇅-𑇈𑇍𑇛𑇝-𑇟𑈸-𑈽𑊩𑏔-𑏕𑏗-𑏘𑑋-𑑏𑑚-𑑛𑑝𑓆𑗁-𑗗𑙁-𑙃𑙠-𑙬𑚹𑜼-𑜿𑠻𑥄-𑥆𑧢𑨿-𑩆𑪚-𑪜𑪞-𑪢𑬀-𑬉𑯡𑱁-𑱅𑱰-𑱱𑻷-𑻸𑽃-𑽏𑿕-𑿱𑿿𒑰-𒑴𒿱-𒿲𖩮-𖩯𖫵𖬷-𖬿𖭄-𖭅𖵭-𖵯𖺗-𖺚𖿢𛲜𛲟𜰀-𜳯𜳺-𜳼𜴀-𜺳𜺺-𜻐𜻠-𜻰𜽐-𜿃𝀀-𝃵𝄀-𝄦𝄩-𝅘𝅥𝅲𝅪-𝅬𝆃-𝆄𝆌-𝆩𝆮-𝇪𝈀-𝉁𝉅𝌀-𝍖𝛁𝛛𝛻𝜕𝜵𝝏𝝯𝞉𝞩𝟃𝠀-𝧿𝨷-𝨺𝩭-𝩴𝩶-𝪃𝪅-𝪋𞅏𞋿𞗿𞥞-𞥟𞲬𞲰𞴮𞻰-𞻱🀀-🀫🀰-🂓🂠-🂮🂱-🂿🃁-🃏🃑-🃵🄍-🆭🇦-🈂🈐-🈻🉀-🉈🉐-🉑🉠-🉥🌀-🛘🛜-🛬🛰-🛼🜀-🟙🟠-🟫🟰🠀-🠋🠐-🡇🡐-🡙🡠-🢇🢐-🢭🢰-🢻🣀-🣁🣐-🣘🤀-🩗🩠-🩭🩰-🩼🪀-🪊🪎-🫆🫈🫍-🫜🫟-🫪🫯-🫸🬀-🮒🮔-🯯🯺]', '', 'g');
$$;
create function private.content_blocked(value text) returns boolean
language sql stable security definer set search_path = '' as $$
 select exists(select 1 from private.filter_words w
 where pg_catalog.strpos(private.filter_normalize(value), private.filter_normalize(w.word)) > 0);
$$;

-- HTTP と誤りの語を1か所で対応付ける（PostgREST PTxyz）。
create function private.fail(word text) returns void
language plpgsql security definer set search_path = '' as $$
declare status text;
begin
 status := case
 when word = 'unauthorized' then '401'
 when word in ('membership_required','posting_restricted','operator_required','invite_paused') then '403'
 when word = 'not_found' then '404'
 when word in ('rate_limited','daily_limit','active_limit','recruit_limit','invite_limit') then '429'
 when word in ('name_taken','full','not_recruiting','own_pin','version_conflict','inactive_sticker',
 'area_unpublished','attempt_expired','inactive_visit','wrong_writer','area_changed','stale_observation','body_mismatch') then '409'
 when word in ('content_blocked','invalid_input') then '422'
 else '503' end;
 raise exception using errcode = 'PT' || status, message = case when status = '503' then 'request_failed' else word end;
end $$;
create function private.utc(value timestamptz) returns text
language sql stable strict security definer set search_path = '' as $$
 select pg_catalog.to_char(value at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
$$;

-- 今回の操作の「呼べる人」・停止時の門・入力キーの定義。
create function private.operations() returns table(name text, audience text, blocked_when_inactive boolean, keys text[])
language sql immutable security definer set search_path = '' as $$
 values ('time','login',false,array[]::text[]),
 ('account_access','login',false,array[]::text[]),
 ('policy_get','login',false,array[]::text[]),
 ('consent_accept','login',true,array['age_band','guardian_declared','policy_version','terms_accepted']),
 ('consent_decline','login',true,array[]::text[]),
 ('invite_accept','login',true,array['code']);
$$;

create function private.account_access(person_id uuid) returns jsonb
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
  where i.owner_id = person_id and s.review = m.review and (i.published or i.hidden) and i.path is not null)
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

create function public.street_api(operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid; sid uuid; claims jsonb; op record; access jsonb; result jsonb; current_policy private.policy;
begin
 -- JWT の検証は PostgREST。ここでは失効済み／削除済みのセッションも確認。
 claims := auth.jwt();
 begin
  uid := auth.uid(); sid := (claims->>'session_id')::uuid;
 exception when invalid_text_representation then perform private.fail('unauthorized'); end;
 if uid is null or sid is null or not exists(select 1 from auth.sessions s join auth.users u on u.id = s.user_id
  where s.id = sid and s.user_id = uid and (s.not_after is null or s.not_after > now()))
 then perform private.fail('unauthorized'); end if;
 select * into op from private.operations() where name = operation;
 if not found then perform private.fail('invalid_input'); end if;
 -- Auth 行のロックで同意・辞退・将来の会員化を直列化する。
 perform 1 from auth.users where id = uid for update;
 access := private.account_access(uid);
 if op.blocked_when_inactive and access->>'status' in ('suspended','withdrawn') then perform private.fail('membership_required'); end if;
 if operation = 'invite_accept' and not (access->>'consented')::boolean then perform private.fail('membership_required'); end if;
 if operation = 'consent_decline' and access->>'status' <> 'unregistered' then perform private.fail('membership_required'); end if;
 if payload is null or jsonb_typeof(payload) <> 'object' or octet_length(payload::text) > (private.constants()->>'payload_bytes')::int
 then perform private.fail('invalid_input'); end if;
 if exists(select 1 from jsonb_object_keys(payload) k where not k = any(op.keys)) then perform private.fail('invalid_input'); end if;
 case operation
 when 'time' then result := '{}';
 when 'account_access' then result := access;
 when 'policy_get' then
  select * into strict current_policy from private.policy;
  result := jsonb_build_object('version',current_policy.version,'terms_url',current_policy.terms_url,'privacy_url',current_policy.privacy_url);
 when 'consent_accept' then
  if not (payload ?& op.keys) or jsonb_typeof(payload->'age_band') <> 'string'
   or payload->>'age_band' not in ('13_17','18_plus')
   or jsonb_typeof(payload->'guardian_declared') <> 'boolean'
   or (payload->>'age_band' = '13_17' and payload->'guardian_declared' <> 'true'::jsonb)
   or jsonb_typeof(payload->'policy_version') <> 'string' or payload->'terms_accepted' <> 'true'::jsonb
  then perform private.fail('invalid_input'); end if;
  select * into strict current_policy from private.policy for share;
  if payload->>'policy_version' <> current_policy.version then perform private.fail('version_conflict'); end if;
  insert into private.consents(id,age_band,guardian_declared,policy_version)
  values(uid,payload->>'age_band',(payload->>'guardian_declared')::boolean,current_policy.version)
  on conflict(id) do update set age_band=excluded.age_band, guardian_declared=excluded.guardian_declared,
   policy_version=excluded.policy_version, accepted_at=now()
  where private.consents.policy_version <> excluded.policy_version;
  result := '{"accepted":true}';
 when 'consent_decline' then
  delete from auth.users where id = uid;
  result := '{"deleted":true}';
 when 'invite_accept' then
  if not (payload ? 'code') or jsonb_typeof(payload->'code') <> 'string'
   or char_length(payload->>'code') <> (private.constants()->>'invite_length')::int
   or payload->>'code' !~ '^[0-9A-Z]+$' then perform private.fail('invalid_input'); end if;
  if access->>'status' = 'unregistered' then perform private.fail('invalid_input'); end if;
  result := '{"accepted":true}';
 end case;
 return result || jsonb_build_object('server_time',private.utc(clock_timestamp()));
exception when sqlstate 'PT401' or sqlstate 'PT403' or sqlstate 'PT404' or sqlstate 'PT409' or sqlstate 'PT422' or sqlstate 'PT429' then raise;
 when others then
  -- 中身・個人情報は記録しない。
  raise log 'street_api request_failed SQLSTATE=%', sqlstate;
  perform private.fail('request_failed');
end $$;
revoke all on function public.street_api(text,jsonb) from public, anon, authenticated;
grant execute on function public.street_api(text,jsonb) to anon, authenticated;

create function private.custom_access_token(event jsonb) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
 -- ->> で JSON の引用符を外す。
 if event->>'authentication_method' = 'password' and not exists(
  select 1 from private.members where id = (event->>'user_id')::uuid and review)
 then return '{"error":{"http_code":403,"message":"unauthorized"}}'::jsonb; end if;
 return jsonb_build_object('claims',event->'claims');
end $$;
grant usage on schema private to supabase_auth_admin;
grant select(id,review) on private.members to supabase_auth_admin;
create policy auth_hook_members on private.members for select to supabase_auth_admin using (true);
revoke all on all functions in schema private from public, anon, authenticated;
grant execute on function private.custom_access_token(jsonb) to supabase_auth_admin;

-- 秘密は DB 内で生成し、migration やログへ出さない。
do $$ begin
 perform vault.create_secret(encode(extensions.gen_random_bytes(32),'hex'), 'invite_key_1', '招待鍵 世代1');
end $$;
insert into private.streets(name, review) values ('池袋',false),('審査用の街',true);
