// Widerruf bei Sign in with Apple (TN3194, "Revoke tokens").
//
// Ohne Deno- oder Supabase-Abhaengigkeit, damit sich die Teile mit
// nachgebautem Apple-Server pruefen lassen (`fetch` wird hereingereicht).
// Der Schluessel (.p8) steht nur als Secret der Funktion, nie im Repo und nie
// in der App.

export const appleTokenUrl = 'https://appleid.apple.com/auth/token';
export const appleRevokeUrl = 'https://appleid.apple.com/auth/revoke';
const appleAudience = 'https://appleid.apple.com';
// Apple erlaubt bis zu sechs Monate; das Geheimnis lebt hier nur fuer zwei
// Aufrufe derselben Anfrage, also genuegen fuenf Minuten.
const clientSecretLifetimeSeconds = 300;

export interface AppleConfig {
  teamId: string;
  keyId: string;
  /** Inhalt der .p8-Datei (PKCS#8, PEM). */
  privateKey: string;
  /** Bundle-ID der App - bei nativer Anmeldung die `client_id`. */
  clientId: string;
}

export type FetchLike = (url: string, init: RequestInit) => Promise<Response>;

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

/** `client_secret` als ES256-JWT. WebCrypto liefert die Signatur roh (r||s), wie JWS sie verlangt. */
export async function appleClientSecret(config: AppleConfig, nowSeconds: number): Promise<string> {
  const encoder = new TextEncoder();
  const header = base64Url(encoder.encode(JSON.stringify({ alg: 'ES256', kid: config.keyId })));
  const payload = base64Url(
    encoder.encode(
      JSON.stringify({
        iss: config.teamId,
        iat: nowSeconds,
        exp: nowSeconds + clientSecretLifetimeSeconds,
        aud: appleAudience,
        sub: config.clientId,
      }),
    ),
  );
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemBody(config.privateKey),
    { name: 'ECDSA', namedCurve: 'P-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign(
    { name: 'ECDSA', hash: 'SHA-256' },
    key,
    encoder.encode(`${header}.${payload}`),
  );
  return `${header}.${payload}.${base64Url(new Uint8Array(signature))}`;
}

export type RevokeResult =
  | { revoked: true }
  | { revoked: false; reason: 'not_configured' | 'exchange_failed' | 'revoke_failed' | 'network' };

function form(values: Record<string, string>): RequestInit {
  return {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(values).toString(),
  };
}

/**
 * Schritt 1: den einmaligen Code aus der App gegen ein Token tauschen.
 * Laeuft VOR dem Loeschen - der Code gilt nur Minuten -, widerrufen wird
 * erst danach (`revokeAppleToken`): Lehnt die Datenbank ab (Admin), bleibt
 * die Verbindung zu Apple unangetastet.
 */
export async function exchangeAppleCode(
  config: AppleConfig | null,
  code: string,
  fetchImpl: FetchLike,
  nowSeconds: number,
): Promise<{ token: string; hint: 'refresh_token' | 'access_token'; secret: string } | RevokeResult> {
  if (!config) return { revoked: false, reason: 'not_configured' };
  try {
    const secret = await appleClientSecret(config, nowSeconds);
    const response = await fetchImpl(
      appleTokenUrl,
      form({
        client_id: config.clientId,
        client_secret: secret,
        code,
        grant_type: 'authorization_code',
      }),
    );
    if (!response.ok) return { revoked: false, reason: 'exchange_failed' };
    const body = (await response.json()) as { refresh_token?: unknown; access_token?: unknown };
    if (typeof body.refresh_token === 'string' && body.refresh_token) {
      return { token: body.refresh_token, hint: 'refresh_token', secret };
    }
    if (typeof body.access_token === 'string' && body.access_token) {
      return { token: body.access_token, hint: 'access_token', secret };
    }
    return { revoked: false, reason: 'exchange_failed' };
  } catch {
    return { revoked: false, reason: 'network' };
  }
}

export async function revokeAppleToken(
  config: AppleConfig,
  exchanged: { token: string; hint: 'refresh_token' | 'access_token'; secret: string },
  fetchImpl: FetchLike,
): Promise<RevokeResult> {
  try {
    const response = await fetchImpl(
      appleRevokeUrl,
      form({
        client_id: config.clientId,
        client_secret: exchanged.secret,
        token: exchanged.token,
        token_type_hint: exchanged.hint,
      }),
    );
    return response.ok ? { revoked: true } : { revoked: false, reason: 'revoke_failed' };
  } catch {
    return { revoked: false, reason: 'network' };
  }
}
