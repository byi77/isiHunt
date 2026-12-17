// Duell-Einladung per Push verschicken (Phase 2.79).
//
// Warum die App des Herausforderers diese Funktion ruft und nicht die
// Datenbank (pg_net aus dem Einladungs-RPC oder ein Cron):
//   * Latenz: Der Eingeladene hat nur 30 s. Ein Minuten-Cron faellt damit
//     aus. pg_net aus dem RPC waere moeglich, braucht aber Projekt-URL und
//     geheimen Schluessel in Vault, und der Schluessel stuende im Klartext in
//     `net.http_request_queue`, bis die Anfrage raus ist; pg_net wiederholt
//     auch nicht. Der Aufruf aus der App kommt direkt nach der Antwort des
//     RPC, ohne Warteschlange.
//   * Sicherheit: Die App kann nichts erzwingen. Ob gepusht werden darf
//     (Duell-Liste, Geraet, Nachtruhe, Tageslimits), hat schon der RPC
//     entschieden - ohne passende Einladung gibt `claim_duel_push_delivery`
//     nichts heraus. Die Funktion prueft die Sitzung, und der Claim prueft,
//     dass die Einladung diesem Herausforderer gehoert, offen ist und noch
//     nicht verschickt wurde. Wiederholungen klingeln deshalb nie doppelt.
//   * Folge: Stirbt die App zwischen Einladung und Aufruf, kommt keine
//     Mitteilung - dann wartet aber auch niemand, und die Einladung verfaellt
//     nach 30 s von selbst.
//
// Secrets (`supabase secrets set ...`): APNS_TEAM_ID, APNS_TOPIC (Bundle-ID),
// APNS_KEY_ID + APNS_PRIVATE_KEY (Inhalt der .p8) - oder getrennt je Umgebung
// APNS_KEY_ID_SANDBOX/APNS_PRIVATE_KEY_SANDBOX und
// APNS_KEY_ID_PRODUCTION/APNS_PRIVATE_KEY_PRODUCTION.
//
// Antworten (Allowlist im Client, `DuelPushRules.deliveryIsRetryable`):
//   200 { ok: true, devices }                  an APNs uebergeben
//   200 { ok: false, reason, retryable: false } nicht verschickt (schon
//        verschickt, nicht mehr offen, nicht eingerichtet)
//   401 { ok: false, code: 'unauthorized' }
//   400 { ok: false, code: 'invalid_request' }
//   503 { ok: false, code: 'unavailable', retryable: true }
import { createClient } from 'npm:@supabase/supabase-js@2';
import { apnsConfig, duelInvitePayload, type PushDevice, sendToDevice } from './apns.ts';

const corsHeaders = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'authorization, x-client-info, apikey, content-type',
};
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'content-type': 'application/json; charset=utf-8' },
  });
}

interface Claim {
  ok: boolean;
  reason?: string;
  inviterName?: string;
  expiresAtMs?: number;
  answerWindowSeconds?: number;
  devices?: PushDevice[];
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (request.method !== 'POST')
    return json({ ok: false, code: 'invalid_request', retryable: false }, 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceRole = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anonKey || !serviceRole)
    return json({ ok: false, code: 'unavailable', retryable: true }, 503);

  const authorization = request.headers.get('authorization');
  if (!authorization) return json({ ok: false, code: 'unauthorized', retryable: false }, 401);
  const userClient = createClient(url, anonKey, {
    global: { headers: { Authorization: authorization } },
  });
  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData.user)
    return json({ ok: false, code: 'unauthorized', retryable: false }, 401);

  let payload: { invitationId?: unknown };
  try {
    payload = await request.json();
  } catch {
    return json({ ok: false, code: 'invalid_request', retryable: false }, 400);
  }
  const invitationId = payload.invitationId;
  if (typeof invitationId !== 'string' || !uuidPattern.test(invitationId))
    return json({ ok: false, code: 'invalid_request', retryable: false }, 400);

  // Ohne Schluessel nicht beanspruchen: Sonst waere die Einladung als
  // "verschickt" verbucht, obwohl nichts rausging.
  const config = apnsConfig((name) => Deno.env.get(name));
  if (!config) return json({ ok: false, reason: 'not_configured', retryable: false });

  const service = createClient(url, serviceRole);
  const { data, error } = await service.rpc('claim_duel_push_delivery', {
    p_invitation_id: invitationId,
    p_inviter_id: userData.user.id,
  });
  if (error || !data || typeof data !== 'object') {
    console.error('duel-push: claim', error?.code ?? 'ohne Code');
    return json({ ok: false, code: 'unavailable', retryable: true }, 503);
  }
  const claim = data as Claim;
  if (!claim.ok) return json({ ok: false, reason: claim.reason ?? 'unknown', retryable: false });

  const nowSeconds = Math.floor(Date.now() / 1000);
  const message = duelInvitePayload(
    claim.inviterName ?? '',
    invitationId,
    claim.answerWindowSeconds ?? 0,
  );
  const results = await Promise.all(
    (claim.devices ?? []).map((device) =>
      sendToDevice(config, device, message, invitationId, claim.expiresAtMs ?? 0, nowSeconds, fetch),
    ),
  );
  const { error: reportError } = await service.rpc('report_duel_push_delivery', {
    p_invitation_id: invitationId,
    p_results: results,
  });
  // Nur Status und Grund ins Protokoll, nie ein Token.
  if (reportError) console.error('duel-push: report', reportError.code ?? 'ohne Code');
  for (const result of results) {
    if (result.status !== 200) console.error('duel-push: APNs', result.status, result.reason);
  }
  return json({ ok: true, devices: results.filter((result) => result.status === 200).length });
});
