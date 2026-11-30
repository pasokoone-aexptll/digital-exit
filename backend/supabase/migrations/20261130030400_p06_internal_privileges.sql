-- Supabase の既定権限に依存せず、内部関数を明示的に閉じる。
-- Storage policy が使う2関数だけは authenticated に EXECUTE が必要。
revoke all on function private.name_trim(text),private.name_invalid(text),
 private.invite_validate(uuid,text),private.profile_result(uuid),private.image_valid(text,text),
 private.icon_result(uuid),private.profile_dispatch(uuid,text,jsonb),private.image_session()
 from public,anon,authenticated;
