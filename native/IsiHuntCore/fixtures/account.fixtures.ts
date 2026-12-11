/**
 * Referenzdaten fuer Konto und Profilabgleich (Phase 4a, ADR-0043/0044).
 *
 * Wie die uebrigen Generatoren laeuft hier der ECHTE TypeScript-Code:
 *
 * - `AuthSystem` mit einem nachgebauten Supabase-Client. Der Client zeichnet
 *   auf, welche E-Mail, welches Passwort und welche Metadaten das Web an
 *   Supabase-Auth schickt - genau diese Abbildung muss die App treffen, sonst
 *   kommen bestehende Web-Konten nativ nicht hinein. `aliasToAuthEmail()`,
 *   `readableAuthError()` und die Fehlversuchsbremse sind nicht exportiert
 *   und nur ueber `signIn()`/`signUp()` erreichbar.
 * - `CloudSystem` fuer die Profilantwort und die Vergleiche "ist der Server
 *   weiter / zurueckgesetzt?".
 * - `SyncGateSystem` fuer Drossel und sichtbare Aenderung.
 *
 * Geschrieben wird `account.json`. Kein Aufruf verlaesst den Prozess: der
 * Client ist ein Objekt in diesem Test, kein Netz.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, expect, test, vi } from 'vitest';

import { SYNC_MIN_INTERVAL_MS, SYNC_RETRY_DELAYS_MS, BACKEND_TIMEOUT_MS } from '@/config/backend';
import { createDefaultSave } from '@/systems/SaveSystem';
import type { SaveData } from '@/types';
import type * as BackendConfig from '@/config/backend';
import type * as BackendTransportModule from '@/systems/BackendTransport';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');

// --- Nachgebauter Supabase-Client ---------------------------------------------

interface AuthCall {
  kind: 'signIn' | 'signUp';
  email: string;
  password: string;
  data?: unknown;
}

interface FakeAuthAnswer {
  /** `null` = Erfolg mit Sitzung. */
  errorMessage: string | null;
  /** Nur signUp: Erfolg ohne Sitzung (E-Mail-Bestaetigung an). */
  withoutSession?: boolean;
}

function fakeClient(calls: AuthCall[], answer: () => FakeAuthAnswer) {
  const session = { user: { id: 'u-1', email: 'x@y', user_metadata: {} } };
  const reply = () => {
    const next = answer();
    if (next.errorMessage !== null) {
      return { data: { session: null, user: null }, error: { message: next.errorMessage } };
    }
    return { data: { session: next.withoutSession ? null : session, user: null }, error: null };
  };
  return {
    auth: {
      getSession: () => Promise.resolve({ data: { session: null }, error: null }),
      onAuthStateChange: () => ({ data: { subscription: { unsubscribe: () => undefined } } }),
      signInWithPassword: (input: { email: string; password: string }) => {
        calls.push({ kind: 'signIn', email: input.email, password: input.password });
        return Promise.resolve(reply());
      },
      signUp: (input: { email: string; password: string; options?: { data?: unknown } }) => {
        calls.push({
          kind: 'signUp',
          email: input.email,
          password: input.password,
          data: input.options?.data,
        });
        return Promise.resolve(reply());
      },
      signOut: () => Promise.resolve({ error: null }),
    },
  };
}

/**
 * Laedt `AuthSystem` frisch mit einer bestimmten Backend-URL. Die URL ist im
 * Web eine Modulkonstante; jeder Fall braucht deshalb ein neues Modul.
 */
async function loadAuth(backendUrl: string, calls: AuthCall[], answer: () => FakeAuthAnswer) {
  vi.resetModules();
  vi.doMock('@/config/backend', async (importOriginal) => ({
    ...(await importOriginal<typeof BackendConfig>()),
    BACKEND_URL: backendUrl,
    isBackendConfigured: true,
  }));
  const client = fakeClient(calls, answer);
  vi.doMock('@/systems/BackendTransport', async (importOriginal) => ({
    ...(await importOriginal<typeof BackendTransportModule>()),
    getSupabaseClient: () => client,
    isAvailable: () => true,
  }));
  return import('@/systems/AuthSystem');
}

afterEach(() => {
  vi.doUnmock('@/config/backend');
  vi.doUnmock('@/systems/BackendTransport');
  vi.useRealTimers();
});

// --- Namen und PIN ------------------------------------------------------------

const NAME_INPUTS = [
  '',
  'ab',
  'abc',
  'Abc',
  '  Max  ',
  'max_2000',
  'max-2000',
  'max 2000',
  'Max2000',
  'max12345',
  'max1234',
  '1234',
  '12345',
  'a'.repeat(16),
  'a'.repeat(17),
  ' zoe　',
  '﻿bob ',
  '\u0085neo',
  '\tlia\n',
  'ÄRGER',
  'İsa',
  'straße',
  'ＡＢＣ',
  '\u{1F3AF}abc',
  'Nina_',
  '--x',
];

const PIN_INPUTS = [
  '',
  '12345',
  '123456',
  '1234567',
  '12345a',
  '１２３４５６',
  ' 123456',
  '000000',
];

async function nameRules() {
  const Auth = await loadAuth('https://abcdefghijklmnop.supabase.co', [], () => ({
    errorMessage: null,
  }));
  return {
    constants: {
      aliasMinLength: Auth.ALIAS_MIN_LENGTH,
      aliasMaxLength: Auth.ALIAS_MAX_LENGTH,
      pinLength: Auth.PIN_LENGTH,
      maxAttempts: Auth.AUTH_MAX_ATTEMPTS,
      failureWindowMs: Auth.AUTH_FAILURE_WINDOW_MS,
      lockoutMs: Auth.AUTH_LOCKOUT_MS,
      backendTimeoutMs: BACKEND_TIMEOUT_MS,
      syncMinIntervalMs: SYNC_MIN_INTERVAL_MS,
      syncRetryDelaysMs: SYNC_RETRY_DELAYS_MS,
    },
    names: NAME_INPUTS.map((input) => {
      const normalized = Auth.normalizeAlias(input);
      return {
        input,
        normalized,
        validAlias: Auth.isValidAlias(normalized),
        validNewAlias: Auth.isValidNewAlias(normalized),
      };
    }),
    pins: PIN_INPUTS.map((input) => ({ input, valid: Auth.isValidPin(input) })),
  };
}

// --- Abbildung Name+PIN -> Supabase-Auth --------------------------------------

const BACKEND_URLS = [
  'https://abcdefghijklmnop.supabase.co',
  'https://Abcdefghijklmnop.Supabase.CO/',
  'https://abcdefghijklmnop.supabase.co:443/pfad?x=1',
  'http://127.0.0.1:54321',
  'kein url',
  '',
];

const MAPPING_ALIASES = ['  Max2000 ', 'nina', 'max_2000', 'Zoe-1'];

async function authMapping() {
  const cases: unknown[] = [];
  for (const backendUrl of BACKEND_URLS) {
    for (const alias of MAPPING_ALIASES) {
      const calls: AuthCall[] = [];
      const Auth = await loadAuth(backendUrl, calls, () => ({ errorMessage: null }));
      const signIn = await Auth.signIn(alias, '123456');
      const signUp = await Auth.signUp(alias, '654321');
      cases.push({
        backendUrl,
        alias,
        signIn: { ok: signIn.ok, error: signIn.ok ? null : signIn.error },
        signUp: { ok: signUp.ok, error: signUp.ok ? null : signUp.error },
        calls,
      });
    }
  }
  return cases;
}

// --- Fehlermeldungen ---------------------------------------------------------

const AUTH_ERROR_MESSAGES = [
  'Invalid login credentials',
  'invalid LOGIN credentials (code 400)',
  'Email not confirmed',
  'Unable to validate email address: invalid format',
  'Email address "x@y" is invalid',
  'User already registered',
  'Password should be at least 6 characters.',
  'For security purposes, you can only request this after 12 seconds.',
  '',
];

async function authErrors() {
  const cases: unknown[] = [];
  for (const message of AUTH_ERROR_MESSAGES) {
    const Auth = await loadAuth('https://abcdefghijklmnop.supabase.co', [], () => ({
      errorMessage: message,
    }));
    const signIn = await Auth.signIn('nina', '123456');
    const signUp = await Auth.signUp('nina', '123456');
    cases.push({
      message,
      signIn: signIn.ok ? null : signIn.error,
      signUp: signUp.ok ? null : signUp.error,
    });
  }

  // Registrierung ohne Sitzung (E-Mail-Bestaetigung serverseitig an).
  const Auth = await loadAuth('https://abcdefghijklmnop.supabase.co', [], () => ({
    errorMessage: null,
    withoutSession: true,
  }));
  const withoutSession = await Auth.signUp('nina', '123456');
  return {
    cases,
    signUpWithoutSession: {
      ok: withoutSession.ok,
      hasSession: withoutSession.ok && !!withoutSession.value,
    },
    invalidSignIn: await Auth.signIn('a b', '123456'),
    invalidSignUp: await Auth.signUp('max_1', '123456'),
    invalidSignUpPin: await Auth.signUp('nina', '12345'),
  };
}

// --- Fehlversuchsbremse --------------------------------------------------------

interface ThrottleStep {
  atMs: number;
  alias: string;
  succeeds: boolean;
  op: 'signIn' | 'signUp';
}

const START_MS = Date.UTC(2026, 11, 11, 12, 0, 0);

const THROTTLE_STEPS: readonly ThrottleStep[] = [
  // Fuenf Fehlversuche sperren; der sechste wird gar nicht erst gesendet.
  ...[0, 1_000, 2_000, 3_000, 4_000].map((offset) => ({
    atMs: START_MS + offset,
    alias: 'Nina',
    succeeds: false,
    op: 'signIn' as const,
  })),
  { atMs: START_MS + 4_500, alias: 'nina', succeeds: true, op: 'signIn' },
  { atMs: START_MS + 4_000 + 299_001, alias: 'nina', succeeds: true, op: 'signIn' },
  // Ablauf der Sperre: naechster Versuch geht durch, Erfolg loescht den Zaehler.
  { atMs: START_MS + 4_000 + 300_000, alias: 'nina', succeeds: true, op: 'signIn' },
  { atMs: START_MS + 310_000, alias: 'nina', succeeds: false, op: 'signIn' },
  // Ein anderer Name ist unabhaengig.
  { atMs: START_MS + 310_500, alias: 'max', succeeds: false, op: 'signUp' },
  // Fenster laeuft ab: vier Fehler, dann 15 Minuten Pause, dann neu zaehlen.
  ...[0, 1, 2, 3].map((n) => ({
    atMs: START_MS + 400_000 + n * 1_000,
    alias: 'zoe',
    succeeds: false,
    op: 'signIn' as const,
  })),
  { atMs: START_MS + 400_000 + 900_000, alias: 'zoe', succeeds: false, op: 'signIn' },
  { atMs: START_MS + 400_000 + 900_001, alias: 'zoe', succeeds: false, op: 'signIn' },
  ...[0, 1, 2, 3].map((n) => ({
    atMs: START_MS + 1_400_000 + n * 1_000,
    alias: 'zoe',
    succeeds: false,
    op: 'signIn' as const,
  })),
  { atMs: START_MS + 1_405_000, alias: 'zoe', succeeds: true, op: 'signIn' },
];

async function throttle() {
  let nextSucceeds = false;
  const calls: AuthCall[] = [];
  const Auth = await loadAuth('https://abcdefghijklmnop.supabase.co', calls, () => ({
    errorMessage: nextSucceeds ? null : 'Invalid login credentials',
  }));
  vi.useFakeTimers({ toFake: ['Date'] });
  const results: unknown[] = [];
  for (const step of THROTTLE_STEPS) {
    vi.setSystemTime(step.atMs);
    nextSucceeds = step.succeeds;
    const before = calls.length;
    const result =
      step.op === 'signIn'
        ? await Auth.signIn(step.alias, '123456')
        : await Auth.signUp(step.alias, '123456');
    results.push({
      ...step,
      sent: calls.length > before,
      ok: result.ok,
      error: result.ok ? null : result.error,
    });
  }
  vi.useRealTimers();
  return results;
}

// --- Profilantwort und Vergleich -----------------------------------------------

function saveCase(mutate: (save: SaveData) => void): SaveData {
  const save = createDefaultSave();
  mutate(save);
  return save;
}

const PROFILE_RAWS: readonly unknown[] = [
  null,
  [],
  {},
  { data: null },
  { data: [] },
  { data: { level: 3 }, total_xp: 120, updated_at: '2026-12-01T10:00:00.000Z' },
  [{ data: { level: 4 }, total_xp: '77', updated_at: '2026-12-02T10:00:00+00:00' }],
  [{ data: { level: 5 }, total_xp: -5, updated_at: 42 }],
  { data: { level: 6 }, total_xp: null },
  { data: { level: 7 }, total_xp: 'abc' },
  { data: { level: 8 }, total_xp: true },
  { data: { level: 9 }, total_xp: [12] },
  { data: { level: 9 }, total_xp: ' 13 ' },
  'text',
  12,
];

const COMPARISON_PAIRS: readonly { label: string; local: SaveData; remote: unknown }[] = [
  { label: 'beide neu', local: createDefaultSave(), remote: createDefaultSave() },
  {
    label: 'Server hoeheres Level',
    local: createDefaultSave(),
    remote: saveCase((s) => {
      s.level = 5;
    }),
  },
  {
    label: 'lokal weiter',
    local: saveCase((s) => {
      s.level = 9;
      s.totalRuns = 40;
      s.bestScore = 9_000;
    }),
    remote: saveCase((s) => {
      s.level = 4;
      s.totalRuns = 12;
    }),
  },
  {
    label: 'Kauf lokal - Muenzen ausgegeben',
    local: saveCase((s) => {
      s.coins = 100;
      s.coinsSpent = 400;
      s.ownedShipShapes = ['arrow', 'dart'];
    }),
    remote: saveCase((s) => {
      s.coins = 500;
    }),
  },
  {
    label: 'Server mehr Talente',
    local: saveCase((s) => {
      s.level = 10;
      s.talents = { reach: 1 };
    }),
    remote: saveCase((s) => {
      s.level = 10;
      s.talents = { reach: 2, luck: 1 };
    }),
  },
  {
    label: 'Server mehr Erfolge',
    local: createDefaultSave(),
    remote: saveCase((s) => {
      s.unlockedAchievements = ['first_run'];
    }),
  },
  {
    label: 'Reset: Server leer, lokal gespielt',
    local: saveCase((s) => {
      s.level = 12;
      s.totalRuns = 30;
      s.bestScore = 5_000;
    }),
    remote: saveCase((s) => {
      s.coins = 25;
      s.totalCoinsEarned = 25;
    }),
  },
  {
    label: 'Reset: nur Aura gekauft',
    local: saveCase((s) => {
      s.ownedShipAuras = ['none', 'comet'];
    }),
    remote: createDefaultSave(),
  },
  {
    label: 'Phase-3-Testkauf lokal, Server frisch',
    local: saveCase((s) => {
      s.coins = 0;
      s.coinsSpent = 300;
      s.ownedShipColors = ['world', 'ember'];
    }),
    remote: createDefaultSave(),
  },
  {
    label: 'alter Cloud-Stand v7',
    local: saveCase((s) => {
      s.level = 14;
    }),
    remote: { version: 7, level: 20, xp: 0, coins: 0, talentPoints: 0 },
  },
  {
    label: 'kaputter Cloud-Stand',
    local: createDefaultSave(),
    remote: { level: 'x', xp: null, totalRuns: -3, unlockedAchievements: 'nein' },
  },
  {
    label: 'gleich, Server mehr XP',
    local: saveCase((s) => {
      s.level = 3;
      s.xp = 10;
    }),
    remote: saveCase((s) => {
      s.level = 3;
      s.xp = 11;
    }),
  },
];

async function profileComparison() {
  vi.resetModules();
  const CloudSystem = await import('@/systems/CloudSystem');
  return {
    normalize: PROFILE_RAWS.map((raw) => ({
      raw,
      result: CloudSystem.normalizeProfileProgress(raw),
    })),
    pairs: COMPARISON_PAIRS.map(({ label, local, remote }) => {
      const remoteSave = {
        data: remote as SaveData,
        level: 0,
        bestScore: 0,
        totalRuns: 0,
        updatedAt: '',
      };
      return {
        label,
        local,
        remote,
        remoteAhead: CloudSystem.isRemoteAhead(local, remoteSave),
        remoteReset: CloudSystem.isRemoteReset(local, remoteSave),
        localAhead: CloudSystem.isLocalAhead(local, remoteSave),
      };
    }),
  };
}

// --- Drossel und sichtbare Aenderung --------------------------------------------

async function syncGate() {
  vi.resetModules();
  const { decideSyncGate, hasVisibleChange } = await import('@/systems/SyncGateSystem');
  const base = {
    busy: false,
    cloudAvailable: true,
    testProfile: false,
    online: true,
    force: false,
    lastStartedAt: 0,
    now: 1_000_000,
  };
  const inputs = [
    base,
    { ...base, busy: true },
    { ...base, busy: true, online: false },
    { ...base, cloudAvailable: false },
    { ...base, testProfile: true, online: false },
    { ...base, online: false },
    { ...base, lastStartedAt: 1_000_000 - 29_999 },
    { ...base, lastStartedAt: 1_000_000 - 30_000 },
    { ...base, lastStartedAt: 1_000_000 - 1, force: true },
    { ...base, lastStartedAt: 1_000_000 + 5 },
    { ...base, online: false, lastStartedAt: 1_000_000 - 1 },
  ];
  const visible = { level: 3, coins: 40, bestScore: 900, totalRuns: 7 };
  return {
    gate: inputs.map((input) => ({ input, decision: decideSyncGate(input) })),
    visibleChange: [
      { before: visible, after: visible, reset: false },
      { before: visible, after: visible, reset: true },
      { before: visible, after: { ...visible, level: 4 }, reset: false },
      { before: visible, after: { ...visible, coins: 39 }, reset: false },
      { before: visible, after: { ...visible, bestScore: 901 }, reset: false },
      { before: visible, after: { ...visible, totalRuns: 8 }, reset: false },
    ].map((entry) => ({
      ...entry,
      changed: hasVisibleChange(entry.before, entry.after, entry.reset),
    })),
  };
}

function write(name: string, data: unknown): void {
  mkdirSync(OUT_DIR, { recursive: true });
  writeFileSync(join(OUT_DIR, name), `${JSON.stringify(data, null, 1)}\n`);
}

test('schreibt die Referenzdaten fuer Konto und Profilabgleich', async () => {
  const data = {
    rules: await nameRules(),
    mapping: await authMapping(),
    errors: await authErrors(),
    throttle: await throttle(),
    profile: await profileComparison(),
    syncGate: await syncGate(),
  };
  write('account.json', data);
  expect(data.mapping.length).toBe(BACKEND_URLS.length * MAPPING_ALIASES.length);
});
