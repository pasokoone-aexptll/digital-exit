-- 適用済み P-02 の確かめ用だけを依存順に消す。業務の認可は変更しない。
drop policy if exists p02_receive on realtime.messages;
drop function if exists public.p02_send(text);
drop function if exists p02_private.is_member(text);
drop table if exists public.p02_members;
drop schema if exists p02_private;
