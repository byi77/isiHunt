/**
 * Referenzdaten fuer die Bestenlisten (Phase 4c).
 *
 * Es laeuft der ECHTE TypeScript-Code: `fetchLeaderboard`,
 * `fetchEndlessLeaderboard` und `fetchDuelLeaderboard` aus `CloudSystem.ts`.
 * Nachgebaut ist nur der Supabase-Client: Er zeichnet jeden RPC mit seinen
 * Parametern auf und antwortet nach einem Drehbuch. Die Swift-Tests spielen
 * dasselbe Drehbuch gegen `LeaderboardService` und muessen dieselben Aufrufe
 * senden und dieselben Eintraege daraus lesen.
 *
 * Die Zeilen sind absichtlich schief (Text statt Zahl, `null`, fehlende
 * Felder, negative Werte): Genau dort entscheidet `finiteNonNegative`, und
 * genau dort koennte ein Nachbau unbemerkt anders runden oder ausweichen.
 *
 * Geschrieben wird `leaderboard.json`. Kein Aufruf verlaesst den Prozess.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, expect, test, vi } from 'vitest';

import { LEADERBOARD_LIMIT } from '@/config/backend';
import type * as BackendTransportModule from '@/systems/BackendTransport';
import type * as SaveSystemModule from '@/systems/SaveSystem';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');
const TOKEN = 'a'.repeat(64);

type Answer =
  { kind: 'ok'; data: unknown } | { kind: 'reject'; message: string } | { kind: 'network' };

interface RpcCall {
  fn: string;
  params: unknown;
}

type Mode = 'hunt' | 'endless' | 'duel';

interface Scenario {
  name: string;
  mode: Mode;
  worldId: string | null;
  token: string | null;
  answer: Answer;
}

const HUNT_ROWS: unknown[] = [
  {
    player_name: 'Nina',
    player_level: 12,
    score: 18400,
    best_combo: 31,
    created_at: '2026-12-01T10:20:30.123456+00:00',
    world_id: 'silberhain',
    is_own: true,
  },
  {
    player_name: 42,
    player_level: '7',
    score: '1234',
    best_combo: null,
    created_at: null,
    world_id: null,
    is_own: 'true',
  },
  { player_level: -3, score: -50, best_combo: 'abc' },
  {
    player_name: 'Komma',
    player_level: 0,
    score: 12.5,
    best_combo: ' 12 ',
    created_at: 'kein Datum',
    world_id: 'frostzinne',
    is_own: false,
  },
  {
    player_name: 'Exoten',
    player_level: true,
    score: [7],
    best_combo: {},
    created_at: '2026-11-30T23:59:59Z',
    world_id: 'glutmark',
    is_own: 1,
  },
  { player_name: 'Hex', player_level: '0x10', score: '1e3', best_combo: '', world_id: '' },
];

const ENDLESS_ROWS: unknown[] = [
  {
    rank: 1,
    player_name: 'Ole',
    score: 52000,
    rounds: 9,
    total_score: 90000,
    created_at: '2026-12-02T08:00:00+00:00',
    is_own: false,
  },
  { rank: '2', player_name: 'Nina', score: '41000', rounds: 0, created_at: null, is_own: true },
  { rank: null, player_name: null, score: null, total_score: 'x' },
  {
    rank: -4,
    player_name: 'Minus',
    score: -1,
    rounds: '3',
    created_at: '2026-12-03',
    is_own: 'ja',
  },
];

const DUEL_ROWS: unknown[] = [
  {
    rank: 1,
    player_name: 'Ole',
    rating: 1240,
    matches: 18,
    wins: 12,
    losses: 5,
    draws: 1,
    is_own: false,
  },
  {
    rank: '2',
    player_name: 'Nina',
    rating: '1500',
    matches: '4',
    wins: 3,
    losses: 1,
    draws: 0,
    is_own: true,
  },
  { rank: 3, player_name: 'Null', rating: null, matches: null, wins: null },
  { rank: 4, player_name: 'Fehlt' },
  { rank: 5, player_name: 'Niedrig', rating: 50, matches: -2, wins: 'viele', is_own: null },
];

const SCENARIOS: Scenario[] = [
  {
    name: 'Jagd: alle Welten ohne Token',
    mode: 'hunt',
    worldId: null,
    token: null,
    answer: { kind: 'ok', data: HUNT_ROWS },
  },
  {
    name: 'Jagd: eine Welt mit Token',
    mode: 'hunt',
    worldId: 'frostzinne',
    token: TOKEN,
    answer: { kind: 'ok', data: HUNT_ROWS.slice(3) },
  },
  {
    name: 'Jagd: leere Liste',
    mode: 'hunt',
    worldId: 'glutmark',
    token: TOKEN,
    answer: { kind: 'ok', data: [] },
  },
  {
    name: 'Jagd: Antwort ohne Liste',
    mode: 'hunt',
    worldId: null,
    token: null,
    answer: { kind: 'ok', data: { player_name: 'Einzeln' } },
  },
  {
    name: 'Jagd: Antwort null',
    mode: 'hunt',
    worldId: null,
    token: null,
    answer: { kind: 'ok', data: null },
  },
  {
    name: 'Jagd: Server lehnt ab',
    mode: 'hunt',
    worldId: null,
    token: null,
    answer: { kind: 'reject', message: 'permission denied for function get_public_leaderboard' },
  },
  {
    name: 'Jagd: Funkloch',
    mode: 'hunt',
    worldId: null,
    token: null,
    answer: { kind: 'network' },
  },
  {
    name: 'Endlos: Zeilen',
    mode: 'endless',
    worldId: null,
    token: TOKEN,
    answer: { kind: 'ok', data: ENDLESS_ROWS },
  },
  {
    name: 'Endlos: leere Liste',
    mode: 'endless',
    worldId: null,
    token: null,
    answer: { kind: 'ok', data: [] },
  },
  {
    name: 'Endlos: Server lehnt ab',
    mode: 'endless',
    worldId: null,
    token: null,
    answer: { kind: 'reject', message: 'canceling statement due to statement timeout' },
  },
  {
    name: 'Duell: Zeilen',
    mode: 'duel',
    worldId: null,
    token: TOKEN,
    answer: { kind: 'ok', data: DUEL_ROWS },
  },
  {
    name: 'Duell: Antwort ohne Liste',
    mode: 'duel',
    worldId: null,
    token: null,
    answer: { kind: 'ok', data: 'kaputt' },
  },
  {
    name: 'Duell: Funkloch',
    mode: 'duel',
    worldId: null,
    token: null,
    answer: { kind: 'network' },
  },
];

function fakeClient(calls: RpcCall[], answer: Answer) {
  return {
    rpc: (fn: string, params?: unknown) => {
      calls.push({ fn, params: params ?? {} });
      if (answer.kind === 'ok') return Promise.resolve({ data: answer.data, error: null });
      // Ein Funkloch meldet das SDK als aufgeloeste Antwort mit `error`
      // (CLAUDE.md "Wiederkehrende Fallen") - nicht als Ausnahme.
      const message = answer.kind === 'network' ? 'TypeError: Failed to fetch' : answer.message;
      return Promise.resolve({ data: null, error: { message } });
    },
  };
}

async function load(answer: Answer, token: string | null) {
  vi.resetModules();
  window.localStorage.clear();
  const calls: RpcCall[] = [];
  const client = fakeClient(calls, answer);
  vi.doMock('@/systems/BackendTransport', async (importOriginal) => ({
    ...(await importOriginal<typeof BackendTransportModule>()),
    getSupabaseClient: () => client,
    isAvailable: () => true,
  }));
  vi.doMock('@/systems/SaveSystem', async (importOriginal) => ({
    ...(await importOriginal<typeof SaveSystemModule>()),
    getCloudAccessToken: () => token,
  }));
  const CloudSystem = await import('@/systems/CloudSystem');
  return { calls, CloudSystem };
}

afterEach(() => {
  vi.doUnmock('@/systems/BackendTransport');
  vi.doUnmock('@/systems/SaveSystem');
});

async function runScenario(scenario: Scenario) {
  const { calls, CloudSystem } = await load(scenario.answer, scenario.token);
  const result =
    scenario.mode === 'hunt'
      ? await CloudSystem.fetchLeaderboard(scenario.worldId ?? undefined)
      : scenario.mode === 'endless'
        ? await CloudSystem.fetchEndlessLeaderboard()
        : await CloudSystem.fetchDuelLeaderboard();
  return {
    name: scenario.name,
    mode: scenario.mode,
    worldId: scenario.worldId,
    token: scenario.token,
    answer: scenario.answer,
    calls,
    result,
  };
}

function write(name: string, data: unknown): void {
  mkdirSync(OUT_DIR, { recursive: true });
  writeFileSync(join(OUT_DIR, name), `${JSON.stringify(data, null, 1)}\n`);
}

test('schreibt die Referenzdaten fuer die Bestenlisten', async () => {
  const scenarios = [];
  for (const scenario of SCENARIOS) scenarios.push(await runScenario(scenario));
  const data = { limit: LEADERBOARD_LIMIT, scenarios };
  write('leaderboard.json', data);
  expect(scenarios.length).toBe(SCENARIOS.length);
});
