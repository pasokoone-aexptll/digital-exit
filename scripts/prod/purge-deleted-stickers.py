#!/usr/bin/env python3
"""「消した」状態（state='deleted'）のステッカーの行を、本番から本当に消す（オーナーの指示 2026-12-09）。オーナーの端末専用。

消す前に行を出し、「はい」で続ける。ほかのステッカーの交換先として指されている行は消さない（あれば止まる）。
1つのトランザクションで、途中で失敗したら何も変わらない。
"""
import common

LIST = """select k.name||' | '||k.sticker_id||' | '||to_char(k.created_at at time zone 'Asia/Tokyo','YYYY-MM-DD HH24:MI')
 from private.stickers k where k.state='deleted' order by k.created_at;"""

PURGE = """begin;
do $purge$ begin
 if exists(select 1 from private.stickers a join private.stickers d on a.replacement_id=d.id where d.state='deleted' and a.state<>'deleted') then
  raise exception 'referenced';
 end if;
 update private.stickers set replacement_id=null where state='deleted';
 delete from private.checkin_attempts where sticker_id in (select id from private.stickers where state='deleted');
 delete from private.stickers where state='deleted';
end $purge$;
select 'left '||count(*) from private.stickers where state='deleted';
select 'stickers '||count(*) from private.stickers;
commit;
"""


def main():
    ref = common.project_ref()
    url = common.db_url(ref)
    rows = [r for r in common.sql(LIST, url).splitlines() if r.strip()]
    if not rows:
        print('「消した」状態のステッカーはありません。')
        return
    print('消す行（名前 | ID | 作った日）：')
    for row in rows:
        print('  ' + row)
    common.confirm(f'上の {len(rows)} 行を本番から消します（元に戻せません）。公開中などほかのステッカーは変えません。')
    for line in common.sql(PURGE, url).splitlines():
        if line.startswith(('left ', 'stickers ')):
            print('  ' + line)
    print('終わりました。')


if __name__ == '__main__':
    common.guarded_main(main)
