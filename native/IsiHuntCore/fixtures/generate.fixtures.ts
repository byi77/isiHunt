/**
 * Erzeugt die Referenzdaten, gegen die `IsiHuntCoreTests` die Swift-Regeln
 * prueft (ADR-0043: "Gleiches Verhalten belegen, nicht behaupten").
 *
 * Die Zahlen stammen aus dem echten TypeScript- bzw. Phaser-Code, nicht aus
 * einer Nachrechnung. Der Zufallsgenerator wird direkt aus der Phaser-Quelle
 * geladen: Das Paket als Ganzes zieht die Canvas-Erkennung mit und laeuft
 * ausserhalb des Browsers nicht an.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { expect, test } from 'vitest';

import * as Balance from '@/config/balance';
import * as GameConfig from '@/config/GameConfig';
import * as Challenge from '@/config/challenge';
import * as Endless from '@/config/endless';
import * as WorldStars from '@/config/worldStars';
import { ACHIEVEMENTS } from '@/config/achievements';
import { RARITIES, hasRareSpawnWarning, rollRarity } from '@/config/rarities';
import { TALENTS, resolveStats } from '@/config/talents';
import type { TalentRanks } from '@/config/talents';
import { WORLDS, getWorld, unlockedWorlds, worldLootPromotion } from '@/config/worlds';
import { createDefaultSave } from '@/systems/SaveSystem';
import type { RunStats, SaveData } from '@/types';

interface PhaserRng {
  frac(): number;
  integer(): number;
  real(): number;
  integerInRange(min: number, max: number): number;
  between(min: number, max: number): number;
  realInRange(min: number, max: number): number;
  normal(): number;
  uuid(): string;
  pick<T>(array: T[]): T;
  sign(): number;
  weightedPick<T>(array: T[]): T;
  timestamp(min?: number, max?: number): number;
  angle(): number;
  rotation(): number;
  shuffle<T>(array: T[]): T[];
  hash(data: string): number;
  sow(seeds: string[]): void;
  state(state?: string): string;
}

type PhaserRngConstructor = new (seeds?: string[] | string) => PhaserRng;

// CommonJS-Datei aus der Phaser-Quelle, deshalb `require` statt `import`.
const require = createRequire(import.meta.url);
const RandomDataGenerator =
  require('../../../node_modules/phaser/src/math/random-data-generator/RandomDataGenerator.js') as PhaserRngConstructor;

// `node:path` statt `new URL(...)`: Unter jsdom ist `URL` die Browser-Klasse,
// die `fileURLToPath` nicht annimmt.
const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');
const SEQUENCE_LENGTH = 40;
const ROLL_COUNT = 300;

const SEED_CASES: readonly { label: string; seeds: string[] }[] = [
  { label: 'empty-list', seeds: [] },
  { label: 'empty-string', seeds: [''] },
  { label: 'word', seeds: ['isihunt'] },
  { label: 'daily', seeds: ['daily-2026-12-09'] },
  { label: 'duel-code', seeds: ['K7QX-2Z9P'] },
  { label: 'two-seeds', seeds: ['a', 'b'] },
  { label: 'unicode', seeds: ['äöüß ★ \u{1F3AF}'] },
  { label: 'digits', seeds: ['1234567890'] },
  { label: 'long', seeds: ['x'.repeat(500)] },
];

const PICK_ARRAY = ['a', 'b', 'c', 'd', 'e', 'f', 'g'];
const SHUFFLE_ARRAY = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];
const INT_RANGES: readonly [number, number][] = [
  [0, 1],
  [-180, 180],
  [60, 660],
  [170, 1160],
  [5, 5],
  [0, 1_000_000],
];
const REAL_RANGES: readonly [number, number][] = [
  [0, 1],
  [0.8, 1.2],
  [0, Math.PI * 2],
  [-3.5, 7.25],
  [60.5, 659.5],
];

function repeat<T>(count: number, fn: () => T): T[] {
  return Array.from({ length: count }, fn);
}

function methodSequences(seeds: string[]) {
  const fresh = () => new RandomDataGenerator(seeds);
  const run = <T>(fn: (rng: PhaserRng) => T) => {
    const rng = fresh();
    const values = repeat(SEQUENCE_LENGTH, () => fn(rng));
    return { values, finalState: rng.state() };
  };
  return {
    frac: run((r) => r.frac()),
    integer: run((r) => r.integer()),
    real: run((r) => r.real()),
    normal: run((r) => r.normal()),
    uuid: run((r) => r.uuid()),
    pick: run((r) => r.pick(PICK_ARRAY)),
    sign: run((r) => r.sign()),
    weightedPick: run((r) => r.weightedPick(PICK_ARRAY)),
    timestamp: run((r) => r.timestamp()),
    timestampRange: run((r) => r.timestamp(1_000, 2_000)),
    angle: run((r) => r.angle()),
    rotation: run((r) => r.rotation()),
    shuffle: run((r) => r.shuffle([...SHUFFLE_ARRAY])),
    integerInRange: INT_RANGES.map(([min, max]) => ({
      min,
      max,
      ...run((r) => r.integerInRange(min, max)),
    })),
    between: INT_RANGES.map(([min, max]) => ({ min, max, ...run((r) => r.between(min, max)) })),
    realInRange: REAL_RANGES.map(([min, max]) => ({
      min,
      max,
      ...run((r) => r.realInRange(min, max)),
    })),
  };
}

/** Gemischte Folge auf einem Generator: prueft, dass jede Methode den Zustand gleich weiterschiebt. */
function mixedSequence(seeds: string[]) {
  const rng = new RandomDataGenerator(seeds);
  const ops: { op: string; result: unknown }[] = [];
  for (let i = 0; i < 10; i++) {
    ops.push({ op: 'frac', result: rng.frac() });
    ops.push({ op: 'between:60:660', result: rng.between(60, 660) });
    ops.push({ op: 'realInRange:0.8:1.2', result: rng.realInRange(0.8, 1.2) });
    ops.push({ op: 'pick', result: rng.pick(PICK_ARRAY) });
    ops.push({ op: 'weightedPick', result: rng.weightedPick(PICK_ARRAY) });
    ops.push({ op: 'uuid', result: rng.uuid() });
    ops.push({ op: 'angle', result: rng.angle() });
    ops.push({ op: 'state', result: rng.state() });
  }
  return ops;
}

function hashSequence(seeds: string[]) {
  const rng = new RandomDataGenerator(seeds);
  const inputs = ['', ' ', 'a', 'isihunt', 'Ü', '\u{1F3AF}', 'x'.repeat(64)];
  return { inputs, results: inputs.map((input) => rng.hash(input)) };
}

/** Zahlen, deren Darstellung `state()` und Zahlen-Seeds pruefen. */
const NUMBER_SAMPLES = [
  1,
  0.1,
  0.5,
  -0.5,
  100,
  123.456,
  1e21,
  1e-7,
  1.5e-6,
  1e-6,
  123456789012345680000,
  5e-324,
  1.7976931348623157e308,
  2 ** 53,
  0.000001234,
  1 / 3,
  -1e-7,
  4294967295,
  2.3283064365386963e-10,
];
const INT_CONVERSION_SAMPLES = [
  0,
  1.9,
  -1.9,
  2147483647,
  2147483648,
  4294967295,
  4294967296,
  4294967297.5,
  -2147483649,
  1e20,
  -1e20,
  0.5,
  -0.5,
  2 ** 53 + 2,
];
const ROUND_SAMPLES = [
  0.5,
  1.5,
  2.5,
  -0.5,
  -1.5,
  -2.5,
  0.49999999999999994,
  2.4999999999999996,
  -0.49999999999999994,
  1234.5,
  1e15 + 0.5,
  4503599627370495.5,
];

function rngFixture() {
  return {
    seedCases: SEED_CASES.map(({ label, seeds }) => ({
      label,
      seeds,
      initialState: new RandomDataGenerator(seeds).state(),
      methods: methodSequences(seeds),
      mixed: mixedSequence(seeds),
      hash: hashSequence(seeds),
    })),
    stringInit: [
      // Phaser-Eigenheit: Ein String ohne `!rnd` setzt keinen Seed.
      { input: 'kein-state', state: new RandomDataGenerator('kein-state').state() },
      (() => {
        const input = new RandomDataGenerator(['isihunt']).state();
        const rng = new RandomDataGenerator(input);
        return { input, state: rng.state(), fracs: repeat(10, () => rng.frac()) };
      })(),
    ],
    numberStrings: NUMBER_SAMPLES.map((value) => ({ value, text: String(value) })),
    intConversions: INT_CONVERSION_SAMPLES.map((value) => ({
      value,
      int32: value | 0,
      uint32: value >>> 0,
    })),
    rounds: ROUND_SAMPLES.map((value) => ({ value, rounded: Math.round(value) })),
  };
}

const LEVELS = Array.from({ length: 103 }, (_, i) => i);
const RUN_SAMPLES = [0, 0.1, 0.25, 0.3494874184529366, 0.4, 0.5, 1, 1.8, 2.3, 5.2, 7.77, -1];

function balanceFixture() {
  const numericExports = Object.fromEntries(
    Object.entries(Balance).filter(([, value]) => typeof value === 'number'),
  );
  return {
    numbers: numericExports,
    rarityWeightTotal: RARITIES.reduce((sum, r) => sum + r.weight, 0),
    xpForLevel: LEVELS.map((level) => Balance.xpForLevel(level)),
    totalXpForLevel: LEVELS.map((level) => Balance.totalXpForLevel(level)),
    talentPointsEarnedByLevel: LEVELS.map((level) => Balance.talentPointsEarnedByLevel(level)),
    achievementCoinReward: Array.from({ length: 13 }, (_, rank) =>
      Balance.achievementCoinReward(rank),
    ),
    runs: RUN_SAMPLES.map((runs) => ({
      runs,
      xp: Balance.xpForRuns(runs),
      coins: Balance.coinsForRuns(runs),
      score: Balance.scoreForRuns(runs),
      balancedCoinCost: Balance.balancedCoinCost(runs * 100),
    })),
    runBonusRarityTiers: Balance.RUN_BONUS_RARITY_TIERS,
    runBonusSeriesTiers: Balance.RUN_BONUS_SERIES_TIERS,
    runBonusCollectionTiers: Balance.RUN_BONUS_COLLECTION_TIERS,
    runBonusCompletion: Balance.RUN_BONUS_COMPLETION,
    snapshot: Balance.BALANCE_SNAPSHOT,
  };
}

function gameConfigFixture() {
  return Object.fromEntries(
    Object.entries(GameConfig).filter(([, value]) => typeof value === 'number'),
  );
}

function raritiesFixture() {
  return {
    all: RARITIES.map((r) => ({ ...r, warning: hasRareSpawnWarning(r.id) })),
    rolls: SEED_CASES.map(({ label, seeds }) => {
      const rng = new RandomDataGenerator(seeds) as unknown as Phaser.Math.RandomDataGenerator;
      return { label, seeds, ids: repeat(ROLL_COUNT, () => rollRarity(rng).id) };
    }),
  };
}

function worldsFixture() {
  return {
    all: WORLDS.map((w) => ({
      id: w.id,
      name: w.name,
      unlockLevel: w.unlockLevel,
      modifier: w.modifier,
      obstacleMode: w.obstacleMode,
      difficultyScale: w.difficultyScale,
      scoreMultiplier: w.scoreMultiplier,
      xpMultiplier: w.xpMultiplier,
      lootPromotion: w.lootPromotion,
      totalLootPromotion: worldLootPromotion(w),
    })),
    unknownFallback: getWorld('gibt-es-nicht').id,
    unlockedByLevel: LEVELS.map((level) => unlockedWorlds(level).map((w) => w.id)),
  };
}

const TALENT_CASES: readonly TalentRanks[] = [
  {},
  { reach: 1, swiftness: 2, magnetism: 3 },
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
    shield: 3,
    luck: 5,
  },
  { reach: 99, luck: -3, focus: 2.7, magnetism: 4 },
  { endurance: 3, resonance: 1, shield: 2, prospector: 3, insight: 4 },
];

function talentsFixture() {
  return {
    all: TALENTS,
    stats: TALENT_CASES.map((ranks) => ({ ranks, stats: resolveStats(ranks) })),
  };
}

function endlessFixture() {
  const rounds = Array.from({ length: 31 }, (_, i) => i);
  return {
    rounds: rounds.map((round) => ({
      round,
      difficultyScale: Endless.endlessDifficultyScale(round),
      gate: Endless.endlessGate(round),
      totalGate: Endless.endlessTotalGate(round),
      worldId: Endless.endlessWorld(round).id,
      rewards: Endless.endlessRewards(round),
      seriesGraceScale: Endless.endlessSeriesGraceScale(round),
      lifetimeScale: Endless.endlessLifetimeScale(round),
    })),
    talentChoices: TALENT_CASES.map((ranks) => ({
      ranks,
      choices: Endless.endlessTalentChoices(ranks),
    })),
  };
}

function baseRun(overrides: Partial<RunStats>): RunStats {
  return {
    worldId: 'silberhain',
    score: 0,
    bestCombo: 0,
    bestMultiplier: 1,
    collected: { poor: 0, common: 0, uncommon: 0, rare: 0, epic: 0, legendary: 0 },
    totalCollected: 0,
    missed: 0,
    xpGained: 0,
    ...overrides,
  };
}

const RUN_CASES: readonly RunStats[] = [
  baseRun({}),
  baseRun({
    score: 16_500,
    bestCombo: 30,
    totalCollected: 160,
    collected: { poor: 50, common: 40, uncommon: 30, rare: 25, epic: 10, legendary: 5 },
  }),
  baseRun({
    worldId: 'horizonttor',
    score: 45_000,
    bonus: { entries: [], score: 6_000, xp: 100, capped: false },
    totalCollected: 120,
  }),
  baseRun({
    worldId: 'horizonttor',
    score: 41_000,
    bonus: { entries: [], score: 0, xp: 0, capped: false },
  }),
  baseRun({
    worldId: '__LEERENBLÜTE__',
    score: 21_000,
    collected: { poor: 0, common: 0, uncommon: 0, rare: 0, epic: 2, legendary: 1 },
  }),
  baseRun({ worldId: 'frostzinne', score: 18_000, bestCombo: 16, endlessRound: 3 }),
  baseRun({ worldId: 'kristallbruch', score: 13_000, totalCollected: 155 }),
];

function worldStarsFixture() {
  return {
    all: WorldStars.WORLD_STARS,
    achievementIds: WorldStars.WORLD_STARS.flatMap((def) =>
      [1, 2, 3].map((star) => WorldStars.worldStarAchievementId(def, star)),
    ),
    parse: [
      'star_eisring_2',
      'star_eisring_4',
      'star_unbekannt_1',
      'star_Eisring_1',
      'combo_10',
      'star__1',
    ].map((id) => {
      const parsed = WorldStars.parseWorldStarAchievementId(id);
      return { id, worldId: parsed?.def.worldId ?? null, star: parsed?.star ?? null };
    }),
    labels: [-1, 0, 1, 2, 3, 4].map((count) => ({
      count,
      label: WorldStars.worldStarLabel(count),
    })),
    runs: RUN_CASES.map((run) => ({
      run,
      goalValues: Object.fromEntries(
        (['collected', 'rarePlus', 'epicPlus', 'combo', 'score'] as const).map((metric) => [
          metric,
          WorldStars.worldGoalValue(metric, run),
        ]),
      ),
      earned: WorldStars.WORLD_STARS.flatMap((def) =>
        [1, 2, 3]
          .filter((star) => WorldStars.earnsWorldStar(def, star, run))
          .map((star) => WorldStars.worldStarAchievementId(def, star)),
      ),
    })),
    counts: [
      { unlocked: ['star_eisring_1', 'star_eisring_3', 'star_glutnebel_2'], worldId: 'frostzinne' },
      { unlocked: ['star_eisring_1'], worldId: 'silberhain' },
      { unlocked: [], worldId: 'gibt-es-nicht' },
    ].map((entry) => ({
      ...entry,
      count: WorldStars.worldStarCount(entry.unlocked, entry.worldId),
    })),
  };
}

function saveCase(mutate: (save: SaveData) => void): SaveData {
  const save = createDefaultSave();
  mutate(save);
  return save;
}

function achievementsFixture() {
  const saves: SaveData[] = [
    createDefaultSave(),
    saveCase((s) => {
      s.totalRuns = 12;
      s.bestCombo = 26;
      s.bestScore = 6_000;
      s.level = 20;
      s.collected = { poor: 300, common: 200, uncommon: 100, rare: 60, epic: 12, legendary: 3 };
      s.totalPlayTimeMs = 3_600_000;
      s.talents = { reach: 5, swiftness: 5, luck: 5 };
      s.totalDailyRuns = 7;
      s.bestScoreRecordedAt = '2026-12-01T10:00:00.000Z';
      s.cloudId = 'b3c1d9a0-0000-4000-8000-000000000000';
    }),
    saveCase((s) => {
      s.totalRuns = 600;
      s.bestCombo = 120;
      s.bestScore = 40_000;
      s.level = 100;
      s.collected = {
        poor: 20_000,
        common: 15_000,
        uncommon: 10_000,
        rare: 4_000,
        epic: 900,
        legendary: 120,
      };
      s.totalPlayTimeMs = 36_000_000.5;
      s.talents = {
        reach: 5,
        swiftness: 5,
        magnetism: 4,
        endurance: 4,
        focus: 4,
        prospector: 3,
        insight: 5,
      };
      s.totalDailyRuns = 31;
      s.lastPurchasedCosmetic = { category: 'auras', id: 'comet' };
      s.effectsQuality = 'full';
    }),
  ];
  return {
    all: ACHIEVEMENTS.map(({ id, name, description, rank, coinReward }) => ({
      id,
      name,
      description,
      rank,
      coinReward,
    })),
    checks: saves.flatMap((save) =>
      RUN_CASES.map((run) => ({
        save,
        run,
        unlocked: ACHIEVEMENTS.filter((a) => a.check(save, run)).map((a) => a.id),
      })),
    ),
  };
}

function challengeFixture() {
  return {
    numbers: Object.fromEntries(
      Object.entries(Challenge).filter(([, value]) => typeof value === 'number'),
    ),
    labels: [0, 1, 2, 3, 4, 7].map((index) => Challenge.challengePlayerLabel(index)),
    botRatios: Challenge.CHALLENGE_BOT_DIFFICULTY_RATIOS,
  };
}

function write(name: string, data: unknown): void {
  mkdirSync(OUT_DIR, { recursive: true });
  writeFileSync(join(OUT_DIR, name), `${JSON.stringify(data, null, 1)}\n`);
}

test('schreibt die Swift-Referenzdaten', () => {
  write('rng.json', rngFixture());
  write('config.json', {
    balance: balanceFixture(),
    gameConfig: gameConfigFixture(),
    rarities: raritiesFixture(),
    worlds: worldsFixture(),
    talents: talentsFixture(),
    endless: endlessFixture(),
    worldStars: worldStarsFixture(),
    achievements: achievementsFixture(),
    challenge: challengeFixture(),
  });
  expect(true).toBe(true);
});
