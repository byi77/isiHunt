// Versand an Apple Push Notification service (APNs) mit Token-Auth (.p8).
//
// Ohne Deno- oder Supabase-Abhaengigkeit, damit sich die Teile mit
// nachgebautem Apple-Server pruefen lassen (`fetch` wird hereingereicht) -
// wie `delete-account/apple.ts`. Der Schluessel steht nur als Secret der
// Funktion, nie im Repo und nie in der App.
//
// APNs verlangt HTTP/2. `fetch` in Deno handelt HTTP/2 ueber ALPN aus; ob
// die Supabase-Edge-Laufzeit das zu api.push.apple.com tut, ist ungeprueft
// (DUELL_PUSH_PLAN.md 5.1) - der erste Versand an ein Geraet zeigt es.

export type PushEnvironment = 'sandbox' | 'production';

export interface ApnsKey {
  keyId: string;
  /** Inhalt der .p8-Datei (PKCS#8, PEM). */
  privateKey: string;
}

export interface ApnsConfig {
  teamId: string;
  /** Bundle-ID der App. */
  topic: string;
  /**
   * Schluessel je Umgebung. Apple vergibt Schluessel heute getrennt fuer
   * Sandbox und Produktion; ein aelterer Schluessel fuer beide steht dann in
   * beiden Feldern.
   */
  keys: Partial<Record<PushEnvironment, ApnsKey>>;
}

export interface PushDevice {
  token: string;
  environment: PushEnvironment;
}

export interface PushResult {
  token: string;
  status: number;
  reason: string | null;
}

export type FetchLike = (url: string, init: RequestInit) => Promise<Response>;

export const apnsHosts: Record<PushEnvironment, string> = {
  sandbox: 'https://api.sandbox.push.apple.com',
  production: 'https://api.push.apple.com',
};

// Apple: Provider-Tokens gelten hoechstens 60 Minuten und duerfen nicht
// oefter als alle 20 Minuten erneuert werden (sonst 429
// TooManyProviderTokenUpdates). Deshalb ein fester 30-Minuten-Takt fuer
// `iat` und ein Zwischenspeicher je warmer Instanz.
const tokenBucketSeconds = 30 * 60;
// Kennungen wie in der App (`DuelPushConfig`).
export const categoryIdentifier = 'DUEL_INVITE';
export const payloadKind = 'duel_invite';
const threadIdentifier = 'duel-invite';

export function apnsConfig(env: (name: string) => string | undefined): ApnsConfig | null {
  const teamId = env('APNS_TEAM_ID');
  const topic = env('APNS_TOPIC');
  if (!teamId || !topic) return null;
  const key = (suffix: string): ApnsKey | undefined => {
    const keyId = env(`APNS_KEY_ID${suffix}`);
    const privateKey = env(`APNS_PRIVATE_KEY${suffix}`);
    return keyId && privateKey ? { keyId, privateKey } : undefined;
  };
  const shared = key('');
  const keys: Partial<Record<PushEnvironment, ApnsKey>> = {
    sandbox: key('_SANDBOX') ?? shared,
    production: key('_PRODUCTION') ?? shared,
  };
  if (!keys.sandbox && !keys.production) return null;
  return { teamId, topic, keys };
}

function base64Url(bytes: Uint8Array): string {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function pemBody(pem: string): Uint8Array {
  // Secrets kommen oft mit "\n" als Zeichenfolge statt Zeilenumbruch an.
  const body = pem
    .replace(/\\n/g, '\n')
    .replace(/-----(BEGIN|END) PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  return Uint8Array.from(atob(body), (char) => char.charCodeAt(0));
}

const tokenCache = new Map<string, { issuedAt: number; token: string }>();

/** Provider-Token als ES256-JWT; WebCrypto liefert die Signatur roh (r||s), wie JWS sie verlangt. */
export async function providerToken(key: ApnsKey, teamId: string, nowSeconds: number): Promise<string> {
  const issuedAt = Math.floor(nowSeconds / tokenBucketSeconds) * tokenBucketSeconds;
  const cached = tokenCache.get(key.keyId);
  if (cached && cached.issuedAt === issuedAt) return cached.token;
  const encoder = new TextEncoder();
  const header = base64Url(encoder.encode(JSON.stringify({ alg: 'ES256', kid: key.keyId })));
  const claims = base64Url(encoder.encode(JSON.stringify({ iss: teamId, iat: issuedAt })));
  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    pemBody(key.privateKey),
    { name: 'ECDSA', namedCurve: 'P-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign(
    { name: 'ECDSA', hash: 'SHA-256' },
    cryptoKey,
    encoder.encode(`${header}.${claims}`),
  );
  const token = `${header}.${claims}.${base64Url(new Uint8Array(signature))}`;
  tokenCache.set(key.keyId, { issuedAt, token });
  return token;
}

/** Texte wortgleich mit `DuelPushText` in der App. */
export function duelInvitePayload(inviterName: string, invitationId: string, answerWindowSeconds: number) {
  return {
    aps: {
      alert: {
        title: 'Duell-Einladung',
        subtitle: `Noch ${answerWindowSeconds} Sekunden`,
        body: `${inviterName} lädt dich zum Duell ein – steig jetzt ein!`,
      },
      sound: 'default',
      category: categoryIdentifier,
      'thread-id': threadIdentifier,
      // `time-sensitive` braeuchte eine eigene Berechtigung; `active` ist
      // die normale Zustellung.
      'interruption-level': 'active',
    },
    kind: payloadKind,
    invitationId,
  };
}

/**
 * Eine Mitteilung an ein Geraet. Die Mitteilung lebt genau so lange wie die
 * Einladung (`apns-expiration`): Apple hielte sie sonst bis zu 30 Tage vor,
 * und ein toter Aufruf laege dann auf dem Sperrbildschirm.
 */
export async function sendToDevice(
  config: ApnsConfig,
  device: PushDevice,
  payload: unknown,
  invitationId: string,
  expiresAtMs: number,
  nowSeconds: number,
  fetchImpl: FetchLike,
): Promise<PushResult> {
  const key = config.keys[device.environment];
  if (!key) return { token: device.token, status: 0, reason: 'no_key_for_environment' };
  try {
    const jwt = await providerToken(key, config.teamId, nowSeconds);
    const response = await fetchImpl(`${apnsHosts[device.environment]}/3/device/${device.token}`, {
      method: 'POST',
      headers: {
        authorization: `bearer ${jwt}`,
        'apns-topic': config.topic,
        'apns-push-type': 'alert',
        'apns-priority': '10',
        'apns-expiration': String(Math.floor(expiresAtMs / 1000)),
        'apns-collapse-id': `duel-invite-${invitationId}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify(payload),
    });
    if (response.status === 200) return { token: device.token, status: 200, reason: null };
    let reason: string | null = null;
    try {
      const body = (await response.json()) as { reason?: unknown };
      reason = typeof body.reason === 'string' ? body.reason : null;
    } catch {
      reason = null;
    }
    return { token: device.token, status: response.status, reason };
  } catch {
    return { token: device.token, status: 0, reason: 'network' };
  }
}
