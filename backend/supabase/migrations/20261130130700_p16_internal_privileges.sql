-- Supabase のロール別 default privileges に依存せず、内部関数を閉じる。
revoke all on function private.push_register(uuid,uuid,jsonb),
 private.withdraw_dispatch(uuid,text,jsonb), private.withdraw_data(uuid),private.withdraw_auth(uuid),
 private.cleanup(),private.cleanup_images(),private.cleanup_image_done(text,text),
 private.rotate_invite_key(),private.invoke_maintenance(text),private.push_wake(),private.review_refresh(boolean)
 from public,anon,authenticated;
