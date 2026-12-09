#!/usr/bin/env python3
"""P-22: 最初の会員・運営を一度だけ作る。オーナーの端末専用。"""
import common


def statement(email):
    if not email or any(c in email for c in ('\x00', '\n', '\r', '$owner$')):
        raise ValueError('入力が不正です。')
    # メールは stdin の SQL 内だけ。文・失敗した文を DB ログに記録させない。
    return """begin;
set local standard_conforming_strings=on;
set local log_statement='none';
set local log_min_error_statement='panic';
lock table private.members in exclusive mode;
lock table private.policy, private.consents in share mode;
create temporary table owner_result(value text) on commit drop;
""" + "do $owner$ declare person uuid; begin\n" + f"""
select id into person from auth.users where lower(email)=lower({common.literal(email)}) for update;
if person is null then
 insert into owner_result values('auth_missing');
elsif not exists(select 1 from private.consents c join private.policy p on p.version=c.policy_version where c.id=person) then
 insert into owner_result values('consent_required');
elsif exists(select 1 from private.members where id=person) then
 insert into owner_result values('already_done');
elsif exists(select 1 from private.members) then
 insert into owner_result values('members_exist');
else
 insert into private.members(id,operator) values(person,true);
 insert into owner_result values('created');
end if;
end $owner$;
select value from owner_result;
commit;
"""


MESSAGES = {'auth_missing': 'ログインの利用者がいません。先にアプリでログインしてください。',
            'consent_required': '今の版への同意がありません。先にアプリで同意してください。',
            'already_done': '済み（既に会員です。変更なし）。',
            'members_exist': 'ほかの会員がいるため中止しました。変更なし。',
            'created': '最初の会員を作り、運営の印を付けました。'}


def main():
    ref = common.project_ref()
    url = common.db_url(ref)
    email = common.hidden('オーナーのメールアドレス').strip()
    # DO の dollar quote 終端も含め、SQL 文字列に入り得る値を安全にする。
    if '$owner$' in email:
        raise ValueError('入力が不正です。')
    common.confirm('同意済みの利用者を最初の会員・運営にします。')
    result = common.sql(statement(email), url).splitlines()
    status = next((line for line in result if line in MESSAGES), None)
    if status is None:
        raise ValueError('結果を確認できません。')
    print(MESSAGES[status])
    if status not in ('created', 'already_done'):
        raise SystemExit(1)


if __name__ == '__main__':
    common.guarded_main(main)
