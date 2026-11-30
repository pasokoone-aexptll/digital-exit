-- Supabase の managing-user-data が許す auth.users の直接削除。
-- Storage API が全ファイルを削除し、業務データも消えた後だけ行う。
create function private.withdraw_auth(person uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 perform 1 from private.withdrawals where person_id=person and stage='auth' for update;
 if not found then return; end if;
 if exists(select 1 from storage.objects where owner_id=person::text
  or (bucket_id in ('avatars','street-icons') and pg_catalog.split_part(name,'/',1)=person::text)) then
  raise exception 'withdrawal_images_remaining';
 end if;
 delete from auth.users where id=person;
 delete from private.withdrawals where person_id=person;
end $$;
