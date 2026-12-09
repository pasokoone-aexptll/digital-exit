#!/usr/bin/env python3
"""P-37: 審査用の街・アカウント・見本を一度だけ作る。オーナーの端末で実行。"""
import argparse
import json
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import tempfile
import urllib.error
import urllib.parse
import urllib.request

import common


# spec/03 §4 の順。物理 NFC タグには書かない。
PLACES = (
    ('北池袋駅', 35.74124, 139.71677),
    ('池袋三丁目', 35.73494, 139.70428),
    ('要町駅', 35.73324, 139.69868),
    ('立教大学', 35.73008, 139.70293),
    ('目白駅', 35.72034, 139.70619),
    ('雑司ヶ谷霊園', 35.72266, 139.72012),
    ('東池袋四丁目', 35.72527, 139.72017),
)
ART = common.ROOT / 'app/DigitalExit/Assets.xcassets'


def request(base, key, path, method, data=None, content_type='application/json', upsert=False):
    body = json.dumps(data).encode() if content_type == 'application/json' and data is not None else data
    req = urllib.request.Request(base + path, data=body, method=method,
                                 headers={'apikey': key, 'Authorization': 'Bearer ' + key,
                                          'Content-Type': content_type, **({'x-upsert': 'true'} if upsert else {})})
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            raw = response.read()
            return json.loads(raw) if raw else {}
    except (urllib.error.HTTPError, urllib.error.URLError):
        raise ValueError('Auth または Storage の操作に失敗しました。') from None


def preflight(url, emails):
    quoted = ','.join(common.literal(value) for value in emails)
    query = """begin read only;
select json_build_object(
 'review_streets',(select count(*) from private.streets where review and name='審査用の街'),
 'review_area',(select count(*) from private.streets where review and area_xy is not null),
 'review_stickers',(select count(*) from private.stickers k join private.streets s on s.id=k.street_id where s.review),
 'review_users',(select count(*) from auth.users where email in (""" + quoted + """)),
 'review_samples',(select count(*) from private.review_samples),
 'review_jobs',(select count(*) from cron.job where jobname in ('p16-review-content','p16-review-presence') and active));
rollback;"""
    value = json.loads(next(line for line in common.sql(query, url).splitlines() if line.startswith('{')))
    if value != {'review_streets': 1, 'review_area': 0, 'review_stickers': 0,
                 'review_users': 0, 'review_samples': 0, 'review_jobs': 2}:
        raise ValueError('既存の審査用データか Cron が想定と違います。変更せず停止しました。')


def setup_statement(user_ids):
    rows = ',\n'.join(f"({n},{common.literal(name)},{lat},{lon})"
                      for n, (name, lat, lon) in enumerate(PLACES, 1))
    people = ','.join(f"({n},{common.literal(uid)})" for n, uid in enumerate(user_ids, 1))
    return f"""begin;
set local log_statement='none';
set local log_min_error_statement='panic';
create temporary table review_points(n int primary key,name text,lat numeric,lon numeric) on commit drop;
insert into review_points values {rows};
do $setup$
declare street uuid; g extensions.geometry; ring extensions.geometry; v_lat_lon jsonb; v_xy jsonb;
 member record; t timestamptz:=pg_catalog.clock_timestamp();
begin
 select id into strict street from private.streets where review and name='審査用の街' for update;
 if exists(select 1 from private.streets where id=street and area_xy is not null)
    or exists(select 1 from private.stickers where street_id=street)
    or exists(select 1 from private.review_samples) then raise exception 'review_not_empty'; end if;
 select extensions.st_makeline(extensions.st_transform(
   extensions.st_setsrid(extensions.st_makepoint(lon::float8,lat::float8),4326),
   private.geographic_projection(),private.street_projection()) order by n)
 into ring from review_points;
 g:=extensions.st_makepolygon(extensions.st_addpoint(ring,extensions.st_startpoint(ring)));
 if not extensions.st_isvalid(g) or extensions.st_area(g)<1 then raise exception 'invalid_review_polygon'; end if;
 if not extensions.st_covers(g,extensions.st_transform(extensions.st_setsrid(
   extensions.st_makepoint(139.71329,35.72805),4326),private.geographic_projection(),private.street_projection()))
   or not extensions.st_covers(g,extensions.st_transform(extensions.st_setsrid(
   extensions.st_makepoint(139.71435,35.72757),4326),private.geographic_projection(),private.street_projection()))
 then raise exception 'review_center_outside'; end if;
 select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('lat',lat,'lon',lon) order by n),
   pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('x',extensions.st_x(extensions.st_pointn(extensions.st_exteriorring(g),n)),
    'y',extensions.st_y(extensions.st_pointn(extensions.st_exteriorring(g),n))) order by n)
 into v_lat_lon,v_xy from review_points;
 update private.streets set area_version=1,area_lat_lon=v_lat_lon,area_xy=v_xy where id=street;
 insert into private.stickers(sticker_id,street_id,name,place,state,published_place)
 select 'DX1-'||pg_catalog.upper(pg_catalog.substr(pg_catalog.replace(pg_catalog.gen_random_uuid()::text,'-',''),1,16)),
   street,name,pg_catalog.jsonb_build_object('lat',lat,'lon',lon),'published',
   pg_catalog.jsonb_build_object('lat',lat,'lon',lon) from review_points;
 for member in select n,id::uuid id from (values {people}) q(n,id) loop
   if not exists(select 1 from auth.users where id=member.id) then raise exception 'review_auth_missing'; end if;
   insert into private.members(id,review) values(member.id,true);
   insert into private.consents(id,age_band,guardian_declared,policy_version)
     select member.id,'18_plus',false,version from private.policy;
   insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version)
     values(member.id,case member.n when 1 then 'review_one' else 'review_two' end,
       case member.n when 1 then 'review_one' else 'review_two' end,member.id||'/review.jpg',t);
   insert into private.street_icons(owner_id,street_id,path,published,published_at)
     values(member.id,street,pg_catalog.gen_random_uuid()::text||'.jpg',true,t);
 end loop;
 perform private.review_refresh(true);
end $setup$;
select json_agg(json_build_object('slot',slot,'avatar',avatar,'icon',icon) order by slot) from (
 select r.slot,p.avatar_path avatar,i.path icon from private.review_samples r
 join private.profiles p on p.id=r.person_id
 join private.street_icons i on i.owner_id=r.person_id and i.published
 union all
 select case p.name when 'review_one' then 'review1' else 'review2' end,p.avatar_path,i.path
 from private.profiles p join private.members m on m.id=p.id
 join private.street_icons i on i.owner_id=p.id and i.published
 where m.review and p.name in ('review_one','review_two')) x;
commit;"""


def image_bytes(index):
    source = ART / f'icon-art-{index}.imageset/icon.png'
    with tempfile.TemporaryDirectory(prefix='p37-image-') as folder:
        target = Path(folder) / 'icon.jpg'
        subprocess.run(['sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '85',
                        '-Z', '512', '--out', str(target), str(source)],
                       check=True, capture_output=True)
        data = target.read_bytes()
    if not data.startswith(b'\xff\xd8') or not 1 <= len(data) <= 2097152:
        raise ValueError('見本画像を JPEG に変換できませんでした。')
    return data


def image_objects(url):
    query = """begin read only;
select json_agg(json_build_object('slot',slot,'avatar',avatar,'icon',icon) order by slot) from (
 select r.slot,p.avatar_path avatar,i.path icon from private.review_samples r
 join private.profiles p on p.id=r.person_id
 join private.street_icons i on i.owner_id=r.person_id and i.published
 union all
 select case p.name when 'review_one' then 'review1' else 'review2' end,p.avatar_path,i.path
 from private.profiles p join private.members m on m.id=p.id
 join private.street_icons i on i.owner_id=p.id and i.published
 where m.review and p.name in ('review_one','review_two')) x;
rollback;"""
    objects = json.loads(next(line for line in common.sql(query, url).splitlines() if line.startswith('[')))
    if len(objects) != 5 or {item['slot'] for item in objects} != {'aoi', 'ren', 'mio', 'review1', 'review2'}:
        raise ValueError('審査用の画像の送り先が想定と違います。')
    return objects


def upload_images(base, key, objects, images, upsert=False):
    for item in objects:
        index = {'aoi': 1, 'ren': 2, 'mio': 3, 'review1': 1, 'review2': 2}[item['slot']]
        for bucket, path in (('avatars', item['avatar']), ('street-icons', item['icon'])):
            target = '/storage/v1/object/' + bucket + '/' + urllib.parse.quote(path, safe='/')
            request(base, key, target, 'POST', images[index - 1], 'image/jpeg', upsert=upsert)


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--local', action='store_true', help='ローカル Supabase にだけ試す')
    parser.add_argument('--images-only', action='store_true', help='DB 設定後に画像だけを再配置する')
    args = parser.parse_args()
    if args.local:
        status = json.loads(subprocess.check_output([str(common.CLI), 'status', '-o', 'json'],
                                                    cwd=common.ROOT / 'backend', stderr=subprocess.DEVNULL))
        if status['API_URL'] != 'http://127.0.0.1:56321':
            raise ValueError('ローカルの接続先が違います。')
        base, key, url, ref = status['API_URL'], status['SERVICE_ROLE_KEY'], None, None
    else:
        ref = common.project_ref()
        url = common.db_url(ref)
        base = f'https://{ref}.supabase.co'
        key = common.hidden('Dashboard > Project Settings > API Keys の service_role 鍵')
    if args.images_only:
        print('段: 画像の送り先を確認します。')
        objects = image_objects(url)
        images = [image_bytes(n) for n in (1, 2, 3)]
        common.confirm('審査用の5人の画像10件だけを配置し直します。')
        upload_images(base, key, objects, images, upsert=True)
        print('審査用の画像10件を配置しました。')
        return
    emails = [common.hidden(f'審査用アカウント{n}のメールアドレス') for n in (1, 2)]
    if len(set(emails)) != 2 or any(not value or any(c in value for c in '\r\n\x00') for value in emails):
        raise ValueError('審査用のメールアドレスが不正です。')
    if not args.local:
        specified = re.findall(r'`([^`\s]+@[^`\s]+)`',
                               (common.ROOT / 'spec/09-review-and-store.md').read_text())
        if emails != specified:
            raise ValueError('spec/09 §6-1 の審査用メールアドレスと一致しません。')
    preflight(url, emails)
    images = [image_bytes(n) for n in (1, 2, 3)]
    common.confirm('審査用の街の7点、アカウント2件と見本を作ります。既存の本番の街・会員は変更しません。')
    if ref:
        print('段: maintenance を更新します。')
        common.generate()
        common.cli('functions', 'deploy', 'maintenance', '--remote=' + ref, '--no-verify-jwt', '--yes')
    made = []
    passwords = [secrets.token_urlsafe(24) for _ in range(2)]
    try:
        print('段: Auth の審査用アカウントを作ります。')
        for email, password in zip(emails, passwords):
            user = request(base, key, '/auth/v1/admin/users', 'POST',
                           {'email': email, 'password': password, 'email_confirm': True})
            made.append(user['id'])
        print('段: 審査用の街と見本を DB に作ります。')
        answer = common.sql(setup_statement(made), url).splitlines()
    except Exception:
        for uid in made:
            try:
                request(base, key, '/auth/v1/admin/users/' + uid, 'DELETE')
            except Exception:
                pass
        raise
    if not args.local:
        for n, password in enumerate(passwords, 1):
            print('審査用アカウント', n, 'のパスワード（この画面でだけ表示）:', password)
    objects = json.loads(next(line for line in answer if line.startswith('[')))
    print('段: 審査用の画像を配置します。')
    upload_images(base, key, objects, images)
    print('審査用の街・7点・5人・見本・画像10件を作りました。Cron は既存の2件を使用します。')


def main():
    link = common.ROOT / 'backend/node_modules'
    made_link = not link.exists()
    had_work = common.WORK.exists()
    if made_link:
        link.symlink_to('../../../../backend/node_modules')
    try:
        run()
    finally:
        if made_link:
            link.unlink(missing_ok=True)
        # この実行で作った CLI 作業場所だけ消す。
        if not had_work:
            shutil.rmtree(common.WORK, ignore_errors=True)


if __name__ == '__main__':
    common.guarded_main(main)
