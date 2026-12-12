-- ローカル専用。本番の版は P-21 で投入する。
insert into private.policy(singleton,version,terms_url,privacy_url)
values(true,'local-dev','https://hello.dreamcloud.sh/terms/','https://hello.dreamcloud.sh/privacy/')
on conflict(singleton) do nothing;

insert into private.policy_versions(version)
select version from private.policy
on conflict do nothing;
