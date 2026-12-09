begin;
select plan(5);
select ok(to_regclass('public.p02_members') is null,'P-02 table removed');
select ok(to_regprocedure('public.p02_send(text)') is null,'P-02 sender removed');
select ok(not exists(select 1 from pg_namespace where nspname='p02_private'),'P-02 schema removed');
select ok(not exists(select 1 from pg_policies where schemaname='realtime' and tablename='messages' and policyname='p02_receive'),'P-02 policy removed');
select ok(exists(select 1 from pg_policies where schemaname='realtime' and tablename='messages'),'Business policies retained');
select * from finish();
rollback;
