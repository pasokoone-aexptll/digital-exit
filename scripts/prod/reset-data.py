#!/usr/bin/env python3
"""本番のデータを初めの状態に戻す（オーナーの指示 2026-12-09）。オーナーの端末専用。

残すもの：街（名前・範囲）、ステッカー（場所と状態）、禁止語、規約の版、招待の鍵。
          「審査用の街」の行は migration が作り、deploy の確かめが要るので残す（中の人・PIN などは消える）。
消すもの：それ以外のすべて。会員・ログインの利用者（審査用も）・プロフィール・街のアイコン・PIN・投稿・
          通知・通報・運営の記録・審査用の見本、Storage の画像すべて。

順番：
1. 消す前の数を出し、「はい」で続ける。
2. Storage の画像を Storage の API（Supabase CLI の storage rm）で消す。SQL では消さない
   （公式の文書：SQL で消すと、ファイルが残って孤児になる）。
3. 1つのトランザクションで表を空にし、ログインの利用者を消す。途中で失敗したら、この段は何も変わらない。
   失敗したら、もう一度実行してよい（2 は消すものがなければ何もしない）。
"""
import subprocess
from pathlib import Path
import common

# 残す表。ここにない private の表は、すべて空にする。
KEEP = ('streets', 'stickers', 'filter_words', 'policy', 'policy_versions', 'invite_key_retirement')
BATCH = 100


def ensure_cli():
    # worktree には node_modules がない。そのときは本体の checkout の CLI を使う。
    if common.CLI.exists():
        return
    top = subprocess.run(['git', 'rev-parse', '--path-format=absolute', '--git-common-dir'],
                         cwd=common.ROOT, text=True, capture_output=True).stdout.strip()
    candidate = Path(top).parent / 'backend/node_modules/.bin/supabase'
    if not candidate.exists():
        raise ValueError('Supabase CLI が見つかりません。')
    common.CLI = candidate


def keep_list():
    return ','.join(common.literal(t) for t in KEEP)


def summary_statement():
    return f"""select 'table '||c.relname||' '||(xpath('/row/n/text()', query_to_xml(format('select count(*) as n from private.%I', c.relname), false, true, '')))[1]::text
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='private' and c.relkind in ('r','p') and c.relname not in ({keep_list()})
 order by c.relname;
select 'users '||count(*) from auth.users;
select 'objects '||bucket_id||' '||count(*) from storage.objects group by bucket_id order by bucket_id;
select 'keep_streets '||count(*) from private.streets;
select 'keep_stickers '||count(*) from private.stickers;
select 'keep_words '||count(*) from private.filter_words;
"""


def objects_statement():
    return "select bucket_id||'/'||name from storage.objects order by bucket_id, name;"


def reset_statement():
    return f"""begin;
set local log_statement='none';
set local log_min_error_statement='panic';
do $reset$ declare names text; begin
 select string_agg(format('private.%I', c.relname), ',' order by c.relname) into names
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='private' and c.relkind in ('r','p') and c.relname not in ({keep_list()});
 -- CASCADE は使わない（残す表へ広がらない。並べ忘れた表があれば失敗して何も変わらない）。
 execute 'truncate table '||names;
 delete from auth.users;
end $reset$;
select 'done';
commit;
"""


def parse(lines):
    return [line for line in lines.splitlines() if line.strip()]


def main():
    ensure_cli()
    ref = common.project_ref()
    url = common.db_url(ref)
    print('今の数（消すもの）：')
    rows = parse(common.sql(summary_statement(), url))
    for row in rows:
        print('  ' + row)
    common.confirm('上の「table」「users」「objects」をすべて消します（元に戻せません）。街・ステッカー・禁止語・規約の版は残します。')
    paths = parse(common.sql(objects_statement(), url))
    print(f'Storage の画像を消しています（{len(paths)} 件）。')
    for start in range(0, len(paths), BATCH):
        chunk = paths[start:start + BATCH]
        common.cli('storage', 'rm', *('ss:///' + p for p in chunk), f'--remote={ref}', '--experimental', '--yes')
    left = parse(common.sql(objects_statement(), url))
    if left:
        raise ValueError('Storage に画像が残っています。')
    print('表を空にし、ログインの利用者を消しています。')
    result = parse(common.sql(reset_statement(), url))
    if 'done' not in result:
        raise ValueError('結果を確認できません。')
    print('消したあとの数：')
    for row in parse(common.sql(summary_statement(), url)):
        print('  ' + row)
    print('終わりました。各 iPhone のアプリは一度消して入れ直してください（古いログインが端末に残るため）。')


if __name__ == '__main__':
    common.guarded_main(main)
