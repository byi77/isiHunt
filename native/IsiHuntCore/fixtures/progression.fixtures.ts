/**
 * Referenzdaten fuer die Fortschritts- und Belohnungsregeln (ADR-0043).
 *
 * Laeuft die ECHTEN TypeScript-Funktionen - ProgressionSystem mit dem echten
 * SaveSystem, AchievementProgressSystem, NextGoalSystem, RewardPackageSystem -
 * ueber skriptgesteuerte Szenarien und schreibt Eingabe und Ergebnis nach
 * `Tests/IsiHuntCoreTests/Fixtures/progression.json`. Die Swift-Tests rechnen
 * dieselben Szenarien und vergleichen exakt.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 *
 * Bewusst deterministisch: Eigener Zufallsgenerator mit festem Seed und eine
 * eingefrorene Uhr, damit ein erneutes Erzeugen dieselbe Datei liefert.
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { expect, test, vi } from 'vitest';

import { ACHIEVEMENTS } from '@/config/achievements';
import { MAX_LEVEL, xpForLevel } from '@/config/GameConfig';
import {
  REWARD_CODE_MAX_BOOST_APPLICATIONS,
  REWARD_CODE_MAX_COINS,
  REWARD_CODE_MAX_LEVEL,
  REWARD_CODE_XP_FACTORS,
} from '@/config/rewardCodes';
import { SHIP_AURAS, SHIP_COLORS, SHIP_SHAPES } from '@/config/shop';
import { TALENTS } from '@/config/talents';
import { WORLDS } from '@/config/worlds';
import {
  achievementCategory,
  achievementCategoryIcon,
  achievementCategoryLabel,
  filterAchievements,
  getAchievementProgress,
  getNextAchievement,
  type AchievementCategory,
  type AchievementFilter,
} from '@/systems/AchievementProgressSystem';
import { getNextGoal } from '@/systems/NextGoalSystem';
import { validateRewardPackage } from '@/systems/RewardPackageSystem';
import type * as ProgressionModule from '@/systems/ProgressionSystem';
import type * as SaveSystemModule from '@/systems/SaveSystem';
import type { RunStats, SaveData } from '@/types';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');
/** Eingefrorene Uhr: Ersatzwert fuer fehlende `completedAt`. */
const NOW = '2026-12-09T10:11:12.345Z';

// --- Deterministischer Zufall (mulberry32) ----------------------------------

function makeRandom(seed: number): () => number {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const random = makeRandom(20261209);
const int = (min: number, max: number): number => min + Math.floor(random() * (max - min + 1));
const pick = <T>(list: readonly T[]): T => list[Math.floor(random() * list.length)]!;
const chance = (p: number): boolean => random() < p;

const WORLD_IDS = WORLDS.map((w) => w.id);
const RARITIES = ['poor', 'common', 'uncommon', 'rare', 'epic', 'legendary'] as const;

function emptyCollected(): Record<(typeof RARITIES)[number], number> {
  return { poor: 0, common: 0, uncommon: 0, rare: 0, epic: 0, legendary: 0 };
}

const COMPLETED_AT_CHOICES: (string | undefined)[] = [
  undefined,
  undefined,
  '2026-08-16T12:34:56.000Z',
  '2026-08-17T01:02:03.456Z',
  '2026-08-18T12:34:56Z',
  '2026-08-19T12:34:56+02:00',
  '2026-08-20',
  'kaputt',
  '',
];

/** Ein zufaelliger, aber wohlgeformter Run. */
function randomRun(profile: 'normal' | 'big' | 'tiny' | 'endless'): RunStats {
  const collected = emptyCollected();
  const total = profile === 'tiny' ? int(0, 6) : profile === 'big' ? int(60, 160) : int(10, 70);
  for (let i = 0; i < total; i += 1) {
    const roll = random();
    const rarity =
      roll < 0.3
        ? 'poor'
        : roll < 0.6
          ? 'common'
          : roll < 0.8
            ? 'uncommon'
            : roll < 0.92
              ? 'rare'
              : roll < 0.98
                ? 'epic'
                : 'legendary';
    collected[rarity] += 1;
  }
  const xpBase =
    profile === 'big' ? int(8_000, 60_000) : profile === 'tiny' ? int(0, 400) : int(600, 4_000);
  const run: RunStats = {
    worldId: chance(0.05) ? 'unbekannte-welt' : pick(WORLD_IDS),
    score:
      profile === 'big' ? int(8_000, 160_000) : profile === 'tiny' ? int(0, 800) : int(300, 9_000),
    bestCombo: profile === 'big' ? int(10, 70) : int(0, 30),
    bestMultiplier: 1 + int(0, 40) / 10,
    collected,
    totalCollected: total,
    missed: chance(0.3) ? 0 : int(0, 25),
    xpGained: xpBase,
  };
  if (profile === 'endless') {
    run.endlessRound = int(1, 12);
    run.durationMs = 30_000;
  } else if (chance(0.7)) {
    run.durationMs = chance(0.5) ? 90_000 : int(20_000, 120_000);
  }
  const completedAt = pick(COMPLETED_AT_CHOICES);
  if (completedAt !== undefined) run.completedAt = completedAt;
  if (chance(0.2)) {
    run.bonus = { entries: [], score: int(0, 500), xp: int(0, 500), capped: chance(0.5) };
  }
  return run;
}

/** Ein kaputter Run: negative und riesige Werte, wie sie ein defekter Pfad liefern koennte. */
function malformedRun(): RunStats {
  const collected = emptyCollected();
  for (const rarity of RARITIES) collected[rarity] = chance(0.5) ? -int(1, 30) : int(0, 5);
  return {
    worldId: pick(WORLD_IDS),
    score: chance(0.5) ? -int(1, 5_000) : int(0, 300),
    bestCombo: -int(0, 10),
    bestMultiplier: 1,
    collected,
    totalCollected: chance(0.5) ? -int(1, 100) : int(0, 20),
    missed: -int(0, 5),
    xpGained: chance(0.5) ? -int(1, 100_000) : int(0, 300),
    durationMs: chance(0.5) ? -90_000 : int(1_000, 50_000),
    ...(chance(0.3) ? { endlessRound: int(1, 6) } : {}),
  };
}

// --- SaveSystem-Huelle -------------------------------------------------------

type Session = {
  Progression: typeof ProgressionModule;
  SaveSystem: typeof SaveSystemModule;
};

/**
 * Frisches Modul-Paar je Szenario: `SaveSystem` haelt den Spielstand in einem
 * Modul-Cache, der ein `localStorage.clear()` ueberlebt.
 */
async function freshSession(
  overrides: Partial<SaveData>,
): Promise<{ session: Session; initial: SaveData }> {
  window.localStorage.clear();
  vi.resetModules();
  const SaveSystem = await import('@/systems/SaveSystem');
  const Progression = await import('@/systems/ProgressionSystem');
  const initial = SaveSystem.update((data) => {
    Object.assign(data, structuredClone(overrides));
  });
  return { session: { Progression, SaveSystem }, initial: plain(initial) };
}

/** Auf reines JSON reduziert: `undefined` faellt weg, wie im Spielstand. */
function plain<T>(value: T): T {
  return JSON.parse(JSON.stringify(value)) as T;
}

type Step = Record<string, unknown>;

interface Scenario {
  name: string;
  initial: SaveData;
  steps: Step[];
}

type StepSpec =
  | { op: 'run'; run: RunStats }
  | { op: 'daily'; coins: number; xp: number }
  | { op: 'bot'; coins: number; xp: number }
  | { op: 'grantLevels'; count: number }
  | { op: 'purchaseTalent'; id: string }
  | { op: 'resetTalents' }
  | { op: 'purchaseShape'; id: string }
  | { op: 'purchaseColor'; id: string }
  | { op: 'purchaseAura'; id: string }
  | { op: 'equip'; shape?: string; color?: string; aura?: string };

async function runScenario(
  name: string,
  overrides: Partial<SaveData>,
  specs: StepSpec[],
): Promise<Scenario> {
  const { session, initial } = await freshSession(overrides);
  const { Progression, SaveSystem } = session;
  const steps: Step[] = [];
  for (const spec of specs) {
    const step: Step = { ...spec };
    if (spec.op === 'run') {
      step.preview = Progression.previewAchievementIds(SaveSystem.load(), spec.run);
      step.coinsForRun = Progression.coinsForRun(spec.run);
      step.result = Progression.applyRun(spec.run);
    } else if (spec.op === 'daily') {
      step.result = Progression.applyDailyBonus(spec.coins, spec.xp);
    } else if (spec.op === 'bot') {
      step.result = Progression.applyBotVictoryBonus(spec.coins, spec.xp);
    } else if (spec.op === 'grantLevels') {
      Progression.grantLevels(spec.count);
    } else if (spec.op === 'purchaseTalent') {
      step.ok = Progression.purchaseTalent(spec.id as never) !== null;
    } else if (spec.op === 'purchaseShape') {
      step.ok = Progression.purchaseShipShape(spec.id) !== null;
    } else if (spec.op === 'purchaseColor') {
      step.ok = Progression.purchaseShipColor(spec.id) !== null;
    } else if (spec.op === 'purchaseAura') {
      step.ok = Progression.purchaseShipAura(spec.id) !== null;
    } else if (spec.op === 'equip') {
      step.ok = Progression.equipShip(spec.shape, spec.color, spec.aura) !== null;
    } else {
      step.ok = Progression.resetTalents() !== null;
    }
    const save = SaveSystem.load();
    step.save = plain(save);
    step.progress = Progression.getLevelProgress(save);
    steps.push(step);
  }
  return { name, initial, steps };
}

/** XP, die von Level `from` genau bis zum Beginn von Level `to` fehlt. */
function xpBetween(from: number, to: number): number {
  let xp = 0;
  for (let level = from; level < to; level += 1) xp += xpForLevel(level);
  return xp;
}

function runWithXp(xp: number, overrides: Partial<RunStats> = {}): RunStats {
  return {
    worldId: WORLD_IDS[0]!,
    score: 0,
    bestCombo: 0,
    bestMultiplier: 1,
    collected: emptyCollected(),
    totalCollected: 0,
    missed: 0,
    xpGained: xp,
    ...overrides,
  };
}

async function buildScenarios(): Promise<Scenario[]> {
  const scenarios: Scenario[] = [];

  // 1. Lange Folgen aus dem Nichts: normale, grosse und kleine Runs.
  for (const [name, profiles] of [
    ['normal-lange-folge', ['normal']],
    ['gemischt', ['normal', 'tiny', 'big', 'normal', 'endless']],
    ['grosse-sprunge', ['big', 'big', 'tiny', 'big']],
    ['endlos', ['endless', 'endless', 'normal']],
  ] as const) {
    const specs: StepSpec[] = [];
    const length = name === 'normal-lange-folge' ? 70 : 40;
    for (let i = 0; i < length; i += 1) {
      specs.push({ op: 'run', run: randomRun(profiles[i % profiles.length]!) });
      if (i % 9 === 4) specs.push({ op: 'daily', coins: int(0, 600), xp: int(0, 3_000) });
    }
    scenarios.push(await runScenario(name, {}, specs));
  }

  // 2. Kaputte Runs aus dem Nichts und mitten in einer Folge.
  {
    const specs: StepSpec[] = [];
    for (let i = 0; i < 24; i += 1) {
      specs.push({ op: 'run', run: i % 3 === 0 ? randomRun('normal') : malformedRun() });
    }
    scenarios.push(await runScenario('kaputte-runs', {}, specs));
  }

  // 3. Genau an jeder Weltschwelle: eins davor, genau drauf, mehrere auf einmal.
  for (const world of WORLDS.filter((w) => w.unlockLevel > 1)) {
    const level = world.unlockLevel - 1;
    scenarios.push(
      await runScenario(`weltschwelle-${world.id}`, { level, xp: xpForLevel(level) - 1 }, [
        { op: 'run', run: runWithXp(0) },
        { op: 'run', run: runWithXp(1) },
        { op: 'run', run: runWithXp(xpForLevel(world.unlockLevel) - 1) },
        {
          op: 'run',
          run: runWithXp(xpForLevel(world.unlockLevel), { score: 4_000, bestCombo: 15 }),
        },
        { op: 'run', run: runWithXp(xpBetween(world.unlockLevel + 1, world.unlockLevel + 6)) },
      ]),
    );
  }

  // 4. Ein einziger Run ueber alle Schwellen (von Level 1 bis Maximalstufe und darueber hinaus).
  scenarios.push(
    await runScenario('ein-run-bis-maximum', {}, [
      {
        op: 'run',
        run: runWithXp(xpBetween(1, MAX_LEVEL) + 123_456, { score: 99_999, totalCollected: 90 }),
      },
      { op: 'run', run: runWithXp(999_999) },
      { op: 'daily', coins: 1_000_000, xp: 1_000_000 },
      { op: 'bot', coins: 10, xp: 10 },
    ]),
  );
  scenarios.push(
    await runScenario('knapp-unter-maximum', { level: MAX_LEVEL - 1, xp: 0 }, [
      { op: 'run', run: runWithXp(xpForLevel(MAX_LEVEL - 1) - 1) },
      { op: 'run', run: runWithXp(1) },
      { op: 'run', run: runWithXp(5_000) },
    ]),
  );
  scenarios.push(
    await runScenario('maximalstufe-mit-rest-xp', { level: MAX_LEVEL, xp: 999_999 }, [
      { op: 'daily', coins: 1_000_000, xp: 1_000_000 },
      { op: 'run', run: runWithXp(999_999) },
    ]),
  );
  // Beschaedigter Stand: Level unter dem Maximum, aber absurde XP.
  scenarios.push(
    await runScenario('beschaedigte-xp', { level: 1, xp: 5_000_000_000 }, [
      { op: 'run', run: runWithXp(0) },
      { op: 'daily', coins: 0, xp: 0 },
    ]),
  );

  // 5. Tageslauf- und Bot-Bonus mit krummen Zahlen.
  {
    const specs: StepSpec[] = [];
    for (const [coins, xp] of [
      [0, 0],
      [2.5, 0.5],
      [0.4, 1.5],
      [-3, -10],
      [-0.5, -0.4],
      [149.5, 1_000.49],
      [1e6, 5e5],
      [250, 3_200],
      [25, xpBetween(1, 12)],
    ] as const) {
      specs.push({ op: 'daily', coins, xp });
      specs.push({ op: 'bot', coins: coins + 1, xp: xp + 1 });
    }
    scenarios.push(await runScenario('bonuspfade', {}, specs));
  }

  // 6. grantLevels: Null, eins, mehrere, negativ, ueber das Maximum.
  {
    const specs: StepSpec[] = [];
    for (const count of [0, 1, 3, -3, 5, 20, MAX_LEVEL + 50, 2, 1_000_000_000_000]) {
      specs.push({ op: 'grantLevels', count });
    }
    scenarios.push(await runScenario('grant-levels', { xp: 77 }, specs));
    scenarios.push(
      await runScenario('grant-levels-mitte', { level: 33, xp: 12, talentPoints: 2, coins: 40 }, [
        { op: 'grantLevels', count: 4 },
        { op: 'grantLevels', count: -1 },
        { op: 'grantLevels', count: 70 },
      ]),
    );
  }

  // 7. Talente kaufen und zuruecksetzen.
  {
    const specs: StepSpec[] = [{ op: 'purchaseTalent', id: 'reach' }, { op: 'resetTalents' }];
    for (const talent of TALENTS) {
      for (let i = 0; i <= talent.maxRank; i += 1)
        specs.push({ op: 'purchaseTalent', id: talent.id });
    }
    specs.push(
      { op: 'resetTalents' },
      { op: 'resetTalents' },
      { op: 'purchaseTalent', id: 'gibt-es-nicht' },
    );
    scenarios.push(await runScenario('talente', { talentPoints: 100 }, specs));
    scenarios.push(
      await runScenario('talente-aus-run', {}, [
        { op: 'purchaseTalent', id: 'reach' },
        { op: 'run', run: runWithXp(xpBetween(1, 8)) },
        { op: 'purchaseTalent', id: 'reach' },
        { op: 'purchaseTalent', id: 'magnetism' },
        { op: 'resetTalents' },
        { op: 'run', run: runWithXp(xpBetween(8, 12)) },
      ]),
    );
  }

  // 7b. Laden: Kaeufe und Anziehen, auch abgelehnte.
  {
    const everyShape = SHIP_SHAPES.map((s) => ({ op: 'purchaseShape', id: s.id }) as StepSpec);
    const everyColor = SHIP_COLORS.map((c) => ({ op: 'purchaseColor', id: c.id }) as StepSpec);
    const everyAura = SHIP_AURAS.map((a) => ({ op: 'purchaseAura', id: a.id }) as StepSpec);
    // Alles der Reihe nach bei knappem Geld: Die Grenze zwischen "reicht" und
    // "reicht nicht" faellt mitten in die Liste.
    scenarios.push(
      await runScenario('laden-knapp', { coins: 3_000 }, [
        ...everyShape,
        ...everyColor,
        ...everyAura,
        { op: 'purchaseShape', id: 'delta' },
      ]),
    );
    scenarios.push(
      await runScenario('laden-reich', { coins: 5_000_000, level: 50 }, [
        ...everyShape,
        ...everyColor,
        ...everyAura,
      ]),
    );
    scenarios.push(
      await runScenario('laden-ungenau', { coins: 100 }, [
        { op: 'purchaseShape', id: 'delta' },
        { op: 'purchaseShape', id: 'gibt-es-nicht' },
        { op: 'purchaseShape', id: '' },
        { op: 'purchaseColor', id: 'gibt-es-nicht' },
        { op: 'purchaseAura', id: 'gibt-es-nicht' },
        { op: 'purchaseShape', id: 'arrow' },
        { op: 'purchaseColor', id: 'world' },
        { op: 'purchaseAura', id: 'none' },
        { op: 'purchaseColor', id: 'platinum' },
        { op: 'purchaseAura', id: 'prismasurge' },
        { op: 'equip', shape: 'gibt-es-nicht' },
        { op: 'equip', shape: 'delta' },
        { op: 'equip' },
        { op: 'equip', shape: '', color: '', aura: '' },
      ]),
    );
    // Prismaflut: Level 49 genuegt nicht, 50 schon; Geld ist da.
    scenarios.push(
      await runScenario('laden-aura-level', { coins: 1_000_000, level: 49 }, [
        { op: 'purchaseAura', id: 'prismasurge' },
        { op: 'grantLevels', count: 1 },
        { op: 'purchaseAura', id: 'prismasurge' },
        { op: 'purchaseAura', id: 'prismasurge' },
      ]),
    );
    // Anziehen: besessen, nicht besessen, gemischt, schon getragen.
    scenarios.push(
      await runScenario('laden-anziehen', { coins: 20_000, level: 50 }, [
        { op: 'purchaseShape', id: 'delta' },
        { op: 'purchaseColor', id: 'gold' },
        { op: 'purchaseAura', id: 'wingbeat' },
        { op: 'equip', shape: 'arrow', color: 'world', aura: 'none' },
        { op: 'equip', shape: 'arrow', color: 'world', aura: 'none' },
        { op: 'equip', shape: 'delta', color: 'ember', aura: 'prismasurge' },
        { op: 'equip', shape: 'crown', color: 'gold', aura: 'heartbeat' },
        { op: 'equip', aura: 'none' },
        { op: 'equip', aura: 'wingbeat' },
        { op: 'purchaseShape', id: 'delta' },
      ]),
    );
    // Vorbelegter Besitz und schon gemerkte Neu-Markierung.
    scenarios.push(
      await runScenario(
        'laden-vorbelegt',
        {
          coins: 2_000,
          ownedShipShapes: ['arrow', 'delta'],
          shipShape: 'delta',
          newCosmeticIds: ['shapes:delta'],
          lastPurchasedCosmetic: { category: 'shapes', id: 'delta' },
        },
        [
          { op: 'purchaseShape', id: 'delta' },
          { op: 'purchaseShape', id: 'sickle' },
          { op: 'purchaseColor', id: 'gold' },
          { op: 'purchaseColor', id: 'ice' },
        ],
      ),
    );
  }

  // 8. Vorbelegte Staende: Bestwerte, Erfolge, Talente, andere Welt.
  scenarios.push(
    await runScenario(
      'vorbelegt',
      {
        level: 18,
        xp: 400,
        coins: 321,
        talentPoints: 1,
        talents: { reach: 2, luck: 1 },
        bestScore: 7_000,
        bestScoreRecordedAt: '2026-01-02T03:04:05.006Z',
        bestCombo: 20,
        totalRuns: 41,
        totalScore: 123_456,
        totalPlayTimeMs: 59 * 60_000 + 59_999,
        totalDailyRuns: 6,
        unlockedAchievements: ['first_hunt', 'combo_10'],
        collected: { poor: 100, common: 90, uncommon: 50, rare: 20, epic: 4, legendary: 0 },
        lastWorldId: WORLD_IDS[2]!,
      },
      [
        { op: 'run', run: randomRun('normal') },
        { op: 'run', run: randomRun('big') },
        { op: 'run', run: randomRun('big') },
        { op: 'run', run: randomRun('endless') },
        { op: 'run', run: randomRun('normal') },
      ],
    ),
  );

  return scenarios;
}

// --- coinsForRun solo --------------------------------------------------------

async function buildCoinCases(): Promise<{ run: RunStats; coins: number }[]> {
  const { session } = await freshSession({});
  const cases: RunStats[] = [];
  for (let i = 0; i < 80; i += 1) {
    cases.push(
      i % 4 === 3 ? malformedRun() : randomRun(pick(['normal', 'big', 'tiny', 'endless'] as const)),
    );
  }
  // Kanten der Stufen: genau auf und unter den Schwellen.
  for (const total of [0, 1, 4, 5, 9, 10, 49, 50, 500, 5_000]) {
    for (const rarity of RARITIES) {
      const collected = emptyCollected();
      collected[rarity] = total;
      cases.push(runWithXp(0, { collected, totalCollected: total }));
    }
  }
  for (const round of [1, 2, 3, 8, 20]) {
    for (const durationMs of [0, 1, 29_999, 30_000, 45_001, 90_000, 150_000]) {
      cases.push(runWithXp(0, { endlessRound: round, durationMs, totalCollected: 17 }));
    }
  }
  cases.push(runWithXp(0, { endlessRound: 0, durationMs: 30_000 }));
  cases.push(runWithXp(0, { endlessRound: 3 }));
  return cases.map((run) => ({ run, coins: session.Progression.coinsForRun(run) }));
}

// --- Erfolgsfortschritt ------------------------------------------------------

function achievementSaves(base: SaveData): SaveData[] {
  const make = (overrides: Partial<SaveData>): SaveData => ({
    ...structuredClone(base),
    ...overrides,
  });
  const saves: SaveData[] = [
    make({}),
    make({ totalRuns: 1, unlockedAchievements: ['first_hunt'] }),
    make({ bestCombo: 9, unlockedAchievements: ['first_hunt'] }),
    make({ bestCombo: 24, totalRuns: 30 }),
    make({ totalDailyRuns: 5 }),
    make({ totalDailyRuns: 7 }),
    make({ totalDailyRuns: 29 }),
    make({ totalDailyRuns: 40 }),
    make({ bestScore: 2_750 }),
    make({ bestScore: 5_000 }),
    make({ bestScore: 34_999 }),
    make({ bestScore: 200_000 }),
    make({
      collected: { poor: 900, common: 800, uncommon: 500, rare: 49, epic: 9, legendary: 12 },
    }),
    make({
      collected: {
        poor: 5_000,
        common: 4_000,
        uncommon: 3_000,
        rare: 400,
        epic: 100,
        legendary: 30,
      },
    }),
    make({ level: 2 }),
    make({ level: 10, xp: 5 }),
    make({ level: 33 }),
    make({ level: 75 }),
    make({ level: MAX_LEVEL }),
    make({ totalPlayTimeMs: 59 * 60_000 + 59_999 }),
    make({ totalPlayTimeMs: 5 * 3_600_000 }),
    make({ totalPlayTimeMs: 11 * 3_600_000 }),
    make({ talents: { reach: 1 } }),
    make({ talents: { reach: 5, swiftness: 5, magnetism: 4, luck: 5, shield: 3 } }),
    make({
      talents: {
        reach: 5,
        swiftness: 5,
        magnetism: 4,
        endurance: 4,
        focus: 4,
        prospector: 3,
        insight: 5,
        fortune: 5,
        resonance: 3,
        shield: 3,
        luck: 5,
      },
    }),
    make({ totalRuns: 120, unlockedAchievements: ACHIEVEMENTS.slice(0, 12).map((a) => a.id) }),
    make({ unlockedAchievements: ACHIEVEMENTS.map((a) => a.id) }),
    make({
      level: 24,
      totalRuns: 260,
      bestCombo: 60,
      bestScore: 90_000,
      totalPlayTimeMs: 7 * 3_600_000,
      totalDailyRuns: 12,
      unlockedAchievements: ['first_hunt', 'combo_10', 'combo_25', 'score_1000'],
    }),
  ];
  return saves;
}

const FILTERS: AchievementFilter[] = [
  'all',
  'near',
  'open',
  'unlocked',
  'combo',
  'collection',
  'score',
  'worlds',
  'playtime',
  'talents',
  'daily',
  'special',
];

// --- Naechstes Ziel ----------------------------------------------------------

function nextGoalSaves(base: SaveData): SaveData[] {
  const saves: SaveData[] = [];
  const allTalents = Object.fromEntries(TALENTS.map((t) => [t.id, t.maxRank]));
  const talentSets: Record<string, number>[] = [
    {},
    { reach: 1 },
    { reach: 5 },
    { reach: 5, swiftness: 2 },
    {
      reach: 5,
      swiftness: 5,
      magnetism: 4,
      endurance: 4,
      focus: 4,
      prospector: 3,
      insight: 5,
      fortune: 5,
      resonance: 3,
      luck: 5,
    },
    allTalents,
    { ...allTalents, luck: 4 },
  ];
  const levels = new Set<number>([
    1,
    2,
    3,
    4,
    5,
    7,
    8,
    9,
    12,
    20,
    28,
    35,
    54,
    70,
    74,
    99,
    100,
    MAX_LEVEL,
  ]);
  for (const world of WORLDS)
    for (let d = -3; d <= 1; d += 1) levels.add(Math.max(1, world.unlockLevel + d));
  // Der Pfeil gehoert jedem Spieler von Anfang an (Kosten 0); ein Stand ohne
  // ihn oder mit negativen Coins gibt es nicht, `reconcile()` verhindert ihn.
  const sortedShapes = SHIP_SHAPES.filter((s) => s.id !== 'arrow').sort((a, b) => a.cost - b.cost);
  const cheapest = sortedShapes[0]!;
  const coinChoices = [0, 1, cheapest.cost - 1, cheapest.cost, cheapest.cost + 1, 99_999];
  const ownedChoices: string[][] = [
    ['arrow'],
    ['arrow', cheapest.id],
    ['arrow', ...SHIP_SHAPES.slice(0, 3).map((s) => s.id)],
    SHIP_SHAPES.map((s) => s.id),
  ];
  for (const level of [...levels].sort((a, b) => a - b)) {
    for (const talents of talentSets) {
      saves.push({
        ...structuredClone(base),
        level,
        talents,
        talentPoints: chance(0.4) ? int(1, 4) : 0,
        coins: pick(coinChoices),
        ownedShipShapes: pick(ownedChoices),
      });
    }
  }
  // Gezielte Faelle: alles durch, Coins-Kanten, Talentpunkt-Kanten.
  for (const coins of coinChoices) {
    for (const owned of ownedChoices) {
      saves.push({
        ...structuredClone(base),
        level: MAX_LEVEL,
        talents: allTalents,
        coins,
        ownedShipShapes: owned,
      });
      saves.push({
        ...structuredClone(base),
        level: 20,
        talents: allTalents,
        coins,
        ownedShipShapes: owned,
      });
    }
  }
  for (const points of [0, 1, 2]) {
    saves.push({ ...structuredClone(base), talentPoints: points });
    saves.push({
      ...structuredClone(base),
      talentPoints: points,
      talents: { reach: 5, swiftness: 5 },
    });
  }
  return saves;
}

// --- Belohnungspakete --------------------------------------------------------

function rewardInputs(): unknown[] {
  const ok = (grant: unknown): unknown => ({ version: 1, grants: [grant] });
  const inputs: unknown[] = [
    // Gueltig
    {
      version: 1,
      grants: [
        { type: 'coins', amount: 500 },
        { type: 'cosmetic_grant', cosmeticType: 'ship_color', cosmeticId: 'sunset' },
        { type: 'xp_run_boost', factor: 1.5, applications: 2 },
      ],
    },
    {
      version: 7,
      grants: [
        { type: 'minimum_level', level: 25 },
        { type: 'run_effect_boost', effect: 'speed', factor: 1.3, applications: 1 },
        { type: 'run_effect_boost', effect: 'magnetism', factor: 1.3, applications: 10 },
        { type: 'run_effect_boost', effect: 'combo_grace', factor: 1.3, applications: 3 },
        { type: 'shop_god_mode' },
        { type: 'cosmetic_grant', cosmeticType: 'ship_shape', cosmeticId: 'delta' },
        { type: 'cosmetic_grant', cosmeticType: 'ship_aura', cosmeticId: 'a-b_c9' },
        { type: 'coins', amount: 1 },
      ],
    },
    // Zusatzfelder werden verworfen, nicht durchgereicht.
    {
      version: 2,
      extra: 'x',
      grants: [
        { type: 'coins', amount: 5, note: 'ignored' },
        { type: 'shop_god_mode', foo: 1 },
      ],
    },
    // Version
    ...[0, -1, 1.5, '1', null, true, [], {}, Number.MAX_SAFE_INTEGER].map((version) => ({
      version,
      grants: [{ type: 'coins', amount: 5 }],
    })),
    { grants: [{ type: 'coins', amount: 5 }] },
    null,
    'text',
    42,
    [],
    true,
    // Grants-Liste
    { version: 1 },
    { version: 1, grants: [] },
    { version: 1, grants: 'coins' },
    { version: 1, grants: {} },
    { version: 1, grants: Array.from({ length: 8 }, () => ({ type: 'shop_god_mode' })) },
    { version: 1, grants: Array.from({ length: 9 }, () => ({ type: 'shop_god_mode' })) },
    // Einzelne Grants
    ...[null, 'coins', 5, [], { amount: 5 }, { type: 5 }, { type: null }].map((grant) => ok(grant)),
    ok({ type: 'save_patch', path: 'coins', value: 999999 }),
    ok({ type: 'Coins', amount: 5 }),
    ok({ type: '', amount: 5 }),
    // Coins
    ...[0, 1, 100_000, 100_001, -5, 2.5, '500', null, true, Number.NaN, 1e300].map((amount) =>
      ok({ type: 'coins', amount }),
    ),
    ok({ type: 'coins' }),
    // Level
    ...[0, 1, 100, 101, 50.5, '5', null].map((level) => ok({ type: 'minimum_level', level })),
    ok({ type: 'minimum_level' }),
    // XP-Boost
    ...[1.25, 1.3, 1.5, 2, 1, 1.26, 3, '1.5', null, 0].map((factor) =>
      ok({ type: 'xp_run_boost', factor, applications: 2 }),
    ),
    ...[0, 1, 10, 11, 2.5, '2', null, -1].map((applications) =>
      ok({ type: 'xp_run_boost', factor: 1.5, applications }),
    ),
    ok({ type: 'xp_run_boost', factor: 1.5 }),
    // Lauf-Effekt-Boost
    ...['speed', 'magnetism', 'combo_grace', 'luck', 'Speed', '', 5, null].map((effect) =>
      ok({ type: 'run_effect_boost', effect, factor: 1.3, applications: 1 }),
    ),
    ...[1.3, 1.31, 1.25, 2, '1.3', null].map((factor) =>
      ok({ type: 'run_effect_boost', effect: 'speed', factor, applications: 1 }),
    ),
    ...[0, 1, 10, 11, 1.5, null].map((applications) =>
      ok({ type: 'run_effect_boost', effect: 'speed', factor: 1.3, applications }),
    ),
    // Kosmetik
    ...['ship_shape', 'ship_color', 'ship_aura', 'ship_wing', '', 5, null].map((cosmeticType) =>
      ok({ type: 'cosmetic_grant', cosmeticType, cosmeticId: 'ok' }),
    ),
    ...[
      'ok',
      'a',
      'A',
      '',
      'a b',
      'a/b',
      'ae-ue_1',
      'ä',
      'a'.repeat(64),
      'a'.repeat(65),
      '0'.repeat(64),
      'ok\n',
      '-_-',
      5,
      null,
    ].map((cosmeticId) => ok({ type: 'cosmetic_grant', cosmeticType: 'ship_shape', cosmeticId })),
    ok({ type: 'cosmetic_grant', cosmeticType: 'ship_shape' }),
    // Reihenfolge der Fehler: erster ungueltiger Grant zaehlt.
    {
      version: 1,
      grants: [{ type: 'coins', amount: 5 }, { type: 'coins', amount: 0 }, { type: 'nope' }],
    },
    {
      version: 1,
      grants: [{ type: 'coins', amount: 5 }, { type: 'nope' }, { type: 'coins', amount: 0 }],
    },
  ];
  return inputs;
}

// --- Erzeugen ----------------------------------------------------------------

test('Referenzdaten fuer Fortschritt, Erfolge, naechstes Ziel und Belohnungspakete', async () => {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date(NOW));
  try {
    const scenarios = await buildScenarios();
    const coinCases = await buildCoinCases();

    const { initial: defaultSave } = await freshSession({});
    const achievementSet = achievementSaves(defaultSave);
    const achievementCases = achievementSet.map((save) => ({
      save,
      progress: ACHIEVEMENTS.map((a) => ({ id: a.id, ...getAchievementProgress(a, save) })),
      filters: Object.fromEntries(
        FILTERS.map((filter) => [
          filter,
          filterAchievements(ACHIEVEMENTS, save, filter).map((a) => a.id),
        ]),
      ),
      next: getNextAchievement(ACHIEVEMENTS, save)?.id ?? null,
    }));
    const categories = [
      'combo',
      'collection',
      'score',
      'worlds',
      'playtime',
      'talents',
      'daily',
      'special',
    ] as const;
    const categoryTable = ACHIEVEMENTS.map((a) => ({ id: a.id, category: achievementCategory(a) }));
    const categoryLabels = Object.fromEntries(
      categories.map((c: AchievementCategory) => [
        c,
        { label: achievementCategoryLabel(c), icon: achievementCategoryIcon(c) },
      ]),
    );

    const shapes = SHIP_SHAPES.map((s) => ({ id: s.id, name: s.name, cost: s.cost }));
    const goalSaves = nextGoalSaves(defaultSave);
    const nextGoals = goalSaves.map((save) => ({ save, goal: plain(getNextGoal(save)) }));

    const rewards = rewardInputs().map((input) => {
      // NaN ist kein JSON; so wie der Server es sehen wuerde (null).
      const wire = plain(input);
      return { input: wire, result: plain(validateRewardPackage(wire)) };
    });

    const out = {
      now: NOW,
      maxLevel: MAX_LEVEL,
      scenarios,
      coinCases,
      achievementProgress: { cases: achievementCases, categories: categoryTable, categoryLabels },
      nextGoal: { shapes, cases: nextGoals },
      rewardPackage: {
        constants: {
          maxCoins: REWARD_CODE_MAX_COINS,
          maxLevel: REWARD_CODE_MAX_LEVEL,
          maxBoostApplications: REWARD_CODE_MAX_BOOST_APPLICATIONS,
          xpFactors: [...REWARD_CODE_XP_FACTORS],
        },
        cases: rewards,
      },
    };

    mkdirSync(OUT_DIR, { recursive: true });
    writeFileSync(join(OUT_DIR, 'progression.json'), `${JSON.stringify(out)}\n`);
    expect(scenarios.length).toBeGreaterThan(10);
    // Die Szenarien muessen die interessanten Faelle auch wirklich beruehren.
    const results = scenarios
      .flatMap((s) => s.steps)
      .map(
        (s) =>
          s.result as
            | {
                levelsGained?: number;
                unlockedWorldIds?: string[];
                unlockedAchievementIds?: string[];
              }
            | undefined,
      );
    expect(results.some((r) => (r?.levelsGained ?? 0) > 1)).toBe(true);
    expect(results.some((r) => (r?.unlockedWorldIds?.length ?? 0) > 0)).toBe(true);
    expect(results.some((r) => (r?.unlockedAchievementIds?.length ?? 0) > 2)).toBe(true);
    expect(new Set(nextGoals.map((n) => n.goal.kind)).size).toBe(5);
  } finally {
    vi.useRealTimers();
  }
});
