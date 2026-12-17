// Konto loeschen samt Widerruf bei Sign in with Apple (Phase 2.78,
// SOCIAL_LOGIN_PLAN.md Schritt 6, Apple TN3194).
//
// Warum eine Edge-Funktion statt nur `delete_own_account()`: Der Widerruf
// braucht ein `client_secret`, signiert mit dem Sign-in-with-Apple-Schluessel.
// Der darf nie in die App. Die App holt vor dem Loeschen eine frische
// Apple-Autorisierung und schickt deren einmaligen Code.
//
// Reihenfolge: Code tauschen (gilt nur Minuten), dann loeschen mit der
// Sitzung des Nutzers, dann widerrufen. Scheitert der Widerruf, bleibt die
// Loeschung bestehen (TN3194: die Loeschung muss erfolgen) - die Antwort sagt
// `revoked: false`, und die App bittet um das Entfernen in den Einstellungen.
//
// Secrets (`supabase secrets set ...`): APPLE_TEAM_ID, APPLE_KEY_ID,
// APPLE_PRIVATE_KEY (Inhalt der .p8), APPLE_CLIENT_ID (Bundle-ID). Fehlen sie,
// wird trotzdem geloescht, nur ohne Widerruf.
//
// Antworten (Allowlist im Client, `AccountFlow.deletionAnswer`):
//   200 { ok: true, revoked }          geloescht
//   400 { ok: false, code: 'admin_blocked' }   Admin-Konto, nichts geloescht
//   401 { ok: false, code: 'unauthorized' }    keine gueltige Sitzung
//   400 { ok: false, code: 'invalid_request' }
//   503 { ok: false, code: 'unavailable', retryable: true }
import { createClient } from 'npm:@supabase/supabase-js@2';
import {
  type AppleConfig,
  exchangeAppleCode,
  type RevokeResult,
  revokeAppleToken,
} from './apple.ts';

const corsHeaders = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'authorization, x-client-info, apikey, content-type',
};
// Ein Apple-Code ist kurz; alles deutlich Laengere ist kein Code.
const maxCodeLength = 1024;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'content-type': 'application/json; charset=utf-8' },
  });
}

function appleConfig(): AppleConfig | null {
  const teamId = Deno.env.get('APPLE_TEAM_ID');
  const keyId = Deno.env.get('APPLE_KEY_ID');
  const privateKey = Deno.env.get('APPLE_PRIVATE_KEY');
  const clientId = Deno.env.get('APPLE_CLIENT_ID');
  return teamId && keyId && privateKey && clientId ? { teamId, keyId, privateKey, clientId } : null;
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (request.method !== 'POST')
    return json({ ok: false, code: 'invalid_request', retryable: false }, 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  if (!url || !anonKey) return json({ ok: false, code: 'unavailable', retryable: true }, 503);
  const authorization = request.headers.get('authorization');
  if (!authorization) return json({ ok: false, code: 'unauthorized', retryable: false }, 401);

  // Mit der Sitzung des Nutzers: `delete_own_account` loescht `auth.uid()`
  // und lehnt Admins selbst ab. Kein Service-Schluessel noetig.
  const userClient = createClient(url, anonKey, {
    global: { headers: { Authorization: authorization } },
  });
  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData.user)
    return json({ ok: false, code: 'unauthorized', retryable: false }, 401);

  let payload: { appleAuthorizationCode?: unknown };
  try {
    payload = await request.json();
  } catch {
    return json({ ok: false, code: 'invalid_request', retryable: false }, 400);
  }
  const code = payload.appleAuthorizationCode;
  if (typeof code !== 'string' || code.length === 0 || code.length > maxCodeLength) {
    return json({ ok: false, code: 'invalid_request', retryable: false }, 400);
  }

  const config = appleConfig();
  const nowSeconds = Math.floor(Date.now() / 1000);
  const exchanged = await exchangeAppleCode(config, code, fetch, nowSeconds);

  const { data, error } = await userClient.rpc('delete_own_account');
  if (error) {
    // Wortlaut aus Phase 2.73; alles andere ist kein sicheres "nicht geloescht".
    if (error.message?.includes('Admin-Konten'))
      return json({ ok: false, code: 'admin_blocked', retryable: false }, 400);
    console.error('delete-account: delete_own_account', error.code ?? 'ohne Code');
    return json({ ok: false, code: 'unavailable', retryable: true }, 503);
  }
  if (data !== true) return json({ ok: false, code: 'unavailable', retryable: true }, 503);

  let revoke: RevokeResult;
  if ('token' in exchanged) {
    revoke = config
      ? await revokeAppleToken(config, exchanged, fetch)
      : { revoked: false, reason: 'not_configured' };
  } else {
    revoke = exchanged;
  }
  // Nur der Grund, nie Code, Token oder Geheimnis.
  if (!revoke.revoked) console.error('delete-account: Widerruf', revoke.reason);
  return json({ ok: true, revoked: revoke.revoked });
});
