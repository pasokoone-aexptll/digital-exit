#!/usr/bin/env python3
"""オーナーの端末からだけ実行する。お知らせ1件とその配信記録だけを作成・削除する。"""
import json
import time
import uuid
import common


def cleanup_sql(notice, outbox):
    return (f"begin; delete from private.push_outbox where id={common.literal(outbox)}::uuid; "
            f"delete from private.notifications where id={common.literal(notice)}::uuid; commit;")


def main():
    ref = common.project_ref()
    url = common.db_url(ref)
    email = common.hidden('オーナーのメールアドレス')
    person = common.sql("select m.id from private.members m join auth.users u on u.id=m.id "
                        "where m.operator and u.email="+common.literal(email)+";", url)
    person = str(uuid.UUID(person))
    count = int(common.sql("select count(*) from private.push_devices where person_id="+common.literal(person)+"::uuid;", url))
    if count != 1:
        raise ValueError('オーナーの Push 登録を実機1台だけにしてから実行してください。')
    common.confirm('本人だけに確認用のお知らせを1件作り、実機へ Push を送ります。終了時にお知らせと配信記録を消します。')
    notice = str(uuid.uuid4()); outbox = str(uuid.uuid4())
    try:
        # 先に UUID を決め、応答を受け取れないときも同じ行を後始末する。
        common.sql(f"""begin;
          insert into private.notifications(id,recipient_id,kind)
          values({common.literal(notice)}::uuid,{common.literal(person)}::uuid,'report_handled');
          insert into private.push_outbox(id,notification_id)
          values({common.literal(outbox)}::uuid,{common.literal(notice)}::uuid);
          commit;""", url)
        print('お知らせ1件を作成しました。Ctrl-C でも後始末します。')
        previous = None
        while True:
            result = json.loads(common.sql(f"""select json_build_object('sent',
              (select count(*) from private.push_deliveries where outbox_id={common.literal(outbox)}::uuid),
              'pending',(select count(*) from private.push_outbox where id={common.literal(outbox)}::uuid and state='pending'));
              """, url))
            if result != previous:
                print(f"送信成功 {int(result['sent'])}件、待機 {int(result['pending'])}件")
                previous = result
            if result['sent'] or not result['pending']:
                break
            time.sleep(1)  # 端末スクリプトの表示更新だけ。配信の再送は既存 Cron に任せる。
        input('iPhone の通知を確認したら Enter（送信成功は APNs の受付数です）: ')
    finally:
        common.sql(cleanup_sql(notice, outbox), url)
        print('確認用お知らせと配信記録を削除しました。')


if __name__ == '__main__':
    common.guarded_main(main)
