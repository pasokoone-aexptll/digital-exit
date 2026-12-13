import { FCM } from './fcm.ts';

Deno.test('FCM sends a body-free notification through HTTP v1 and caches OAuth', async () => {
  const pair = await crypto.subtle.generateKey({ name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048,
    publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' }, true, ['sign', 'verify']);
  const der = new Uint8Array(await crypto.subtle.exportKey('pkcs8', pair.privateKey));
  const pem = '-----BEGIN PRIVATE KEY-----\n' + btoa(String.fromCharCode(...der)) + '\n-----END PRIVATE KEY-----';
  let auth = 0, sends = 0;
  const request: typeof fetch = async (input, init) => {
    if (String(input).endsWith('/token')) { auth++; return Response.json({ access_token: 'test-access', expires_in: 3600 }); }
    sends++;
    const body = JSON.parse(String(init?.body));
    if (body.message.token !== 'device' || body.message.notification.body !== 'generic' ||
      body.message.data.destination !== 'inbox' || JSON.stringify(body).includes('person_name')) throw new Error('unexpected_payload');
    if (new Headers(init?.headers).get('authorization') !== 'Bearer test-access') throw new Error('missing_auth');
    if (sends === 3) return new Response(null, { status: 404 });
    if (sends === 4) return Response.json({ error: { details: [{ errorCode: 'UNREGISTERED' }] } }, { status: 404 });
    return Response.json({ name: 'sent' });
  };
  const fcm = new FCM({ projectID: 'test', clientEmail: 'test@example.invalid', privateKey: pem,
    endpoint: 'https://fake/send', oauthEndpoint: 'https://fake/token' }, () => 1000, request);
  for (let i = 0; i < 2; i++) if (await fcm.send({ token: 'device' }, 'generic', 1) !== 'sent') throw new Error('not_sent');
  for (const expected of ['retry', 'invalid']) {
    if (await fcm.send({ token: 'device' }, 'generic', 1) !== expected) throw new Error('wrong_token_disposition');
  }
  if (auth !== 1 || sends !== 4) throw new Error('wrong_request_count');
});
