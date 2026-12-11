/**
 * Referenzdaten fuer die drei Spielmodi neben der Jagd: Endlos, Tageslauf,
 * Bot-Duell (Phase 3, ADR-0043/0044).
 *
 * Laeuft die ECHTEN TypeScript-Module - ChallengeSystem, ProgressionSystem,
 * SaveSystem, `config/endless.ts`, `resolveStats` - und schreibt Eingabe und
 * Ergebnis nach `Tests/IsiHuntCoreTests/Fixtures/modes.json`.
 *
 * Eine Ausnahme ist benannt: Der Ablauf am Ende einer Endlos-Runde steht in
 * TS inline in `GameScene.ts` (`endEndlessRound`, `showEndlessCheckpoint`) und
 * ist nicht exportiert. `endlessRound()` unten bildet genau diese Zeilen nach
 * und ruft fuer alles Rechnende die echten Funktionen auf. Wer dort etwas
 * aendert, muss es hier nachziehen.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts modes
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, expect, test, vi } from 'vitest';

import {
  ENDLESS_DOUBLE_TALENT_EVERY,
  ENDLESS_ROUND_MS,
  endlessDifficultyScale,
  endlessLifetimeScale,
  endlessSeriesGraceScale,
  endlessTalentChoices,
  endlessTotalGate,
  endlessWorld,
} from '@/config/endless';
import type { EndlessState } from '@/config/endless';
import { resolveStats } from '@/config/talents';
import type { TalentId } from '@/config/talents';
import type * as ChallengeModule from '@/systems/ChallengeSystem';
import type * as ProgressionModule from '@/systems/ProgressionSystem';
import type * as SaveSystemModule from '@/systems/SaveSystem';
import type { RunStats, SaveData } from '@/types';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');
const COMPLETED_AT = '2026-12-10T12:00:00.000Z';
/** Mittag UTC: in jeder Zeitzone zwischen -11 und +11 derselbe Kalendertag. */
const TODAY = new Date('2026-12-10T12:00:00.000Z');

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

type Session = {
  Challenge: typeof ChallengeModule;
  Progression: typeof ProgressionModule;
  SaveSystem: typeof SaveSystemModule;
};

/** Frische Module je Szenario: `SaveSystem` cached im Modul (CLAUDE.md). */
async function freshSession(
  overrides: Partial<SaveData>,
): Promise<{ session: Session; initial: SaveData }> {
  window.localStorage.clear();
  vi.resetModules();
  const SaveSystem = await import('@/systems/SaveSystem');
  const Progression = await import('@/systems/ProgressionSystem');
  const Challenge = await import('@/systems/ChallengeSystem');
  const initial = SaveSystem.update((data) => {
    Object.assign(data, structuredClone(overrides));
  });
  return { session: { Challenge, Progression, SaveSystem }, initial: plain(initial) };
}

function plain<T>(value: T): T {
  return JSON.parse(JSON.stringify(value)) as T;
}

function run(
  score: number,
  xpGained: number,
  overrides: Partial<RunStats> = {},
  collected: Partial<RunStats['collected']> = {},
): RunStats {
  const full = { poor: 0, common: 0, uncommon: 0, rare: 0, epic: 0, legendary: 0, ...collected };
  const total = Object.values(full).reduce((sum, value) => sum + value, 0);
  return {
    worldId: 'silberhain',
    score,
    bestCombo: 7,
    bestMultiplier: 1.5,
    collected: full,
    totalCollected: total,
    missed: 3,
    xpGained,
    durationMs: 90_000,
    completedAt: COMPLETED_AT,
    ...overrides,
  };
}

// --- Tageslauf ---------------------------------------------------------------

async function dailyCase(
  name: string,
  overrides: Partial<SaveData>,
  worldId: string,
  stats: RunStats,
): Promise<Record<string, unknown>> {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(TODAY);
  const { session, initial } = await freshSession(overrides);
  const { Challenge, Progression, SaveSystem } = session;
  const started = Challenge.startDaily(worldId);
  const startedCompleted = started.dailyCompleted === true;
  // Reihenfolge wie GameScene.ts endRun, Tageslauf-Zweig.
  Challenge.submitRound(stats);
  const progression = Progression.applyRun(stats);
  const reward = Challenge.completeDaily(stats, null);
  const state = Challenge.getState()!;
  return {
    name,
    initial,
    worldId,
    run: stats,
    dailyKey: started.dailyKey,
    seed: started.seed,
    startedCompleted,
    progression,
    reward,
    dailyRewardCoins: state.dailyRewardCoins ?? null,
    save: plain(SaveSystem.load()),
  };
}

// --- Endlos ------------------------------------------------------------------

interface EndlessRoundSpec {
  raw: RunStats;
  combo: number;
  hold: number;
  /** Index in `endlessTalentChoices` je Wahl; die Wahl ist im Spiel ein Tipp. */
  picks: number[];
}

/** GameScene.ts `endEndlessRound` + `showEndlessCheckpoint`, Zeile fuer Zeile. */
async function endlessCase(
  name: string,
  overrides: Partial<SaveData>,
  rounds: EndlessRoundSpec[],
): Promise<Record<string, unknown>> {
  const { session, initial } = await freshSession(overrides);
  const { Progression, SaveSystem } = session;
  let state: EndlessState = {
    sessionId: `session-${name}`,
    round: 1,
    totalScore: 0,
    totalXp: 0,
    totalCoins: 0,
    rescueUsed: false,
    talents: {},
  };
  const steps: Record<string, unknown>[] = [];
  for (const spec of rounds) {
    const before = structuredClone(state);
    const stats = resolveStats(state.talents);
    const roundValues = {
      comboGraceMs: Math.round(stats.comboGraceMs * endlessSeriesGraceScale(state.round)),
      lifetimeScale: endlessLifetimeScale(state.round),
      difficultyScale: endlessDifficultyScale(state.round),
      worldId: endlessWorld(state.round).id,
      shieldMs: (state.carriedCombo ?? 0) > 0 ? 3_000 : 0,
    };
    const passed = state.totalScore + spec.raw.score >= endlessTotalGate(state.round);
    const roundStats: RunStats = {
      ...spec.raw,
      endlessRound: state.round,
      endlessSessionId: state.sessionId,
      endlessTalents: { ...state.talents },
      durationMs: ENDLESS_ROUND_MS,
      completedAt: COMPLETED_AT,
    };
    const progression = Progression.applyRun(roundStats);
    state.totalScore += roundStats.score;
    state.carriedCombo = spec.combo;
    state.carriedHoldProgress = spec.hold;
    state.totalXp += roundStats.xpGained;
    state.totalCoins += progression.coinsGained;
    const afterRecord = structuredClone(state);
    const picked: TalentId[] = [];
    let remaining = state.round % ENDLESS_DOUBLE_TALENT_EVERY === 0 ? 2 : 1;
    const talentPicks = remaining;
    if (passed) {
      for (const pickIndex of spec.picks) {
        const available = endlessTalentChoices(state.talents);
        if (remaining <= 0 || available.length === 0) break;
        const id = available[pickIndex % available.length]!;
        state.talents = { ...state.talents, [id]: (state.talents[id] ?? 0) + 1 };
        picked.push(id);
        remaining -= 1;
      }
    }
    steps.push({
      before,
      raw: spec.raw,
      combo: spec.combo,
      hold: spec.hold,
      roundValues,
      passed,
      roundStats,
      progression,
      afterRecord,
      talentPicks,
      picked,
      afterPicks: structuredClone(state),
      save: plain(SaveSystem.load()),
    });
    if (!passed) break;
    state = { ...state, round: state.round + 1, talents: { ...state.talents } };
  }
  return { name, initial, steps };
}

// --- Bot-Duell ---------------------------------------------------------------

async function botCase(
  name: string,
  overrides: Partial<SaveData>,
  difficulty: 'easy' | 'normal' | 'hard',
  stats: RunStats,
  nowMs: number,
  random: number,
): Promise<Record<string, unknown>> {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(nowMs);
  const { session, initial } = await freshSession(overrides);
  const { Challenge, SaveSystem } = session;
  vi.spyOn(Math, 'random').mockReturnValue(random);
  const started = Challenge.startBot('silberhain', difficulty);
  vi.mocked(Math.random).mockRestore();
  Challenge.submitRound(stats);
  const state = Challenge.getState()!;
  const winner = Challenge.winnerIndex();
  const reward = Challenge.awardBotVictory();
  return {
    name,
    initial,
    difficulty,
    seed: started.seed,
    run: stats,
    rounds: plain(state.rounds),
    winner,
    reward: reward ? plain(reward) : null,
    save: plain(SaveSystem.load()),
  };
}

test('Modi-Referenzdaten erzeugen', async () => {
  const daily = [
    await dailyCase('frisch, null Punkte', {}, 'silberhain', run(0, 0)),
    await dailyCase(
      'mittlere Leistung',
      { level: 4, xp: 120, coins: 30 },
      'frostzinne',
      run(4_321, 900, { worldId: 'frostzinne' }, { common: 12, rare: 3 }),
    ),
    await dailyCase(
      'hohe Leistung mit Levelaufstieg',
      { level: 2, xp: 0, coins: 5, totalDailyRuns: 3, dailyBestScore: 9_999 },
      'silberhain',
      run(60_000, 4_000, {}, { uncommon: 20, epic: 2, legendary: 1 }),
    ),
    await dailyCase(
      'gestern gespielt',
      { lastDailyKey: '2026-12-09', dailyBestScore: 2_000, totalDailyRuns: 5 },
      'silberhain',
      run(1_500, 300, {}, { common: 8 }),
    ),
    await dailyCase(
      'heute schon gespielt',
      { lastDailyKey: '2026-12-10', dailyBestScore: 2_000, totalDailyRuns: 6 },
      'silberhain',
      run(8_000, 600, {}, { rare: 4 }),
    ),
  ];

  const endless = [
    await endlessCase('Runde 1 verfehlt', {}, [
      { raw: run(320, 140, { durationMs: undefined }, { common: 9 }), combo: 2, hold: 1, picks: [0] },
    ]),
    await endlessCase('vier Runden, doppelte Wahl, Ende in Runde 5', { level: 6, xp: 50 }, [
      { raw: run(640, 200, {}, { common: 10, uncommon: 2 }), combo: 3, hold: 0, picks: [1] },
      { raw: run(1_500, 380, {}, { uncommon: 8, rare: 2 }), combo: 0, hold: 2, picks: [4] },
      { raw: run(2_900, 700, {}, { rare: 6, epic: 1 }), combo: 9, hold: 4, picks: [2] },
      { raw: run(4_400, 1_200, {}, { rare: 9, epic: 3 }), combo: 12, hold: 3, picks: [0, 7] },
      { raw: run(100, 90, {}, { poor: 3 }), combo: 1, hold: 0, picks: [0] },
    ]),
    await endlessCase('knapp genau auf dem Ziel', {}, [
      { raw: run(500, 100, {}, { common: 10 }), combo: 1, hold: 2, picks: [3] },
      { raw: run(1_399, 100, {}, { common: 10 }), combo: 0, hold: 0, picks: [0] },
    ]),
  ];

  const bot = [
    await botCase('leicht gewonnen', {}, 'easy', run(5_000, 900, {}, { rare: 5 }), 1_765_400_000_000, 0.123456),
    await botCase('normal', { level: 3 }, 'normal', run(7_777, 1_100, {}, { uncommon: 11 }), 1_765_400_123_456, 0.5),
    await botCase('schwer verloren', {}, 'hard', run(6_000, 800, {}, { common: 30 }), 1_765_401_000_000, 0.987654),
    await botCase('null gegen null', {}, 'normal', run(0, 0), 1_765_402_000_000, 0.25),
  ];

  // Jede Gruppe muss ihre Kanten auch wirklich treffen - sonst prueft die
  // Swift-Seite weniger, als ihr Name behauptet.
  expect(daily.some((entry) => entry.reward === null)).toBe(true);
  expect(daily.filter((entry) => entry.reward !== null).length).toBeGreaterThan(2);
  expect(
    endless.flatMap((entry) => entry.steps as Record<string, unknown>[]).some((s) => s.talentPicks === 2),
  ).toBe(true);
  expect(bot.some((entry) => entry.winner === 0)).toBe(true);
  expect(bot.some((entry) => entry.winner !== 0)).toBe(true);

  mkdirSync(OUT_DIR, { recursive: true });
  writeFileSync(join(OUT_DIR, 'modes.json'), `${JSON.stringify({ daily, endless, bot })}\n`);
});
