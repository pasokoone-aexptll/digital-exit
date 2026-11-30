#!/usr/bin/env python3
"""禁止語を内容を表示せずに取り込む。既存の語は保持し、重複はまとめる。"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

DEFAULT_FILE = Path(__file__).resolve().parent.parent / 'backend/supabase/filter_words.local.txt'


def database_sql(statement, db_url=None):
    # 接続文字列は子プロセスの引数やエラーに出さない。
    env = os.environ.copy()
    if db_url:
        env['PGDATABASE'] = db_url
        command = ['psql', '-X', '-At', '-v', 'ON_ERROR_STOP=1']
    else:
        command = ['docker', 'exec', '-i', 'supabase_db_digital-exit', 'psql', '-X', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1']
    result = subprocess.run(command, input=statement, text=True, capture_output=True, env=env)
    if result.returncode:
        raise ValueError('DB への取り込みに失敗しました（内容は表示しません）。')
    return result.stdout.strip()


def load(path, db_url=None):
    if not path.exists():
        print('禁止語ファイルなし：変更なし')
        return
    words = list(dict.fromkeys(line for line in path.read_text(encoding='utf-8').splitlines() if line.strip() and not line.startswith('#')))
    limits = json.loads(database_sql('select private.constants();', db_url))
    if len(words) > limits['filter_words_max'] or any(not limits['filter_word_min'] <= len(word) <= limits['filter_word_max'] or '\x00' in word for word in words):
        raise ValueError('禁止語の長さまたは件数が仕様の範囲外です（内容は表示しません）。')
    # JSONをSQL文字列としてエスケープし、stdinだけで渡す。DB側でも既存語との合計上限を検査。
    encoded = json.dumps(words, ensure_ascii=True).replace("'", "''")
    database_sql("begin; set local standard_conforming_strings=on; set local log_statement='none'; set local log_min_error_statement='panic'; "
                 "lock table private.filter_words in exclusive mode; "
                 f"insert into private.filter_words(word) select value from jsonb_array_elements_text('{encoded}'::jsonb) "
                 "where not exists(select 1 from private.filter_words w where w.word=value); commit;", db_url)
    print('禁止語の取り込み完了（重複を除外）')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--file', type=Path, default=DEFAULT_FILE)
    parser.add_argument('--db-url', help='psqlの接続先。省略時はローカルのDocker DB。')
    args = parser.parse_args()
    try:
        load(args.file, args.db_url)
    except (ValueError, OSError, UnicodeError):
        print('禁止語の取り込みを中止しました。ファイル・長さ・件数・接続を確認してください（内容は表示しません）。', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
