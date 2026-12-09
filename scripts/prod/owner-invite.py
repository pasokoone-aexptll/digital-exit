#!/usr/bin/env python3
"""オーナーが入り直すための招待と運営の印（オーナーの指示 2026-12-09）。オーナーの端末専用。

--invite：審査用でない有効な会員（確認用のテスト会員を優先）を発行者として、招待を1つ作り、
          QR の画像を .build/owner-invite/invite.png に書いて開く。中身は画面にも文書にも出さない。
--operator：運営がいないときだけ、名前で指定した審査用でない有効な会員に運営の印を付ける。
どちらも1つのトランザクションで、途中で失敗したら何も変わらない。
"""
import argparse
import os
import pathlib
import re
import subprocess
import common

MOCK = '6d6f636b-0000-4000-8000-000000000001'
OUT = pathlib.Path(__file__).resolve().parents[2] / '.build/owner-invite'


def invite_statement():
    return """begin;
set local log_statement='none';
set local log_min_error_statement='panic';
create temporary table invite_result(value text) on commit drop;
do $inv$
declare issuer uuid; made uuid; code text;
begin
 select m.id into issuer from private.members m
  where not m.review and m.withdrawn_at is null and m.suspended_at is null
  order by (m.id='""" + MOCK + """') desc, m.created_at limit 1;
 if issuer is null then insert into invite_result values('no_issuer'); return; end if;
 perform 1 from auth.users where id=issuer for update;
 begin
  made := private.invite_execute(issuer, '{}'::jsonb);
  code := private.invite_result(issuer, made)->>'code';
  if code is null or code !~ '^[0-9A-Z]{16}$' then raise exception 'bad_code'; end if;
  insert into invite_result values('code:'||code);
 exception when others then
  insert into invite_result values('failed:'||sqlerrm);
 end;
end $inv$;
select value from invite_result;
commit;
"""


def operator_statement(name):
    who = common.literal(name)
    return """begin;
set local log_statement='none';
set local log_min_error_statement='panic';
create temporary table op_result(value text) on commit drop;
lock table private.members in share row exclusive mode;
do $op$
declare me uuid;
begin
 if exists(select 1 from private.members where operator and withdrawn_at is null) then
  insert into op_result values('operator_exists'); return; end if;
 select m.id into me from private.members m join private.profiles p on p.id=m.id
  where p.name=""" + who + """ and not m.review and m.withdrawn_at is null and m.suspended_at is null;
 if me is null then insert into op_result values('member_missing'); return; end if;
 update private.members set operator=true where id=me;
 insert into op_result values('done');
end $op$;
select value from op_result;
commit;
"""


# CoreImage の QR（誤り訂正 H）。16文字の英大文字と数字は Alphanumeric の Version 2 になる。
SWIFT = r'''
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
let code = readLine()!
let filter = CIFilter(name: "CIQRCodeGenerator")!
filter.setValue(code.data(using: .ascii), forKey: "inputMessage")
filter.setValue("H", forKey: "inputCorrectionLevel")
let qr = filter.outputImage!.transformed(by: CGAffineTransform(scaleX: 24, y: 24)).transformed(by: CGAffineTransform(translationX: 72, y: 72))
let image = qr.composited(over: CIImage(color: .white)).cropped(to: CGRect(x: 0, y: 0, width: qr.extent.maxX + 72, height: qr.extent.maxY + 72))
let context = CIContext()
let cg = context.createCGImage(image, from: image.extent)!
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, cg, nil)
guard CGImageDestinationFinalize(dest) else { exit(1) }
'''


def render(code):
    OUT.mkdir(parents=True, exist_ok=True)
    os.chmod(OUT, 0o700)
    target = OUT / 'invite.png'
    source = OUT / 'qr.swift'
    source.write_text(SWIFT)
    result = subprocess.run(['swift', str(source), str(target)], input=code + '\n', text=True, capture_output=True)
    source.unlink()
    if result.returncode:
        raise ValueError('QR の画像を作れませんでした（招待は作られています。アプリの招待の画面や運営の画面からは消せます）。')
    os.chmod(target, 0o600)
    return target


MESSAGES = {'no_issuer': '発行者になれる会員がいません。変更なし。',
            'operator_exists': 'もう運営がいます。変更なし。',
            'member_missing': 'その名前の有効な会員が見つかりません。変更なし。',
            'done': '運営の印を付けました。'}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--ref')
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--invite', action='store_true')
    mode.add_argument('--operator', action='store_true')
    args = parser.parse_args()
    ref = common.project_ref(args.ref)
    url = common.db_url(ref)
    if args.invite:
        common.confirm('本番に招待を1つ作ります（発行者はテスト会員など、審査用でない有効な会員）。')
        statement = invite_statement()
    else:
        name = input('運営にする会員の名前（@ なし）: ').strip()
        if not name or any(c in name for c in ('\x00', '\n', '\r', '$op$')):
            raise ValueError('入力が不正です。')
        common.confirm('本番で、その会員に運営の印を付けます（運営がいないときだけ）。')
        statement = operator_statement(name)
    result = common.sql(statement, url).splitlines()
    status = next((line for line in result if line in MESSAGES or line.startswith(('failed:', 'code:'))), None)
    if status is None:
        raise ValueError('結果を確認できません。')
    if status.startswith('failed:'):
        print('失敗しました。何も変わっていません。理由：' + re.sub(r'[^a-z_]', '', status[len('failed:'):])[:40])
        raise SystemExit(1)
    if status.startswith('code:'):
        target = render(status[len('code:'):])
        print('招待を1つ作りました。QR の画像を開きます：' + str(target))
        subprocess.run(['open', str(target)])
        return
    print(MESSAGES[status])


if __name__ == '__main__':
    common.guarded_main(main)
