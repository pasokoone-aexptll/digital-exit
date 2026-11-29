-- P-02 専用。業務の表・本番の配信は作らない。
create table public.p02_members (
  user_id uuid not null references auth.users(id) on delete cascade,
  topic text not null check (topic like 'p02:%'),
  primary key (user_id, topic)
);
alter table public.p02_members enable row level security;
revoke all on public.p02_members from anon, authenticated;
grant all on public.p02_members to service_role;

create schema p02_private;
grant usage on schema p02_private to authenticated;
create function p02_private.is_member(topic text) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.p02_members as m
    where m.user_id = (select auth.uid()) and m.topic = $1 and $1 like 'p02:%');
$$;
revoke all on function p02_private.is_member(text) from public, anon;
grant execute on function p02_private.is_member(text) to authenticated;

create policy p02_receive on realtime.messages for select to authenticated
using (extension in ('broadcast') and p02_private.is_member((select realtime.topic())));

create function public.p02_send(topic text) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if topic not like 'p02:%' then
    raise exception 'p02 topic required';
  end if;
  begin
    perform realtime.send('{"type":"changed","what":"chat"}'::jsonb, 'changed', topic, true);
  exception when others then
    null; -- 合図が失敗しても呼び元の操作を失敗させない。
  end;
end;
$$;
revoke all on function public.p02_send(text) from public, anon, authenticated;
grant execute on function public.p02_send(text) to service_role;
