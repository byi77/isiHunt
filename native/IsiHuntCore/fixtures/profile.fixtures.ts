/**
 * Referenzdaten fuer die Profilseite und die Namensaenderung (Phase 4c).
 *
 * Es laeuft der ECHTE TypeScript-Code:
 *
 * - `CloudSystem.isPlayerNameAvailable` und `updateProfileIdentity` mit einem
 *   nachgebauten Supabase-Client, der jeden RPC samt Parametern aufzeichnet
 *   und nach Drehbuch antwortet - die App muss dieselben Funktionen mit
 *   denselben Parametern rufen und die Antworten gleich lesen.
 * - `SaveSystem.setOfflinePlayerName`/`adoptProfileProgress`/`setPlayerName`:
 *   ein offline gewaehlter Name ueberlebt einen Profilabgleich.
 * - `formatPlayTime` aus `src/ui/format.ts` (Zeile SPIELZEIT).
 *
 * `ProfileScene.ts` selbst laesst sich hier nicht laden (Phaser braucht einen
 * Canvas); die Reihenfolge der Aufrufe aus `saveProfile` pruefen die
 * Swift-Tests gegen den Quelltext, nicht gegen diese Datei.
 *
 * Geschrieben wird `profile.json`. Kein Aufruf verlaesst den Prozess.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, expect, test, vi } from 'vitest';

import { formatPlayTime } from '@/ui/format';
import type * as BackendTransportModule from '@/systems/BackendTransport';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');
const ACCOUNT = 'account-1';

// --- Drehbuch und Client --------------------------------------------------------

type Answer =
  { kind: 'ok'; data: unknown } | { kind: 'reject'; message: string } | { kind: 'network' };

interface RpcCall {
  fn: string;
  params: unknown;
}

function fakeClient(calls: RpcCall[], answers: Answer[]) {
  return {
    auth: {
      getUser: () => Promise.resolve({ data: { user: { id: ACCOUNT } }, error: null }),
    },
    rpc: (fn: string, params?: unknown) => {
      calls.push({ fn, params: params ?? {} });
      const answer = answers.shift() ?? { kind: 'network' };
      if (answer.kind === 'ok') return Promise.resolve({ data: answer.data, error: null });
      // Ein Funkloch kommt wie im SDK als aufgeloeste Antwort mit `error`.
      const message = answer.kind === 'network' ? 'TypeError: Failed to fetch' : answer.message;
      return Promise.resolve({ data: null, error: { message } });
    },
  };
}

async function load(answers: Answer[]) {
  vi.resetModules();
  window.localStorage.clear();
  const calls: RpcCall[] = [];
  const client = fakeClient(calls, answers);
  vi.doMock('@/systems/BackendTransport', async (importOriginal) => ({
    ...(await importOriginal<typeof BackendTransportModule>()),
    getSupabaseClient: () => client,
    isAvailable: () => true,
  }));
  vi.doMock('@/systems/AuthSystem', () => ({
    isSignedIn: () => true,
    currentUserId: () => ACCOUNT,
  }));
  const SaveSystem = await import('@/systems/SaveSystem');
  const CloudSystem = await import('@/systems/CloudSystem');
  return { calls, SaveSystem, CloudSystem };
}

afterEach(() => {
  vi.doUnmock('@/systems/BackendTransport');
  vi.doUnmock('@/systems/AuthSystem');
});

// --- Aufrufe der Namensaenderung ----------------------------------------------------

const RENAME_INPUTS = [
  'Luna',
  ' luna ',
  'luna 12345!',
  'max_2000',
  'Äpfel',
  'x'.repeat(20),
  'Nina2026',
  'ab',
  '!!',
];

async function renameCalls() {
  const cases: unknown[] = [];
  for (const input of RENAME_INPUTS) {
    const { calls, CloudSystem } = await load([
      { kind: 'ok', data: true },
      { kind: 'ok', data: true },
    ]);
    const available = await CloudSystem.isPlayerNameAvailable(
      CloudSystem.sanitizePlayerName(input),
      ACCOUNT,
    );
    const updated = await CloudSystem.updateProfileIdentity(CloudSystem.sanitizePlayerName(input));
    cases.push({
      input,
      sanitized: CloudSystem.sanitizePlayerName(input),
      calls,
      available,
      updated,
    });
  }
  return cases;
}

/** Wie das Web die Antworten der beiden Funktionen liest. */
const ANSWERS: { name: string; answer: Answer }[] = [
  { name: 'true', answer: { kind: 'ok', data: true } },
  { name: 'false', answer: { kind: 'ok', data: false } },
  { name: 'null', answer: { kind: 'ok', data: null } },
  { name: 'text', answer: { kind: 'ok', data: 'true' } },
  { name: 'taken', answer: { kind: 'reject', message: 'Dieser Name ist bereits vergeben' } },
  {
    name: 'format',
    answer: {
      kind: 'reject',
      message: 'Name: 3-16 Zeichen, nur Buchstaben/Zahlen und hoechstens 4 Zahlen',
    },
  },
  { name: 'network', answer: { kind: 'network' } },
];

async function answerReading() {
  const cases: unknown[] = [];
  for (const { name, answer } of ANSWERS) {
    const availability = await load([answer]);
    const available = await availability.CloudSystem.isPlayerNameAvailable('Luna', ACCOUNT);
    const identity = await load([answer]);
    const updated = await identity.CloudSystem.updateProfileIdentity('Luna');
    cases.push({ name, available, updated });
  }
  return cases;
}

// --- Offline gewaehlter Name ------------------------------------------------------

async function offlineName() {
  const { SaveSystem } = await load([]);
  SaveSystem.setPlayerName('Nina');
  SaveSystem.setOfflinePlayerName(' luna 7');
  const afterOffline = SaveSystem.load();
  const remote = { ...SaveSystem.createDefaultSave(), playerName: 'Nina', level: 5, coins: 90 };
  SaveSystem.adoptProfileProgress(remote);
  const afterPull = SaveSystem.load();
  SaveSystem.setPlayerName(afterPull.pendingPlayerName ?? '');
  const afterConfirm = SaveSystem.load();
  return {
    afterOffline: {
      playerName: afterOffline.playerName,
      pendingPlayerName: afterOffline.pendingPlayerName,
    },
    remote: { playerName: remote.playerName, level: remote.level, coins: remote.coins },
    afterPull: {
      playerName: afterPull.playerName,
      pendingPlayerName: afterPull.pendingPlayerName,
      level: afterPull.level,
      coins: afterPull.coins,
    },
    afterConfirm: {
      playerName: afterConfirm.playerName,
      pendingPlayerName: afterConfirm.pendingPlayerName,
    },
  };
}

// --- Spielzeit ------------------------------------------------------------------------

const PLAY_TIMES = [
  0, -5, 999, 1_000, 59_999, 60_000, 61_500, 3_599_999, 3_600_000, 3_661_000, 14_523_456,
  1_500_000_000,
];

function write(name: string, data: unknown): void {
  mkdirSync(OUT_DIR, { recursive: true });
  writeFileSync(join(OUT_DIR, name), `${JSON.stringify(data, null, 1)}\n`);
}

test('schreibt die Referenzdaten fuer Profil und Namensaenderung', async () => {
  const data = {
    account: ACCOUNT,
    rename: await renameCalls(),
    answers: await answerReading(),
    offlineName: await offlineName(),
    playTime: PLAY_TIMES.map((ms) => ({ ms, text: formatPlayTime(ms) })),
  };
  write('profile.json', data);
  expect(data.rename.length).toBe(RENAME_INPUTS.length);
});
