import postgres from 'npm:postgres@3.4.7';
import { createClient } from 'npm:@supabase/supabase-js@2.87.1';
import { timingSafeEqual } from 'node:crypto';
import { APNs, type Device } from './apns.ts';
import { FCM, type FCMDevice } from './fcm.ts';
import texts from './push-text.json' with { type: 'json' };

const env = (name: string) => { const v = Deno.env.get(name); if (!v) throw new Error('missing_configuration'); return v; };
let apns: APNs | undefined;
let fcm: FCM | undefined;
export async function handler(request: Request): Promise<Response> {
  const secret = Deno.env.get('MAINTENANCE_SECRET');
  const supplied = request.headers.get('apikey');
  const encoder = new TextEncoder();
  if (!secret || !supplied || encoder.encode(secret).length !== encoder.encode(supplied).length || !timingSafeEqual(encoder.encode(secret), encoder.encode(supplied))) return new Response(null, { status: 401 });
  if (request.method !== 'POST') return new Response(null, { status: 405 });
  let task: string;
  try { task = (await request.json()).task; } catch { return new Response(null, { status: 400 }); }
  if (!['push', 'cleanup', 'withdrawals', 'review'].includes(task)) return new Response(null, { status: 400 });
  const sql = postgres(env('MAINTENANCE_DB_URL'), { max: 1, prepare: false, onnotice: () => {} });
  try {
    const [{ c }] = await sql`select private.constants() c`;
    // 新しい secret key を SDK に渡す。鍵を JWT とみなす処理はしない。
    const key = Deno.env.get('MAINTENANCE_API_KEY') ?? JSON.parse(env('SUPABASE_SECRET_KEYS')).default;
    const admin = createClient(env('SUPABASE_URL'), key, { auth: { persistSession: false, autoRefreshToken: false } });
    const remove = async (bucket: string, path: string) => {
      const { error } = await admin.storage.from(bucket).remove([path]);
      if (error) { console.error('storage_delete_failed', error.name); throw new Error('storage_delete_failed'); }
    };
    if (task === 'push') {
      const pending = await sql`select id,notification_id from private.push_pending()`;
      for (const item of pending) {
        await sql.begin(async tx => {
          // 通常操作・退会と同じ Auth → 通知 → outbox の順。送信完了まで保持する。
          await tx`select u.id from auth.users u join private.notifications n on n.recipient_id=u.id where n.id=${item.notification_id} for update of u`;
          const [notice] = await tx`select n.* from private.notifications n join private.members m on m.id=n.recipient_id
            where n.id=${item.notification_id} and m.withdrawn_at is null and m.suspended_at is null
            and private.notification_active(n,clock_timestamp()) for update of n`;
          const [outbox] = await tx`select * from private.push_outbox where id=${item.id} and state='pending' and next_attempt_at<=clock_timestamp() for update skip locked`;
          if (!outbox) return;
          if (!notice) { await tx`update private.push_outbox set state='cancelled',finished_at=clock_timestamp() where id=${item.id}`; return; }
          const devices = await tx`select d.* from private.push_devices d join auth.sessions s on s.id=d.session_id
            where d.person_id=${notice.recipient_id} and (s.not_after is null or s.not_after>clock_timestamp())
            and not exists(select 1 from private.push_deliveries x where x.outbox_id=${item.id} and x.session_id=d.session_id) for update of d`;
          let failed = false;
          for (const device of devices) {
            const [{ active }] = await tx`select private.notification_active(n,clock_timestamp()) active from private.notifications n where id=${item.notification_id}`;
            if (!active) { await tx`update private.push_outbox set state='cancelled',finished_at=clock_timestamp() where id=${item.id}`; return; }
            const text = texts[('txt.push.' + notice.kind) as keyof typeof texts];
            if (!text) throw new Error('unknown_push_kind');
            // アイコンの数：送る時点の、その人のお知らせの一覧の件数（3 の 2-11。一覧と同じ条件で数える）。
            const [{ badge }] = await tx`select count(*)::int badge from private.notifications n
              where n.recipient_id=${notice.recipient_id} and private.notification_active(n,clock_timestamp())`;
            let result: 'sent' | 'invalid' | 'retry' = 'retry';
            try {
              if (device.platform === 'fcm') {
                if (!fcm) {
                  const service = JSON.parse(env('FCM_SERVICE_ACCOUNT_JSON'));
                  fcm = new FCM({ projectID: env('FCM_PROJECT_ID'), clientEmail: service.client_email,
                    privateKey: service.private_key, endpoint: Deno.env.get('FCM_SEND_URL'), oauthEndpoint: Deno.env.get('FCM_OAUTH_URL') });
                }
                result = await fcm.send(device as FCMDevice, text, badge, notice.kind);
              } else {
                apns ??= new APNs({ key: env('APNS_PRIVATE_KEY').replaceAll('\\n', '\n'), keyID: env('APNS_KEY_ID'), teamID: env('APNS_TEAM_ID'),
                  topic: 'sh.dreamcloud.exit', refreshSeconds: c.apns_refresh_seconds, timeoutMS: c.worker_timeout_ms,
                  development: Deno.env.get('APNS_DEVELOPMENT_URL'), production: Deno.env.get('APNS_PRODUCTION_URL') });
                result = await apns.send(device as Device, text, badge);
              }
            } catch { /* DB に再試行だけを記録。 */ }
            if (result === 'retry') failed = true;
            else {
              await tx`insert into private.push_deliveries values(${item.id},${device.session_id}) on conflict do nothing`;
              if (result === 'invalid') await tx`delete from private.push_devices where session_id=${device.session_id} and token=${device.token} and environment=${device.environment}`;
            }
          }
          const delay = c.push_retry_seconds[outbox.attempts];
          if (failed && delay !== undefined) await tx`update private.push_outbox set attempts=attempts+1,next_attempt_at=clock_timestamp()+make_interval(secs=>${delay}) where id=${item.id}`;
          else await tx`update private.push_outbox set attempts=attempts+1,state=${failed || devices.length === 0 ? 'cancelled' : 'sent'},finished_at=clock_timestamp() where id=${item.id}`;
        });
      }
    } else if (task === 'cleanup') {
      for (const image of await sql`select * from private.cleanup_images() ci where not exists(select 1 from private.withdrawals w where (split_part(path,'/',1)=w.person_id::text or exists(select 1 from private.street_icons i where bucket='street-icons' and i.path=ci.path and i.owner_id=w.person_id)))`) {
        await sql.begin(async tx => {
          // Storage の書き込みは既存 image_writable が同じ Auth 行をロックする。
          await tx`select id from auth.users where id::text=split_part(${image.path},'/',1) or id in(select owner_id from private.street_icons where ${image.bucket}='street-icons' and path=${image.path}) for update`;
          // 通報の証拠取得・画像公開との競争も直列化して、候補を再検査する。
          await tx`select id from private.profiles where id::text=split_part(${image.path},'/',1) or id in(select owner_id from private.street_icons where ${image.bucket}='street-icons' and path=${image.path}) for update`;
          await tx`select id from private.street_icons where path=${image.path} for update`;
          const eligible = await tx`select 1 from private.cleanup_images() where bucket=${image.bucket} and path=${image.path}`;
          if (!eligible.length) return;
          await remove(image.bucket, image.path);
          await tx`select private.cleanup_image_done(${image.bucket},${image.path})`;
        });
      }
    } else if (task === 'withdrawals') {
      for (const w of await sql`select * from private.withdrawals where next_attempt_at<=clock_timestamp() order by person_id`) {
        // セッション単位の advisory lock。Storage API をまたぐため DB の行ロックは保持しない。
        const [{ locked }] = await sql`select pg_try_advisory_lock(hashtextextended(${w.person_id},0)) locked`;
        if (!locked) continue;
        try {
          const [due] = await sql`select * from private.withdrawals where person_id=${w.person_id} and next_attempt_at<=clock_timestamp()`;
          if (!due) continue;
          if (due.stage === 'data') {
            const images = await sql`select bucket_id,name from storage.objects where bucket_id in ('avatars','street-icons') and (split_part(name,'/',1)=${w.person_id} or owner_id=${w.person_id} or (bucket_id='street-icons' and name in(select path from private.street_icons where owner_id=${w.person_id})))`;
            for (const image of images) await remove(image.bucket_id, image.name);
            await sql`select private.withdraw_data(${w.person_id})`;
          }
          await sql`select private.withdraw_auth(${w.person_id})`;
        } catch (error) {
          console.error('withdrawal_failed', (error as {code?:string}).code ?? (error as Error).name);
          await sql`update private.withdrawals set next_attempt_at=clock_timestamp()+make_interval(secs=>${c.withdraw_retry_seconds}) where person_id=${w.person_id}`;
        } finally { await sql`select pg_advisory_unlock(hashtextextended(${w.person_id},0))`; }
      }
    } else {
      await sql.begin(async tx => {
        await tx`select private.review_refresh(true)`;
        const samples = await tx`select p.avatar_path,i.path from private.review_samples r join private.profiles p on p.id=r.person_id join private.street_icons i on i.owner_id=r.person_id where i.published`;
        if (!samples.length) return;
        // ローカルの連携試験だけが画像を渡す。本番の既存画像は P-37 で配置し、毎時上書きしない。
        const encoded = Deno.env.get('REVIEW_IMAGE_BASE64');
        if (encoded && samples.length) {
          const image = Uint8Array.from(atob(encoded), x => x.charCodeAt(0));
          for (const sample of samples) for (const [bucket, path] of [['avatars', sample.avatar_path], ['street-icons', sample.path]]) {
            const { error } = await admin.storage.from(bucket).upload(path, image, { contentType: 'image/jpeg', upsert: true });
            if (error) throw new Error('review_image_failed');
          }
        }
      });
    }
    return Response.json({ ok: true });
  } catch (error) {
    // 診断は分類だけ。SQL・トークン・本文・秘密の値をログに出さない。
    console.error('maintenance_failed', (error as { code?: string; name?: string }).code ?? (error as Error).name);
    return Response.json({ ok: false }, { status: 500 });
  }
  finally { await sql.end(); }
}
if (import.meta.main) Deno.serve(handler);
