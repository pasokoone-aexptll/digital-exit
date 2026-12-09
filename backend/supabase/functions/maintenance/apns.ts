import { connect } from 'node:http2';

export type Device = { session_id: string; token: string; environment: 'development' | 'production' };
export type APNsConfig = { key: string; keyID: string; teamID: string; topic: string; refreshSeconds: number; timeoutMS: number; development?: string; production?: string };
const b64 = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
const json64 = (value: unknown) => b64(new TextEncoder().encode(JSON.stringify(value)));

export class APNs {
  private cached?: { token: string; issued: number };
  constructor(private config: APNsConfig, private now = () => Math.floor(Date.now() / 1000)) {}
  async authorization(): Promise<string> {
    const issued = this.now();
    if (this.cached && issued >= this.cached.issued && issued - this.cached.issued < this.config.refreshSeconds) return this.cached.token;
    const der = Uint8Array.from(atob(this.config.key.replace(/-----[^-]+-----|\s/g, '')), c => c.charCodeAt(0));
    const key = await crypto.subtle.importKey('pkcs8', der, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
    const unsigned = json64({ alg: 'ES256', kid: this.config.keyID }) + '.' + json64({ iss: this.config.teamID, iat: issued });
    const signature = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(unsigned));
    const token = unsigned + '.' + b64(new Uint8Array(signature));
    this.cached = { token, issued };
    return token;
  }
  async send(device: Device, text: string, badge: number): Promise<'sent' | 'invalid' | 'retry'> {
    const authorization = await this.authorization();
    const endpoint = device.environment === 'development'
      ? this.config.development ?? 'https://api.sandbox.push.apple.com'
      : this.config.production ?? 'https://api.push.apple.com';
    const client = connect(endpoint);
    try {
      return await new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(new Error('apns_timeout')), this.config.timeoutMS);
        const finish = (value: 'sent' | 'invalid' | 'retry') => { clearTimeout(timer); resolve(value); };
        client.once('error', () => finish('retry'));
        const stream = client.request({ ':method': 'POST', ':path': '/3/device/' + device.token,
          authorization: 'bearer ' + authorization, 'apns-topic': this.config.topic,
          'apns-push-type': 'alert', 'content-type': 'application/json' });
        let status = 0; let body = '';
        stream.on('response', headers => { status = Number(headers[':status']); });
        stream.setEncoding('utf8');
        stream.on('data', chunk => { body += chunk; });
        stream.once('error', () => finish('retry'));
        stream.on('end', () => {
          let reason: string | undefined;
          try { reason = JSON.parse(body).reason; } catch { /* 成功は本文なし。 */ }
          finish(status === 200 ? 'sent' : ['BadDeviceToken', 'DeviceTokenNotForTopic', 'Unregistered'].includes(reason ?? '') ? 'invalid' : 'retry');
        });
        // badge：送る時点の、その人のお知らせの一覧の件数（3 の 2-11）。
        stream.end(JSON.stringify({ aps: { alert: text, sound: 'default', badge } }));
      });
    } finally {
      // 成功・APNs の拒否・通信例外とも HTTP/2 の接続を残さない。
      client.close();
      client.destroy();
    }
  }
}
