#!/usr/bin/env python3
"""本番に今あるものを、読むだけで一覧にする（オーナーの指示 2026-12-09「全部把握してリセット」）。何も変えない。

出すもの：リセットで残した表の中身（街・ステッカー・規約・規約の版・禁止語・招待の鍵の記録）、
Vault の秘密の名前（値は出さない）、定期の処理、Storage、空でない表、private 以外の自作のスキーマ。
"""
import common

STATEMENT = r"""begin read only;
select '== 街';
select '  '||s.name||' review='||s.review||' 範囲='||(s.area_lat_lon is not null)||' ステッカー='||(select count(*) from private.stickers k where k.street_id=s.id) from private.streets s order by s.review, s.name;
select '== ステッカー（街・名前・状態・作った日・場所）';
select '  '||t.name||' | '||k.name||' | '||k.state||' | '||to_char(k.created_at at time zone 'Asia/Tokyo','YYYY-MM-DD HH24:MI')||' | '||k.place::text from private.stickers k join private.streets t on t.id=k.street_id order by k.created_at;
select '== 規約';
select '  '||version||' '||terms_url||' '||privacy_url from private.policy;
select '== 規約の版（記録）';
select '  '||version from private.policy_versions order by version;
select '== 禁止語 '||count(*)||' 語' from private.filter_words;
select '  '||string_agg(word, '、' order by word) from private.filter_words;
select '== 禁止語の入った日';
select '  '||d||' '||n from (select to_char(created_at at time zone 'Asia/Tokyo','YYYY-MM-DD') d, count(*) n from private.filter_words group by 1) x order by d;
select '== 招待の鍵の記録 '||count(*)||' 行' from private.invite_key_retirement;
select '== Vault の秘密（名前と作った日だけ）';
select '  '||coalesce(name,'(名前なし)')||' '||to_char(created_at at time zone 'Asia/Tokyo','YYYY-MM-DD') from vault.secrets order by name, created_at;
select '== 定期の処理';
select '  '||jobname||' '||schedule||' active='||active from cron.job order by jobname;
select '== Storage';
select '  '||b.id||' public='||b.public||' 画像='||(select count(*) from storage.objects o where o.bucket_id=b.id) from storage.buckets b order by b.id;
select '== ログインの利用者 '||count(*) from auth.users;
select '== 空でない private の表';
select '  '||c.relname||' '||(xpath('/row/n/text()', query_to_xml(format('select count(*) as n from private.%I', c.relname), false, true, '')))[1]::text
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='private' and c.relkind in ('r','p')
   and (xpath('/row/n/text()', query_to_xml(format('select count(*) as n from private.%I', c.relname), false, true, '')))[1]::text<>'0'
 order by c.relname;
select '== private 以外の自作の表';
select '  '||n.nspname||'.'||c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where c.relkind in ('r','p') and n.nspname not in ('private','auth','storage','vault','cron','realtime','supabase_functions','supabase_migrations','extensions','graphql','graphql_public','net','pgsodium','pgsodium_masks','pg_catalog','information_schema','pgbouncer','_realtime','_analytics','net')
   and n.nspname not like 'pg_%'
 order by 1;
rollback;
"""


def main():
    ref = common.project_ref()
    url = common.db_url(ref)
    for line in common.sql(STATEMENT, url).splitlines():
        if line.strip() and line.strip() not in ('BEGIN', 'ROLLBACK'):
            print(line)
    print('（読むだけ。何も変えていません）')


if __name__ == '__main__':
    common.guarded_main(main)
