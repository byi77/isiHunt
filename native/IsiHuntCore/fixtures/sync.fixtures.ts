/**
 * Referenzdaten fuer den Fortschritts-Upload (Phase 4b).
 *
 * Es laeuft der ECHTE TypeScript-Code: `ProgressSyncSystem` (Outbox,
 * Reihenfolge, Allowlisten, Quarantaene, Tagesbonus, Bot-Siege) ueber das
 * echte `CloudSystem` (Nutzlastbau). Nachgebaut ist nur der Supabase-Client:
 * Er zeichnet jeden RPC mit seinen Parametern auf und antwortet nach einem
 * Drehbuch. Die Swift-Tests spielen dasselbe Drehbuch gegen `ProgressSync`
 * und muessen dieselben Aufrufe in derselben Reihenfolge senden und denselben
 * Endstand hinterlassen.
 *
 * Ein Funkloch wird so nachgebaut, wie das SDK es meldet: als aufgeloeste
 * Antwort mit gesetztem `error` (CLAUDE.md "Wiederkehrende Fallen"). Die
 * App kennt dafuer einen eigenen Fehlerfall ohne Meldung.
 *
 * Geschrieben wird `sync.json`. Kein Aufruf verlaesst den Prozess.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, expect, test, vi } from 'vitest';

import { BOT_VICTORY_MAX_FAILED_ATTEMPTS } from '@/config/backend';
import { createDefaultSave } from '@/systems/SaveSystem';
import type { ProgressionResult, RunStats, SaveData } from '@/types';
import type * as BackendTransportModule from '@/systems/BackendTransport';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');
const ACCOUNT = 'account-1';
const NOW = '2026-08-17T12:00:00.000Z';
const DAILY_KEY = '2026-08-17';

// --- Drehbuch und Client --------------------------------------------------------

/** `ok` mit `data` (Profilstand oder `null`), `reject` mit Servermeldung, `network`. */
type Answer =
  { kind: 'ok'; data: unknown } | { kind: 'reject'; message: string } | { kind: 'network' };

interface RpcCall {
  fn: string;
  params: unknown;
}

function profile(level: number, coins: number): unknown {
  const data: SaveData = { ...createDefaultSave(), level, xp: 5, coins, totalRuns: level };
  return [{ data, total_xp: level * 100, updated_at: NOW }];
}

const OK = (level = 2, coins = 50): Answer => ({ kind: 'ok', data: profile(level, coins) });
const REJECT = (message: string): Answer => ({ kind: 'reject', message });
const NETWORK: Answer = { kind: 'network' };

function fakeClient(calls: RpcCall[], answers: Answer[]) {
  return {
    auth: {
      getUser: () => Promise.resolve({ data: { user: { id: ACCOUNT } }, error: null }),
    },
    rpc: (fn: string, params?: unknown) => {
      calls.push({ fn, params: params ?? {} });
      const answer = answers.shift() ?? NETWORK;
      if (answer.kind === 'ok') return Promise.resolve({ data: answer.data, error: null });
      const message = answer.kind === 'network' ? 'TypeError: Failed to fetch' : answer.message;
      return Promise.resolve({ data: null, error: { message } });
    },
  };
}

let uuidCounter = 0;

/** Laedt die Module frisch, mit nachgebautem Client, Konto und fester Zeit. */
async function load(answers: Answer[]) {
  vi.resetModules();
  window.localStorage.clear();
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date(NOW));
  uuidCounter = 0;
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
  vi.doMock('@/systems/uuid', () => ({
    createUuid: () => {
      uuidCounter += 1;
      return `00000000-0000-4000-8000-${String(uuidCounter).padStart(12, '0')}`;
    },
  }));
  const SaveSystem = await import('@/systems/SaveSystem');
  const CloudSystem = await import('@/systems/CloudSystem');
  const ProgressSyncSystem = await import('@/systems/ProgressSyncSystem');
  return { calls, SaveSystem, CloudSystem, ProgressSyncSystem };
}

afterEach(() => {
  vi.doUnmock('@/systems/BackendTransport');
  vi.doUnmock('@/systems/AuthSystem');
  vi.doUnmock('@/systems/uuid');
  vi.useRealTimers();
});

function readJson(key: string): unknown {
  const raw = window.localStorage.getItem(key);
  return raw ? (JSON.parse(raw) as unknown) : null;
}

// --- Eingaben -------------------------------------------------------------------

function run(overrides: Partial<RunStats> = {}): RunStats {
  return {
    worldId: 'nebelwald',
    score: 1234,
    bestCombo: 7,
    bestMultiplier: 1.5,
    collected: { poor: 3, common: 10, uncommon: 4, rare: 2, epic: 1, legendary: 0 },
    totalCollected: 20,
    missed: 2,
    xpGained: 140,
    durationMs: 90_000,
    ...overrides,
  };
}

function progression(overrides: Partial<ProgressionResult> = {}): ProgressionResult {
  return {
    levelsGained: 0,
    newLevel: 1,
    talentPointsGained: 0,
    coinsGained: 25,
    unlockedWorldIds: [],
    unlockedAchievementIds: ['first-run'],
    isNewBestScore: false,
    ...overrides,
  };
}

interface QueuedRun {
  stats: RunStats;
  progression: ProgressionResult;
  dailyKey: string | null;
}

interface PendingDaily {
  key: string;
  /** Index des eingereihten Laufs, dessen Ereignis-ID der Bonus traegt. */
  eventIndex: number;
  coins: number;
  score: number;
}

interface FlushScenario {
  name: string;
  runs: QueuedRun[];
  botVictories?: string[];
  botVictoryAttempts?: number;
  pendingDaily?: PendingDaily;
  answers: Answer[];
  /** Zwei Durchgaenge gleichzeitig starten (Single-Flight). */
  concurrent?: boolean;
  /** Ein zweiter Durchgang nach dem ersten (Idempotenz der Outbox). */
  flushTwice?: boolean;
}

const MATCH_A = 'aaaaaaaa-0000-4000-8000-000000000001';
const MATCH_B = 'bbbbbbbb-0000-4000-8000-000000000002';

const solo = (overrides: Partial<RunStats> = {}): QueuedRun => ({
  stats: run(overrides),
  progression: progression(),
  dailyKey: null,
});

const FLUSH_SCENARIOS: FlushScenario[] = [
  { name: 'Solo angenommen', runs: [solo()], answers: [OK(2, 75)] },
  {
    name: 'Reihenfolge bleibt erhalten',
    runs: [solo({ score: 1 }), solo({ score: 2 }), solo({ score: 3 })],
    answers: [OK(2), OK(3), OK(4)],
  },
  {
    name: 'Funkloch behaelt alles',
    runs: [solo({ score: 10 }), solo({ score: 20 })],
    answers: [NETWORK],
  },
  {
    name: 'Funkloch nach dem ersten Lauf',
    runs: [solo({ score: 10 }), solo({ score: 20 }), solo({ score: 30 })],
    answers: [OK(2), NETWORK],
  },
  {
    name: 'bekannte Ablehnung wandert in die Quarantaene',
    runs: [solo({ score: 10 }), solo({ score: 20 }), solo({ score: 30 })],
    answers: [OK(2), REJECT('P0001: Ungueltiger Tageslauf'), OK(3)],
  },
  {
    name: 'Lauf-Typ-Konflikt ist dauerhaft',
    runs: [solo()],
    answers: [REJECT('Ereignis-ID bereits mit anderem Lauf-Typ verwendet')],
  },
  {
    name: 'Cooldown wird wiederholt',
    runs: [solo(), solo({ score: 99 })],
    answers: [REJECT('Fortschrittslauf zu schnell eingereicht')],
  },
  {
    name: 'fehlender Profilstand wird wiederholt',
    runs: [solo()],
    answers: [REJECT('Profilstand noch nicht angelegt')],
  },
  {
    name: 'unbekannte Meldung wird wiederholt',
    runs: [solo()],
    answers: [REJECT('Ungueltige Laufdauer')],
  },
  {
    name: 'Antwort ohne Profil gilt trotzdem als gebucht',
    runs: [solo()],
    answers: [{ kind: 'ok', data: null }],
  },
  {
    name: 'Endlos-Runde',
    runs: [
      {
        stats: run({
          endlessRound: 3,
          endlessSessionId: '12345678-90ab-4cde-8f01-234567890abc',
          endlessTalents: { magnetism: 1, focus: 1 },
          durationMs: 30_000,
        }),
        progression: progression({ coinsGained: 5, unlockedAchievementIds: [] }),
        dailyKey: null,
      },
    ],
    answers: [OK(3)],
  },
  {
    name: 'Endlos-Runde ohne Sitzung und Talente',
    runs: [
      {
        stats: run({ endlessRound: 1, durationMs: 30_000 }),
        progression: progression(),
        dailyKey: null,
      },
    ],
    answers: [OK(3)],
  },
  {
    name: 'Tageslauf mit Bonus',
    runs: [{ stats: run(), progression: progression(), dailyKey: DAILY_KEY }],
    pendingDaily: { key: DAILY_KEY, eventIndex: 0, coins: 60, score: 1234 },
    answers: [OK(2, 80), OK(2, 140)],
  },
  {
    name: 'Tagesbonus wartet auf den Lauf',
    runs: [{ stats: run(), progression: progression(), dailyKey: DAILY_KEY }],
    pendingDaily: { key: DAILY_KEY, eventIndex: 0, coins: 60, score: 1234 },
    answers: [NETWORK],
  },
  {
    name: 'Tagesbonus dauerhaft abgelehnt',
    runs: [{ stats: run(), progression: progression(), dailyKey: DAILY_KEY }],
    pendingDaily: { key: DAILY_KEY, eventIndex: 0, coins: 60, score: 1234 },
    answers: [OK(2), REJECT('Ungueltiger Tageslauf')],
  },
  {
    name: 'Tagesbonus noch nicht synchronisiert',
    runs: [{ stats: run(), progression: progression(), dailyKey: DAILY_KEY }],
    pendingDaily: { key: DAILY_KEY, eventIndex: 0, coins: 60, score: 1234 },
    answers: [OK(2), REJECT('Tageslauf noch nicht synchronisiert')],
  },
  {
    name: 'Tagesbonus ohne Profil in der Antwort',
    runs: [{ stats: run(), progression: progression(), dailyKey: DAILY_KEY }],
    pendingDaily: { key: DAILY_KEY, eventIndex: 0, coins: 60, score: 1234 },
    answers: [OK(2), { kind: 'ok', data: null }],
  },
  {
    name: 'Tagesbonus ausserhalb des Fensters verfaellt',
    runs: [],
    pendingDaily: { key: '2026-08-10', eventIndex: -1, coins: 60, score: 1 },
    answers: [],
  },
  {
    name: 'Bot-Siege: einer gebucht, einer dauerhaft abgelehnt',
    runs: [],
    botVictories: [MATCH_A, MATCH_B],
    answers: [OK(2), REJECT('Bot-Duell nicht gestartet')],
  },
  {
    name: 'Bot-Sieg im Cooldown haelt den Tagesbonus zurueck',
    runs: [],
    botVictories: [MATCH_A],
    pendingDaily: { key: DAILY_KEY, eventIndex: -1, coins: 60, score: 1 },
    answers: [REJECT('Bot-Duell zu schnell eingereicht')],
  },
  {
    name: 'Bot-Sieg nach Buchung, zweiter im Funkloch',
    runs: [],
    botVictories: [MATCH_A, MATCH_B],
    botVictoryAttempts: 7,
    answers: [OK(2), NETWORK],
  },
  {
    name: 'Bot-Siege nach zu vielen Anlaeufen aufgegeben',
    runs: [],
    botVictories: [MATCH_A, MATCH_B],
    botVictoryAttempts: BOT_VICTORY_MAX_FAILED_ATTEMPTS,
    pendingDaily: { key: DAILY_KEY, eventIndex: -1, coins: 60, score: 1 },
    answers: [OK(2, 99)],
  },
  {
    name: 'Bot-Sieg ungueltig und Lauf vorher',
    runs: [solo()],
    botVictories: [MATCH_A],
    answers: [OK(2), REJECT('Ungueltiges Bot-Duell')],
  },
  {
    name: 'zwei gleichzeitige Durchgaenge senden jeden Lauf einmal',
    runs: [solo({ score: 1 }), solo({ score: 2 })],
    answers: [OK(2), OK(3)],
    concurrent: true,
  },
  {
    name: 'zweiter Durchgang sendet nichts erneut',
    runs: [solo()],
    answers: [OK(2)],
    flushTwice: true,
  },
];

async function flushScenario(scenario: FlushScenario) {
  const { calls, SaveSystem, ProgressSyncSystem } = await load([...scenario.answers]);
  const eventIds = scenario.runs.map((queued) =>
    ProgressSyncSystem.enqueueRun(queued.stats, queued.progression, queued.dailyKey)!,
  );
  // Direkt in den Speicher: `enqueueBotVictory` startet selbst einen
  // Durchgang, der das Drehbuch vorzeitig verbraucht (CLAUDE.md, Fallen beim
  // Testschreiben).
  if (scenario.botVictories) {
    window.localStorage.setItem(
      `isihunt.bot-victories.v1.${ACCOUNT}`,
      JSON.stringify(scenario.botVictories),
    );
  }
  if (scenario.botVictoryAttempts !== undefined) {
    window.localStorage.setItem(
      `isihunt.bot-victories.attempts.v1.${ACCOUNT}`,
      String(scenario.botVictoryAttempts),
    );
  }
  const daily = scenario.pendingDaily;
  if (daily) {
    SaveSystem.update((data) => {
      data.pendingDailyKey = daily.key;
      data.pendingDailyEventId =
        eventIds[daily.eventIndex] ?? 'ffffffff-0000-4000-8000-000000000000';
      data.pendingDailyCoins = daily.coins;
      data.pendingDailyScore = daily.score;
    });
  }

  if (scenario.concurrent) {
    await Promise.all([ProgressSyncSystem.flush(), ProgressSyncSystem.flush()]);
  } else {
    await ProgressSyncSystem.flush();
    if (scenario.flushTwice) await ProgressSyncSystem.flush();
  }
  ProgressSyncSystem.cancelRetry();

  const save = SaveSystem.load();
  const rejected = (readJson(`isihunt.progress-events.rejected.v1.${ACCOUNT}`) ?? []) as Array<{
    eventId: string;
  }>;
  const remaining: string[] = [];
  for (let index = 0; index < window.localStorage.length; index += 1) {
    const key = window.localStorage.key(index) ?? '';
    const prefix = `isihunt.progress-events.v2.${ACCOUNT}.event.`;
    if (key.startsWith(prefix)) remaining.push(key.slice(prefix.length));
  }
  return {
    name: scenario.name,
    runs: scenario.runs,
    botVictories: scenario.botVictories ?? [],
    botVictoryAttempts: scenario.botVictoryAttempts ?? 0,
    pendingDaily: daily
      ? { ...daily, eventId: eventIds[daily.eventIndex] ?? 'ffffffff-0000-4000-8000-000000000000' }
      : null,
    answers: scenario.answers,
    concurrent: scenario.concurrent ?? false,
    flushTwice: scenario.flushTwice ?? false,
    eventIds,
    calls,
    after: {
      remainingEventIds: eventIds.filter((id) => remaining.includes(id)),
      rejectedEventIds: rejected.map((event) => event.eventId),
      botVictories: readJson(`isihunt.bot-victories.v1.${ACCOUNT}`) ?? [],
      rejectedBotVictories: readJson(`isihunt.bot-victories.rejected.v1.${ACCOUNT}`) ?? [],
      botVictoryAttempts: Number(
        window.localStorage.getItem(`isihunt.bot-victories.attempts.v1.${ACCOUNT}`) ?? 0,
      ),
      pendingDailyKey: save.pendingDailyKey,
      pendingDailyCoins: save.pendingDailyCoins,
      level: save.level,
      coins: save.coins,
      hasPendingData: ProgressSyncSystem.hasPendingData(),
    },
  };
}

// --- Begrenzung der Bot-Siege ---------------------------------------------------

async function botVictoryCap() {
  const { ProgressSyncSystem } = await load([]);
  const results: boolean[] = [];
  for (let index = 0; index < 18; index += 1) {
    const id = `cccccccc-0000-4000-8000-${String(index).padStart(12, '0')}`;
    results.push(ProgressSyncSystem.enqueueBotVictory(id));
  }
  // Ein Duplikat gilt als vorgemerkt, auch bei voller Schlange.
  results.push(ProgressSyncSystem.enqueueBotVictory('cccccccc-0000-4000-8000-000000000000'));
  const stored = readJson(`isihunt.bot-victories.v1.${ACCOUNT}`);
  // Die von `enqueueBotVictory` gestarteten Durchgaenge auslaufen lassen,
  // bevor der naechste Fall den Speicher leert.
  await ProgressSyncSystem.flush();
  ProgressSyncSystem.cancelRetry();
  return { results, stored };
}

// --- Einzelne Nutzlasten --------------------------------------------------------

async function payloads() {
  const out: Record<string, unknown> = {};

  {
    const { calls, CloudSystem } = await load([OK()]);
    await CloudSystem.submitProgressEvent({
      eventId: '00000000-0000-4000-8000-0000000000aa',
      worldId: 'nebelwald',
      score: 99.6,
      bestCombo: 3.4,
      xpGained: 10.5,
      durationMs: 90_016.5,
      coinsGained: 2.5,
      talentPointsGained: 0,
      collected: { poor: 1, common: 0, uncommon: 0, rare: 0, epic: 0, legendary: 0 },
      unlockedAchievementIds: [],
      dailyKey: null,
      createdAt: NOW,
    });
    out.roundedEvent = calls[0];
  }

  {
    const { calls, CloudSystem, SaveSystem } = await load([OK()]);
    SaveSystem.update((data) => {
      data.ownedShipShapes = ['dart', 'orb'];
      data.ownedShipColors = ['white', 'ember'];
      data.ownedShipAuras = ['none'];
      data.shipShape = 'orb';
      data.shipColor = 'ember';
      data.shipAura = 'none';
      data.coinsSpent = 340;
    });
    CloudSystem.queueCosmeticSync();
    const result = await CloudSystem.flushPendingCosmetics();
    out.cosmetics = {
      call: calls[0],
      ok: result.ok,
      clearedAfter: !CloudSystem.hasPendingCosmeticSync(),
    };
  }

  {
    const { calls, CloudSystem } = await load([OK(4, 30)]);
    await CloudSystem.purchaseTalent('magnetism');
    await CloudSystem.resetTalents();
    const loginAnswers: Answer[] = [
      { kind: 'ok', data: { claimed: true, profile: profile(4, 55) } },
    ];
    const login = await load(loginAnswers);
    const claim = await login.CloudSystem.claimDailyLoginBonus();
    out.talents = calls;
    out.loginBonus = {
      call: login.calls[0],
      claimed: claim.ok && claim.value.claimed,
    };
  }

  {
    const { calls, CloudSystem } = await load([
      REJECT('Serverfehler'),
      { kind: 'ok', data: MATCH_A },
    ]);
    // Der erste Fehlversuch wartet `BOT_MATCH_START_RETRY_DELAYS_MS[0]` auf
    // einem echten Timer - hier nur 400 ms.
    const started = await CloudSystem.startBotMatch();
    out.startBotMatch = { calls, value: started.ok ? started.value : null };
  }

  return out;
}

// --- Bestwert -------------------------------------------------------------------

interface BestScoreCase {
  name: string;
  answers: Answer[];
  /** Vorab gespeicherte Versuche ohne Laufbeleg. */
  previousAttempts?: number;
}

const BEST_SCORE_CASES: BestScoreCase[] = [
  { name: 'angenommen', answers: [{ kind: 'ok', data: null }] },
  { name: 'Funkloch', answers: [NETWORK] },
  { name: 'nicht plausibel', answers: [REJECT('Punktestand nicht plausibel')] },
  { name: 'ungueltiges Profil', answers: [REJECT('Ungueltiges Spielerprofil')] },
  { name: 'Name vergeben', answers: [REJECT('Spielername bereits vergeben')] },
  {
    name: 'Beleg fehlt',
    answers: [REJECT('Bestwert braucht ein bestaetigtes Laufereignis')],
  },
  {
    name: 'Beleg fehlt zum fuenften Mal',
    answers: [REJECT('Bestwert braucht ein bestaetigtes Laufereignis')],
    previousAttempts: 4,
  },
];

const BEST_SCORE = {
  playerId: 'player-77',
  playerName: '  Max  ',
  worldId: 'nebelwald',
  level: 3.6,
  score: 4321.4,
  bestCombo: 12,
  durationMs: 90_000.4,
  collected: { poor: 1, common: 2, uncommon: 3, rare: 4, epic: 0, legendary: 1 },
  recordedAt: '2026-08-16T21:15:00+02:00',
};

async function bestScores() {
  const cases = [];
  for (const entry of BEST_SCORE_CASES) {
    const { calls, CloudSystem } = await load([...entry.answers]);
    const key = `isihunt.pending-leaderboard-score.v2.${BEST_SCORE.playerId}`;
    if (entry.previousAttempts !== undefined) {
      window.localStorage.setItem(
        key,
        JSON.stringify({ ...BEST_SCORE, belegVersuche: entry.previousAttempts }),
      );
    }
    const result = await CloudSystem.submitScoreSafely(
      BEST_SCORE.playerId,
      BEST_SCORE.playerName,
      BEST_SCORE.worldId,
      BEST_SCORE.level,
      BEST_SCORE.score,
      BEST_SCORE.bestCombo,
      BEST_SCORE.durationMs,
      BEST_SCORE.collected,
      BEST_SCORE.recordedAt,
    );
    const pending = readJson(key) as { belegVersuche?: number } | null;
    cases.push({
      name: entry.name,
      answers: entry.answers,
      previousAttempts: entry.previousAttempts ?? null,
      calls,
      ok: result.ok,
      pendingAfter: pending !== null,
      belegVersuche: pending?.belegVersuche ?? null,
    });
  }
  return { input: BEST_SCORE, cases };
}

function write(name: string, data: unknown): void {
  mkdirSync(OUT_DIR, { recursive: true });
  writeFileSync(join(OUT_DIR, name), `${JSON.stringify(data, null, 1)}\n`);
}

test('schreibt die Referenzdaten fuer den Fortschritts-Upload', async () => {
  const flush = [];
  for (const scenario of FLUSH_SCENARIOS) flush.push(await flushScenario(scenario));
  const data = {
    account: ACCOUNT,
    now: NOW,
    flush,
    botVictoryCap: await botVictoryCap(),
    payloads: await payloads(),
    bestScore: await bestScores(),
  };
  write('sync.json', data);
  expect(data.flush.length).toBe(FLUSH_SCENARIOS.length);
});
