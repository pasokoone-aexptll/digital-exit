export type FCMDevice = { token: string };
export type FCMConfig = { projectID: string; clientEmail: string; privateKey: string; endpoint?: string; oauthEndpoint?: string };
const b64 = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
const json64 = (value: unknown) => b64(new TextEncoder().encode(JSON.stringify(value)));

export class FCM {
  private cached?: { token: string; expires: number };
  constructor(private config: FCMConfig, private now = () => Math.floor(Date.now() / 1000), private request = fetch) {}
  async authorization(): Promise<string> {
    const now = this.now();
    if (this.cached && now < this.cached.expires - 60) return this.cached.token;
    const der = Uint8Array.from(atob(this.config.privateKey.replace(/-----[^-]+-----|\s/g, '')), c => c.charCodeAt(0));
    const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
    const endpoint = this.config.oauthEndpoint ?? 'https://oauth2.googleapis.com/token';
    const unsigned = json64({ alg: 'RS256', typ: 'JWT' }) + '.' + json64({ iss: this.config.clientEmail,
      scope: 'https://www.googleapis.com/auth/firebase.messaging', aud: endpoint, iat: now, exp: now + 3600 });
    const signature = b64(new Uint8Array(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(unsigned))));
    const response = await this.request(endpoint, { method: 'POST', signal: AbortSignal.timeout(10000), headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: unsigned + '.' + signature }) });
    if (!response.ok) throw new Error('fcm_auth_failed');
    const result = await response.json();
    if (typeof result.access_token !== 'string' || !Number.isFinite(result.expires_in)) throw new Error('fcm_auth_failed');
    this.cached = { token: result.access_token, expires: now + result.expires_in };
    return result.access_token;
  }
  async send(device: FCMDevice, text: string, badge: number, kind?: string): Promise<'sent' | 'invalid' | 'retry'> {
    const token = await this.authorization();
    const endpoint = this.config.endpoint ?? `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(this.config.projectID)}/messages:send`;
    const response = await this.request(endpoint, { method: 'POST', signal: AbortSignal.timeout(10000), headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
      body: JSON.stringify({ message: { token: device.token, notification: { body: text }, android: { notification: { notification_count: badge } }, data: { destination: 'inbox', ...(kind === 'pin_changed' ? { kind: 'pin_changed' } : {}) } } }) });
    if (response.ok) return 'sent';
    if (response.status === 404 || response.status === 400) {
      const result = await response.json().catch(() => ({}));
      if (Array.isArray(result?.error?.details) && result.error.details.some((v: { errorCode?: string }) => v?.errorCode === 'UNREGISTERED')) return 'invalid';
    }
    return 'retry';
  }
}
