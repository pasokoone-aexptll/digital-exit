-- P-05: migration 実行者の default privileges に依存せず内部関数を非公開にする。
revoke all on function private.command_handlers() from public, anon, authenticated;
revoke all on function private.command_result(uuid,private.commands) from public, anon, authenticated;
revoke all on function private.command_dispatch(uuid,text,jsonb) from public, anon, authenticated;
