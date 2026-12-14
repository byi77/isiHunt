/**
 * Referenzdaten fuer das Einloesen von Belohnungscodes (Phase 4c).
 *
 * Es laeuft der ECHTE TypeScript-Code:
 *
 * - `normalizeRewardCode`, `formatRewardCode`, `redactRewardCode`,
 *   `isRewardRequestId` und `normalizeRewardRedemption`.
 * - `prepareRewardRedemption`/`clearPendingRewardRedemption` gegen jsdoms
 *   `localStorage`: Schluessel, Inhalt und wann die Request-ID bleibt.
 * - `CloudSystem.redeemRewardCode` mit einem nachgebauten Supabase-Client,
 *   der jeden `functions.invoke` samt Inhalt aufzeichnet und nach Drehbuch
 *   antwortet - Absagen so, wie supabase-js sie liefert (`data: null`,
 *   `error` mit der Antwort als `context`).
 *
 * Die Eingabeformatierung steht in `RewardCodeScene.ts` als Handler, nicht
 * als Funktion; sie ist hier Zeile fuer Zeile nachgebildet (`sceneDisplay`).
 *
 * Geschrieben wird `reward.json`. Kein Aufruf verlaesst den Prozess.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, expect, test, vi } from 'vitest';

import { isRewardRequestId, redactRewardCode } from '@/config/rewardCodes';
import { formatRewardCode, normalizeRewardCode } from '@/systems/RewardCodeSystem';
import type * as BackendTransportModule from '@/systems/BackendTransport';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');
const ACCOUNT = '00000000-0000-4000-8000-0000000000aa';
const UUIDS = [
  '11111111-1111-4111-8111-111111111111',
  '22222222-2222-4222-9222-222222222222',
  '33333333-3333-4333-a333-333333333333',
];

// --- Eingabe -----------------------------------------------------------------------

const CODE_INPUTS = [
  '123456789012',
  '1234-5678-9012',
  '1234 5678 9012',
  '1234- 5678-9012',
  '0000 0000 0012',
  '12345678901',
  '1234567890123',
  '12345678901A',
  '1234_5678_9012',
  '١٢٣٤٥٦٧٨٩٠١٢',
  '１２３４５６７８９０１２',
  '',
  '12',
  ' 1234567890-12 ',
];

/** `RewardCodeScene.ts`, Handler `input` - ohne Cursor. */
function sceneDisplay(value: string): string {
  const digits = value.replace(/\D/g, '').slice(0, 12);
  return digits.replace(/(\d{4})(?=\d)/g, '$1-');
}

const DISPLAY_INPUTS = [
  '',
  '1',
  '1234',
  '12345',
  '12345678',
  '123456789',
  '123456789012',
  '1234567890123456',
  'ab12-cd34 56',
  '1234-5678-9012',
  '１２３４５',
];

const REQUEST_IDS = [
  UUIDS[0],
  UUIDS[1]!.toUpperCase(),
  '11111111-1111-1111-8111-111111111111',
  '11111111-1111-4111-7111-111111111111',
  '11111111111141118111111111111111',
  '11111111-1111-4111-8111-11111111111',
  'g1111111-1111-4111-8111-111111111111',
  '',
];

// --- Antworten ---------------------------------------------------------------------

const RECEIPT = {
  ok: true,
  redemptionId: 'aaaaaaaa-0000-4000-8000-000000000001',
  requestId: UUIDS[0],
  packageVersion: 1,
  grants: [
    { type: 'coins', amount: 20000 },
    { type: 'minimum_level', level: 50 },
    { type: 'xp_run_boost', factor: 1.5, applications: 3 },
    { type: 'run_effect_boost', effect: 'magnetism', factor: 1.3, applications: 5 },
    { type: 'cosmetic_grant', cosmeticType: 'ship_color', cosmeticId: 'gold' },
    { type: 'shop_god_mode' },
  ],
  profileRevision: '2026-12-14T10:00:00.123456+00:00',
  boosts: [],
};

const RECEIPTS: { name: string; raw: unknown }[] = [
  { name: 'full', raw: RECEIPT },
  { name: 'coinsOnly', raw: { ...RECEIPT, grants: [{ type: 'coins', amount: 1 }] } },
  { name: 'noRevision', raw: { ...RECEIPT, profileRevision: null } },
  { name: 'floatVersion', raw: { ...RECEIPT, packageVersion: 1.5 } },
  { name: 'stringVersion', raw: { ...RECEIPT, packageVersion: '1' } },
  { name: 'emptyGrants', raw: { ...RECEIPT, grants: [] } },
  { name: 'unknownGrant', raw: { ...RECEIPT, grants: [{ type: 'save_patch', level: 99 }] } },
  { name: 'badFactor', raw: { ...RECEIPT, grants: [{ type: 'xp_run_boost', factor: 3, applications: 1 }] } },
  { name: 'tooManyCoins', raw: { ...RECEIPT, grants: [{ type: 'coins', amount: 100001 }] } },
  { name: 'noRedemptionId', raw: { ...RECEIPT, redemptionId: 7 } },
  { name: 'array', raw: [RECEIPT] },
  { name: 'null', raw: null },
];

type Answer =
  | { kind: 'ok'; data: unknown }
  | { kind: 'http'; status: number; body: unknown }
  | { kind: 'network' };

interface InvokeCall {
  name: string;
  body: unknown;
}

function fakeClient(calls: InvokeCall[], answer: Answer) {
  return {
    auth: {
      getUser: () => Promise.resolve({ data: { user: { id: ACCOUNT } }, error: null }),
    },
    functions: {
      invoke: (name: string, options: { body: unknown }) => {
        calls.push({ name, body: options.body });
        if (answer.kind === 'ok') return Promise.resolve({ data: answer.data, error: null });
        if (answer.kind === 'network') {
          // FunctionsFetchError: keine Antwort, `data` leer.
          return Promise.resolve({
            data: null,
            error: { name: 'FunctionsFetchError', message: 'Failed to send a request to the Edge Function' },
          });
        }
        // FunctionsHttpError in supabase-js 2: `data` ist null, die Antwort
        // liegt in `error.context`.
        return Promise.resolve({
          data: null,
          error: {
            name: 'FunctionsHttpError',
            message: 'Edge Function returned a non-2xx status code',
            context: new Response(JSON.stringify(answer.body), { status: answer.status }),
          },
        });
      },
    },
  };
}

async function load(answer: Answer) {
  vi.resetModules();
  window.localStorage.clear();
  const calls: InvokeCall[] = [];
  const client = fakeClient(calls, answer);
  vi.doMock('@/systems/BackendTransport', async (importOriginal) => ({
    ...(await importOriginal<typeof BackendTransportModule>()),
    getSupabaseClient: () => client,
    isAvailable: () => true,
  }));
  vi.doMock('@/systems/AuthSystem', () => ({
    isSignedIn: () => true,
    currentUserId: () => ACCOUNT,
  }));
  let next = 0;
  vi.doMock('@/systems/uuid', () => ({ createUuid: () => UUIDS[next++ % UUIDS.length] }));
  const CloudSystem = await import('@/systems/CloudSystem');
  const RewardCodeSystem = await import('@/systems/RewardCodeSystem');
  return { calls, CloudSystem, RewardCodeSystem };
}

afterEach(() => {
  vi.doUnmock('@/systems/BackendTransport');
  vi.doUnmock('@/systems/AuthSystem');
  vi.doUnmock('@/systems/uuid');
});

/** Antworten, wie `redeem-reward-code` sie gibt (Phase 2.58 + Edge-Funktion). */
const ANSWERS: { name: string; answer: Answer }[] = [
  { name: 'ok', answer: { kind: 'ok', data: RECEIPT } },
  { name: 'okBroken', answer: { kind: 'ok', data: { ok: true } } },
  {
    name: 'rateLimited',
    answer: {
      kind: 'http',
      status: 400,
      body: { ok: false, code: 'rate_limited', retryable: true, retryAfterSeconds: 60 },
    },
  },
  {
    name: 'alreadyRedeemed',
    answer: { kind: 'http', status: 400, body: { ok: false, code: 'already_redeemed', retryable: false } },
  },
  {
    name: 'unavailable',
    answer: { kind: 'http', status: 400, body: { ok: false, code: 'unavailable', retryable: false } },
  },
  {
    name: 'unavailableRetry',
    answer: { kind: 'http', status: 503, body: { ok: false, code: 'unavailable', retryable: true } },
  },
  {
    name: 'invalidRequest',
    answer: { kind: 'http', status: 400, body: { ok: false, code: 'invalid_request', retryable: false } },
  },
  {
    name: 'unauthorized',
    answer: { kind: 'http', status: 401, body: { ok: false, code: 'unauthorized', retryable: false } },
  },
  { name: 'gateway', answer: { kind: 'http', status: 502, body: { message: 'Bad Gateway' } } },
  { name: 'network', answer: { kind: 'network' } },
];

async function redeemCalls() {
  const cases: unknown[] = [];
  for (const { name, answer } of ANSWERS) {
    const { calls, CloudSystem } = await load(answer);
    const result = await CloudSystem.redeemRewardCode({ code: '1234-5678-9012', requestId: UUIDS[0]! });
    cases.push({ name, answer, calls, result });
  }
  // Eine ungueltige Anfrage verlaesst den Client nicht.
  const invalid = await load({ kind: 'ok', data: RECEIPT });
  const rejected = await invalid.CloudSystem.redeemRewardCode({ code: '1234', requestId: UUIDS[0]! });
  return { cases, invalid: { calls: invalid.calls, result: rejected } };
}

async function pendingStore() {
  const { RewardCodeSystem } = await load({ kind: 'network' });
  const key = `isihunt.pending-reward-redemption.v1.${encodeURIComponent(ACCOUNT)}`;
  const first = RewardCodeSystem.prepareRewardRedemption(ACCOUNT, '0000-0000-0012');
  const stored = window.localStorage.getItem(key);
  const retry = RewardCodeSystem.prepareRewardRedemption(ACCOUNT, '000000000012');
  const other = RewardCodeSystem.prepareRewardRedemption(ACCOUNT, '9999-9999-9999');
  RewardCodeSystem.clearPendingRewardRedemption(ACCOUNT, first!.requestId);
  const afterWrongClear = window.localStorage.getItem(key);
  RewardCodeSystem.clearPendingRewardRedemption(ACCOUNT, other!.requestId);
  const afterClear = window.localStorage.getItem(key);
  const invalid = RewardCodeSystem.prepareRewardRedemption(ACCOUNT, '1234');
  const noAccount = RewardCodeSystem.prepareRewardRedemption('', '123456789012');
  return { key, first, stored, retry, other, afterWrongClear, afterClear, invalid, noAccount };
}

function write(name: string, data: unknown): void {
  mkdirSync(OUT_DIR, { recursive: true });
  writeFileSync(join(OUT_DIR, name), `${JSON.stringify(data, null, 1)}\n`);
}

test('schreibt die Referenzdaten fuer Belohnungscodes', async () => {
  const { CloudSystem } = await load({ kind: 'network' });
  const data = {
    account: ACCOUNT,
    codes: CODE_INPUTS.map((input) => ({
      input,
      normalized: normalizeRewardCode(input),
      formatted: formatRewardCode(input),
      redacted: redactRewardCode(input),
    })),
    display: DISPLAY_INPUTS.map((input) => ({ input, display: sceneDisplay(input) })),
    requestIds: REQUEST_IDS.map((value) => ({ value, valid: isRewardRequestId(value!) })),
    receipts: RECEIPTS.map(({ name, raw }) => ({
      name,
      raw,
      receipt: CloudSystem.normalizeRewardRedemption(raw),
    })),
    redeem: await redeemCalls(),
    pending: await pendingStore(),
  };
  write('reward.json', data);
  expect(data.codes.length).toBe(CODE_INPUTS.length);
});
