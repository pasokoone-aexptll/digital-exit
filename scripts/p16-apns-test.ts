import { createServer } from 'node:http2';
import { once } from 'node:events';
import { APNs } from '../backend/supabase/functions/maintenance/apns.ts';
import texts from '../backend/supabase/functions/maintenance/push-text.json' with { type: 'json' };
const assert = (value: unknown, label: string) => { if (!value) throw new Error(label); };
const c = JSON.parse(Deno.env.get('P16_CONSTANTS')!);
Deno.test('HTTP/2 APNs: ES256・全7文言・環境・接続終了・再署名・失敗', async () => {
  const keys = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const der = new Uint8Array(await crypto.subtle.exportKey('pkcs8', keys.privateKey));
  const key = btoa(String.fromCharCode(...der));
  const records: { headers: Record<string, unknown>; body: string; environment: string }[] = [];
  const servers = [createServer(), createServer()];
  let reason = ''; let opened = 0; let closed = 0;
  const endpoints: string[] = [];
  for (const [i, server] of servers.entries()) {
    server.on('session', session => { opened++; session.once('close', () => closed++); });
    server.on('stream', (stream, headers) => {
      let body = ''; stream.setEncoding('utf8'); stream.on('data', chunk => body += chunk);
      stream.on('end', () => { records.push({ headers, body, environment: i === 0 ? 'development' : 'production' });
        stream.respond({ ':status': reason ? 400 : 200 }); stream.end(reason ? JSON.stringify({ reason }) : ''); });
    });
    server.listen(0, '127.0.0.1'); await once(server, 'listening');
    endpoints.push('http://127.0.0.1:' + (server.address() as { port: number }).port);
  }
  let time = 100000;
  const apns = new APNs({ key, keyID: 'test-key', teamID: 'test-team', topic: 'sh.dreamcloud.exit',
    refreshSeconds: c.apns_refresh_seconds, timeoutMS: c.worker_timeout_ms, development: endpoints[0], production: endpoints[1] }, () => time);
  try {
    for (const [i, text] of Object.values(texts).entries()) {
      assert(await apns.send({ session_id: 'test', token: 'ab12', environment: i % 2 ? 'production' : 'development' }, text, 3) === 'sent', '送信成功');
      const item = records.at(-1)!;
      assert(item.body === JSON.stringify({ aps: { alert: text, sound: 'default', badge: 3 } }), '本文・名前なし、固定文言と音と一覧の件数だけ');
      assert(item.headers[':path'] === '/3/device/ab12' && item.headers['apns-topic'] === 'sh.dreamcloud.exit' && item.headers['apns-push-type'] === 'alert', 'APNsヘッダー');
      assert(item.environment === (i % 2 ? 'production' : 'development'), '環境の分離');
    }
    const token = (records[0].headers.authorization as string).slice(7);
    const parts = token.split('.'); const decode = (s: string) => Uint8Array.from(atob(s.replaceAll('-', '+').replaceAll('_', '/')), x => x.charCodeAt(0));
    const header = JSON.parse(new TextDecoder().decode(decode(parts[0])));
    const claims = JSON.parse(new TextDecoder().decode(decode(parts[1])));
    assert(header.alg === 'ES256' && header.kid === 'test-key' && claims.iss === 'test-team' && claims.iat === time, 'JWTの形');
    assert(await crypto.subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, keys.publicKey, decode(parts[2]), new TextEncoder().encode(parts.slice(0, 2).join('.'))), 'ES256署名を公開鍵で検証');
    time += c.apns_refresh_seconds - 1;
    assert(await apns.authorization() === token, '更新時刻より前は同じトークン');
    time++;
    assert(await apns.authorization() !== token, '更新時刻で再署名');
    for (const invalid of ['BadDeviceToken', 'DeviceTokenNotForTopic', 'Unregistered']) {
      reason = invalid; assert(await apns.send({ session_id: 'test', token: 'ab12', environment: 'development' }, texts['txt.push.mention'], 1) === 'invalid', '使えないトークン');
    }
    reason = 'InternalServerError';
    assert(await apns.send({ session_id: 'test', token: 'ab12', environment: 'development' }, texts['txt.push.mention'], 1) === 'retry', '通常のエラーは再試行');
    await new Promise(resolve => setTimeout(resolve, 50));
    assert(opened === closed, '全HTTP/2接続が閉じられた');
  } finally { await Promise.all(servers.map(server => new Promise<void>(resolve => server.close(() => resolve())))); }
});
