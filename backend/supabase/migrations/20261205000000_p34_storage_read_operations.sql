-- hosted Storage の認証付き取得の情報照会も、同じ画像の読む権限で許可する。
drop policy p06_image_select on storage.objects;
create policy p06_image_select on storage.objects for select to authenticated using (
 (storage.allow_any_operation(array['object.get_authenticated','object.get_authenticated_info']) and private.image_readable(bucket_id,name))
 or (storage.allow_only_operation('object.upload') and private.image_writable(bucket_id,name))
);

drop policy p14_report_image_select on storage.objects;
create policy p14_report_image_select on storage.objects for select to authenticated using (
 storage.allow_any_operation(array['object.get_authenticated','object.get_authenticated_info']) and private.report_image_readable(bucket_id,name)
);
