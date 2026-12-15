// テスト中だけ動く HTTP/2 APNs。秘密は親プロセスの pipe にだけ渡す。
import { createServer } from 'node:http2';
import { createServer as createHTTP } from 'node:http';
import { generateKeyPairSync } from 'node:crypto';
import { once } from 'node:events';
const records: unknown[] = [];
let reason = ''; let opened = 0; let closed = 0;
const servers = [createServer(), createServer()];
const ports: number[] = [];
for (const [n, server] of servers.entries()) {
  server.on('session', session => { opened++; session.once('close', () => closed++); });
  server.on('stream', (stream, headers) => {
    let body = ''; stream.setEncoding('utf8'); stream.on('data', chunk => body += chunk);
    stream.on('end', () => { records.push({ environment: n === 0 ? 'development' : 'production', body: JSON.parse(body), headers });
      stream.respond({ ':status': reason ? 400 : 200 }); stream.end(reason ? JSON.stringify({ reason }) : ''); });
  });
  server.listen(0, '0.0.0.0'); await once(server, 'listening'); ports.push((server.address() as { port: number }).port);
}
// Android integration only. Never forward the synthetic assertion or token.
const android: { body: unknown }[] = [];
const fcm = createHTTP((req, res) => {
  res.setHeader('Content-Type','application/json');
  let raw = '';
  req.setEncoding('utf8');
  req.on('data', part => { if (raw.length < 8192) raw += part; });
  req.on('end', () => {
    if (req.url === '/token' && new URLSearchParams(raw).get('assertion')?.split('.').length === 3) {
      res.end(JSON.stringify({ access_token:'synthetic', expires_in:3600 }));
      return;
    }
    if (req.url !== '/send' || req.headers.authorization !== 'Bearer synthetic') {
      res.statusCode=403; res.end('{}'); return;
    }
    try { android.push({ body: JSON.parse(raw) }); } catch { res.statusCode=400; res.end('{}'); return; }
    if (reason === 'UNREGISTERED') {
      res.statusCode=404; res.end(JSON.stringify({ error:{details:[{errorCode:reason}]} }));
    } else res.end(JSON.stringify({name:'synthetic'}));
  });
});
let androidConfig = {};
if (Deno.args.includes('--android')) {
  const pair=generateKeyPairSync('rsa',{modulusLength:2048});
  fcm.listen(0,'0.0.0.0'); await once(fcm,'listening');
  androidConfig={ fcmPort:(fcm.address() as {port:number}).port,
    fcmKey:pair.privateKey.export({format:'pem',type:'pkcs8'}) };
}
const control = createHTTP((req, res) => {
  if (req.url?.startsWith('/mode/')) reason = decodeURIComponent(req.url.slice(6));
  res.setHeader('Content-Type', 'application/json'); res.end(JSON.stringify({ records, opened, closed, android }));
});
control.listen(0, '127.0.0.1'); await once(control, 'listening');
const keys = generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
console.log(JSON.stringify({ ...androidConfig, ports, control: (control.address() as { port: number }).port,
  key: keys.privateKey.export({ format: 'pem', type: 'pkcs8' }) }));
