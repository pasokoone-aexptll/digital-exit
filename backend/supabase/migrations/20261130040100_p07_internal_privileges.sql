-- Supabase の既定権限にも依存せず、招待の内部関数を閉じる。
revoke all on function private.invite_current_key(),private.invite_code(uuid,integer,bigint),
 private.invite_state(private.invitations,timestamptz),private.invite_result(uuid,uuid),
 private.invite_execute(uuid,jsonb),private.invite_dispatch(uuid,text,jsonb)
 from public,anon,authenticated;
