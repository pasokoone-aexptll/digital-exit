#!/usr/bin/env python3
"""P-02 のファイルを変えず、既存の password fixture に審査用の印を付ける。
この準備はローカルのテスト実行中だけ。アプリの認証制限は緩めない。
"""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent

def sql(value):
    subprocess.run(['docker','exec','-i','supabase_db_digital-exit','psql','-U','postgres','-v','ON_ERROR_STOP=1'],
                   input=value, text=True, check=True, stdout=subprocess.DEVNULL)

try:
    sql('''
    create function private.p04_probe_fixture() returns trigger
    language plpgsql security definer set search_path = '' as $$
    begin
      if TG_OP = 'INSERT' then
        if new.email ~ '^p02-[0-9a-f-]+@example[.]test$' then
          insert into private.members(id,review) values(new.id,true);
        end if;
        return new;
      end if;
      if old.email ~ '^p02-[0-9a-f-]+@example[.]test$' then
        delete from private.members where id=old.id;
      end if;
      return old;
    end $$;
    create trigger p04_probe_create after insert on auth.users for each row execute function private.p04_probe_fixture();
    create trigger p04_probe_delete before delete on auth.users for each row execute function private.p04_probe_fixture();
    ''')
    result = subprocess.run([sys.executable, str(ROOT/'scripts/p02-test.py')], cwd=ROOT)
finally:
    sql('''
    drop trigger if exists p04_probe_create on auth.users;
    drop trigger if exists p04_probe_delete on auth.users;
    drop function if exists private.p04_probe_fixture();
    ''')
sys.exit(result.returncode)
