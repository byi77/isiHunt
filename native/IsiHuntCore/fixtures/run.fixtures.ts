/**
 * Referenzdaten fuer ScoreSystem, SpawnSystem und RunBonusSystem (ADR-0043).
 *
 * Die Zahlen stammen aus den echten TypeScript-Systemen. `SpawnSystem`
 * importiert `phaser`, das ausserhalb des Browsers nicht startet (Canvas-
 * Erkennung); deshalb liefert der Mock genau die drei Teile, die das System
 * benutzt - aber aus der echten Phaser-Quelle, nicht nachgebaut. Insbesondere
 * `Linear` ist hier Phasers Rechnung, nicht die vereinfachte aus
 * `SpawnSystem.test.ts`.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { expect, test, vi } from 'vitest';

vi.mock('phaser', async () => {
  const { createRequire } = await import('node:module');
  const require = createRequire(import.meta.url);
  const src = '../../../node_modules/phaser/src';
  return {
    default: {
      Math: {
        RandomDataGenerator: require(`${src}/math/random-data-generator/RandomDataGenerator.js`),
        Clamp: require(`${src}/math/Clamp.js`),
        Linear: require(`${src}/math/Linear.js`),
      },
      Geom: { Rectangle: require(`${src}/geom/rectangle/Rectangle.js`) },
    },
  };
});

import Phaser from 'phaser';

import { RARITIES } from '@/config/rarities';
import type { RarityId } from '@/config/rarities';
import { resolveStats } from '@/config/talents';
import { WORLDS } from '@/config/worlds';
import { COMBO_GRACE_MS, SERIES_TRAIL_TIERS } from '@/config/GameConfig';
import { calculateRunBonus } from '@/systems/RunBonusSystem';
import {
  agilityForSeries,
  multiplierForCombo,
  multiplierForComboWithTalent,
  ScoreSystem,
  seriesDisplayValue,
  trailTierForSeries,
} from '@/systems/ScoreSystem';
import {
  phase5LifetimeScale,
  phase5ObstacleChance,
  SpawnSystem,
  type ObstacleMode,
  type WorldModifier,
} from '@/systems/SpawnSystem';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');

const Rng = Phaser.Math.RandomDataGenerator;
const rarityById = (id: string) => RARITIES.find((r) => r.id === id)!;
const RARITY_IDS = RARITIES.map((r) => r.id);

// ---------------------------------------------------------------- Score

type ScoreOp = { op: 'collect'; rarity: RarityId } | { op: 'update'; dt: number } | { op: 'miss' };

interface ScoreParams {
  comboGraceMs: number;
  scoreMultiplier: number;
  xpMultiplier: number;
  seriesMultiplierBonus: number;
  critChance: number;
  rescueUsed: boolean;
  initialCombo: number;
  shieldMs: number;
  initialHoldProgress: number;
  rolls: number[];
}

const DT_CHOICES = [16, 33, 100, 450, 800, 899, 900, 901, 1000, 1800, 2500];

/** Skript aus einem seedbaren Generator: so ist es reproduzierbar und trotzdem vielfaeltig. */
function scoreScript(seed: string, length: number, coloredBias: number): ScoreOp[] {
  const rng = new Rng([seed]);
  const ops: ScoreOp[] = [];
  for (let i = 0; i < length; i++) {
    const r = rng.frac();
    if (r < 0.55) {
      const colored = rng.frac() < coloredBias;
      const index = colored ? rng.integerInRange(2, 5) : rng.integerInRange(0, 1);
      ops.push({ op: 'collect', rarity: RARITY_IDS[index]! });
    } else if (r < 0.93) {
      ops.push({ op: 'update', dt: rng.pick(DT_CHOICES) });
    } else {
      ops.push({ op: 'miss' });
    }
  }
  return ops;
}

function runScore(params: ScoreParams, script: ScoreOp[]) {
  let rollIndex = 0;
  const roll = () => params.rolls[rollIndex++ % params.rolls.length]!;
  const system = new ScoreSystem(
    params.comboGraceMs,
    params.scoreMultiplier,
    params.xpMultiplier,
    params.seriesMultiplierBonus,
    params.critChance,
    roll,
    params.rescueUsed,
    params.initialCombo,
    params.shieldMs,
    params.initialHoldProgress,
  );
  const steps = script.map((step) => {
    let result: unknown = null;
    if (step.op === 'collect') result = system.registerCollect(rarityById(step.rarity));
    else if (step.op === 'update') result = system.update(step.dt);
    else system.registerMiss();
    return {
      result,
      score: system.currentScore,
      combo: system.currentCombo,
      hold: system.currentHoldProgress,
      multiplier: system.currentMultiplier,
      timerRatio: system.comboTimerRatio,
      shieldRatio: system.shieldRatio,
      rescueReady: system.rescueReady,
    };
  });
  return { params, script, steps, stats: system.toRunStats('meadow') };
}

function scoreCases() {
  const base: ScoreParams = {
    comboGraceMs: COMBO_GRACE_MS,
    scoreMultiplier: 1,
    xpMultiplier: 1,
    seriesMultiplierBonus: 0,
    critChance: 0,
    rescueUsed: false,
    initialCombo: 0,
    shieldMs: 0,
    initialHoldProgress: 0,
    rolls: [0.5],
  };
  const highest = WORLDS[WORLDS.length - 1]!;
  const talent = resolveStats({ fortune: 5, insight: 5, resonance: 5, focus: 5, luck: 5 });
  const talentParams: ScoreParams = {
    ...base,
    comboGraceMs: talent.comboGraceMs,
    scoreMultiplier: talent.scoreMultiplier * highest.scoreMultiplier,
    xpMultiplier: talent.xpMultiplier * highest.xpMultiplier,
    seriesMultiplierBonus: talent.seriesMultiplierBonus,
    critChance: talent.critChance,
    rolls: [0.01, 0.9, 0.04, 0.5, 0.123, 0.0, 0.999, 0.07, 0.2],
  };
  const baseCrit = resolveStats({}).critChance;
  return [
    // Ohne Zufall, hohe Farbquote: Serien bis in den Bereich der Rettung.
    { label: 'plain-colored', ...runScore(base, scoreScript('plain-1', 400, 0.9)) },
    { label: 'plain-mixed', ...runScore(base, scoreScript('plain-2', 400, 0.5)) },
    { label: 'plain-white', ...runScore(base, scoreScript('plain-3', 400, 0.1)) },
    // Krumme Produkte: Talent x Welt, Resonanz, Fokus, Gluecktreffer mit festem Wuerfel.
    { label: 'talent-colored', ...runScore(talentParams, scoreScript('talent-1', 400, 0.9)) },
    { label: 'talent-mixed', ...runScore(talentParams, scoreScript('talent-2', 400, 0.6)) },
    {
      label: 'base-crit',
      ...runScore(
        { ...base, critChance: baseCrit, rolls: [0.0, 0.2, 0.9, 0.05, 0.6] },
        scoreScript('crit-1', 300, 0.8),
      ),
    },
    // Endlos-Vorrunde: mitgenommene Serie mit Schutz und Teilstufe.
    {
      label: 'endless-shield',
      ...runScore(
        { ...base, initialCombo: 8, shieldMs: 3000, initialHoldProgress: 3 },
        scoreScript('endless-1', 300, 0.8),
      ),
    },
    {
      label: 'endless-rescue-used',
      ...runScore(
        { ...base, initialCombo: 12, rescueUsed: true },
        scoreScript('endless-2', 300, 0.8),
      ),
    },
    // Gezielte Rettung: sechs Farbige, Ablauf (Rettung), noch einmal Ablauf (Riss).
    {
      label: 'rescue-scripted',
      ...runScore(base, [
        ...(['rare', 'epic', 'uncommon', 'rare', 'legendary', 'rare'] as RarityId[]).map(
          (rarity) => ({ op: 'collect', rarity }) as ScoreOp,
        ),
        { op: 'update', dt: 899 },
        { op: 'update', dt: 1 },
        { op: 'update', dt: 1799 },
        { op: 'update', dt: 1 },
        { op: 'collect', rarity: 'poor' },
        { op: 'update', dt: 900 },
      ]),
    },
    // Weisse Teilstufen bis zum Uebertrag.
    {
      label: 'hold-steps',
      ...runScore(base, [
        { op: 'collect', rarity: 'rare' },
        ...Array.from({ length: 12 }, (_, i) => ({
          op: 'collect',
          rarity: i % 2 === 0 ? 'poor' : 'common',
        })),
        { op: 'update', dt: 901 },
      ] as ScoreOp[]),
    },
  ];
}

function scoreTables() {
  const bonuses = [0, 0.15, 0.3, 0.25];
  const combos = Array.from({ length: 121 }, (_, i) => i);
  return {
    combos,
    bonuses,
    multiplierForCombo: combos.map((c) => multiplierForCombo(c)),
    multiplierWithTalent: bonuses.map((b) => combos.map((c) => multiplierForComboWithTalent(c, b))),
    agility: combos.map((c) => agilityForSeries(c)),
    // Serie 0..120 deckt jede Schwelle und die Strecke jenseits der letzten ab.
    trailTiers: SERIES_TRAIL_TIERS,
    trailTierForSeries: combos.map((c) => trailTierForSeries(c)),
    display: [0, 1, 7, 20].flatMap((combo) =>
      [0, 1, 2, 3, 4].map((hold) => ({ combo, hold, value: seriesDisplayValue(combo, hold) })),
    ),
  };
}

// ---------------------------------------------------------------- Spawn

interface SpawnCase {
  label: string;
  seeds: string[];
  modifier: WorldModifier;
  obstacleMode: ObstacleMode;
  difficultyScale: number;
  synchronizedPositions: boolean;
  promotion: number;
  bounds: { x: number; y: number; width: number; height: number };
  deltas: number[];
}

const PLAYFIELD = { x: 60, y: 170, width: 600, height: 990 };
// Gebrochene Werte, damit Mittelpunkt und Kandidatenziehung nicht nur ganze Zahlen sehen.
const ODD_FIELD = { x: 10.5, y: 20.25, width: 333.3, height: 777.7 };

const FPS_60 = [1000 / 60];
const JITTERY = [16, 17, 16, 33.3, 8.33, 50, 16.7];

function runSpawn(c: SpawnCase) {
  const rng = new Rng(c.seeds);
  const bounds = new Phaser.Geom.Rectangle(c.bounds.x, c.bounds.y, c.bounds.width, c.bounds.height);
  const system = new SpawnSystem(
    rng,
    bounds,
    c.modifier,
    c.obstacleMode,
    c.difficultyScale,
    c.synchronizedPositions,
    c.promotion,
  );
  const total = 90_000;
  let elapsed = 0;
  let frame = 0;
  const spawns: unknown[] = [];
  while (elapsed < total) {
    const dt = c.deltas[frame % c.deltas.length]!;
    elapsed += dt;
    // Ganzzahlige Eingaben aus dem Bildzaehler: Swift darf hier keine
    // trigonometrischen Naeherungen anders rechnen als V8.
    const playerX = 60 + ((frame * 37) % 600);
    const playerY = 170 + ((frame * 53) % 990);
    const activeCount = (frame * 7) % 17;
    const request = system.update(dt, elapsed / total, activeCount, playerX, playerY);
    if (request) spawns.push({ frame, request: serializeRequest(request) });
    frame += 1;
  }
  // forceSpawn nach dem Lauf: braucht den Verbrauch bis hierher exakt gleich.
  const forced = RARITIES.map((r) => serializeRequest(system.forceSpawn(r, 100, 200)));
  system.reset();
  const afterReset = system.update(1, 0, 0, 360, 665);
  return {
    ...c,
    frames: frame,
    spawns,
    forced,
    afterReset: afterReset ? serializeRequest(afterReset) : null,
    finalState: rng.state(),
  };
}

function serializeRequest(r: ReturnType<SpawnSystem['forceSpawn']>) {
  return {
    x: r.x,
    y: r.y,
    kind: r.kind,
    rarity: r.rarity.id,
    lifetimeScale: r.lifetimeScale ?? null,
    driftMultiplier: r.driftMultiplier ?? null,
    blinking: r.blinking ?? null,
    obstacleMode: r.obstacleMode ?? null,
    driftAngle: r.driftAngle,
  };
}

function spawnCases() {
  const cases: SpawnCase[] = [];
  for (const world of WORLDS) {
    for (const [i, seeds] of [['spawn-a'], ['K7QX-2Z9P']].entries()) {
      cases.push({
        label: `${world.id}-solo-${i}`,
        seeds,
        modifier: world.modifier,
        obstacleMode: world.obstacleMode,
        difficultyScale: world.difficultyScale,
        synchronizedPositions: false,
        promotion: i === 0 ? 0 : 0.09,
        bounds: PLAYFIELD,
        deltas: i === 0 ? FPS_60 : JITTERY,
      });
    }
  }
  for (const [i, world] of [WORLDS[0]!, WORLDS[WORLDS.length - 1]!].entries()) {
    cases.push({
      label: `${world.id}-duel-${i}`,
      seeds: [`duel-${i}`],
      modifier: world.modifier,
      obstacleMode: world.obstacleMode,
      difficultyScale: world.difficultyScale,
      synchronizedPositions: true,
      promotion: 0.03 + world.lootPromotion,
      bounds: PLAYFIELD,
      deltas: JITTERY,
    });
  }
  // Alle Modifikatoren auch ausserhalb ihrer Welt, mit krummem Feld und
  // starker Beute-Foerderung (Stufen bis Legendary).
  for (const modifier of ['none', 'inertia', 'short_lived', 'blink', 'rare_bonus'] as const) {
    cases.push({
      label: `modifier-${modifier}`,
      seeds: ['modifiers', modifier],
      modifier,
      obstacleMode: 'penalty',
      difficultyScale: 1.35,
      synchronizedPositions: false,
      promotion: 0.5,
      bounds: ODD_FIELD,
      deltas: [20, 12.5, 7],
    });
  }
  cases.push({
    label: 'brake-high-difficulty',
    seeds: ['brake'],
    modifier: 'none',
    obstacleMode: 'brake',
    difficultyScale: 3,
    synchronizedPositions: false,
    promotion: 1.5,
    bounds: ODD_FIELD,
    deltas: JITTERY,
  });
  return cases.map(runSpawn);
}

function spawnTables() {
  const modes: ObstacleMode[] = ['none', 'brake', 'penalty'];
  const scales = [1, 1.1, 1.25, 1.4, 2, 5];
  const progress = [-1, 0, 0.25, 0.5, 0.999, 1, 2];
  return {
    obstacle: modes.flatMap((mode) =>
      scales.flatMap((scale) =>
        progress.map((p) => ({
          mode,
          scale,
          progress: p,
          value: phase5ObstacleChance(mode, scale, p),
        })),
      ),
    ),
    lifetime: scales.map((scale) => ({ scale, value: phase5LifetimeScale(scale) })),
  };
}

// ------------------------------------------------------------- RunBonus

function runBonusCases() {
  const rng = new Rng(['run-bonus']);
  const counts = (max: number) => rng.integerInRange(0, max);
  const cases: { collected: Record<string, number>; bestCombo: number }[] = [
    {
      collected: { poor: 0, common: 0, uncommon: 0, rare: 0, epic: 0, legendary: 0 },
      bestCombo: 0,
    },
    {
      collected: { poor: 76, common: 42, uncommon: 49, rare: 18, epic: 19, legendary: 3 },
      bestCombo: 69,
    },
    {
      collected: { poor: 200, common: 0, uncommon: 0, rare: 99, epic: 99, legendary: 99 },
      bestCombo: 400,
    },
    {
      collected: { poor: 45, common: 37, uncommon: 0, rare: 19, epic: 9, legendary: 3 },
      bestCombo: 20,
    },
    {
      collected: { poor: 0, common: 0, uncommon: 0, rare: 32, epic: 18, legendary: 8 },
      bestCombo: 16,
    },
    {
      collected: { poor: 1, common: 0, uncommon: 0, rare: 0, epic: 0, legendary: 0 },
      bestCombo: 0,
    },
  ];
  for (let i = 0; i < 250; i++) {
    cases.push({
      collected: {
        poor: counts(120),
        common: counts(90),
        uncommon: counts(80),
        rare: counts(40),
        epic: counts(25),
        legendary: counts(12),
      },
      bestCombo: counts(90),
    });
  }
  // Jede Schwelle genau auf, ueber und unter der Kante.
  for (const id of ['rare', 'epic', 'legendary']) {
    for (let count = 0; count <= 40; count++) {
      cases.push({
        collected: { poor: 0, common: 0, uncommon: 0, rare: 0, epic: 0, legendary: 0, [id]: count },
        bestCombo: 0,
      });
    }
  }
  for (let combo = 0; combo <= 90; combo++) {
    cases.push({
      collected: { poor: 0, common: 0, uncommon: 0, rare: 0, epic: 0, legendary: 0 },
      bestCombo: combo,
    });
  }
  for (let total = 0; total <= 160; total += 2) {
    cases.push({
      collected: { poor: total, common: 0, uncommon: 0, rare: 0, epic: 0, legendary: 0 },
      bestCombo: 0,
    });
  }
  return cases.map((c) => ({
    ...c,
    result: calculateRunBonus(c as Parameters<typeof calculateRunBonus>[0]),
  }));
}

test('schreibt die Referenzdaten fuer Score-, Spawn- und RunBonusSystem', () => {
  const fixture = {
    generatedBy: 'native/IsiHuntCore/fixtures/run.fixtures.ts',
    score: { cases: scoreCases(), tables: scoreTables() },
    spawn: { cases: spawnCases(), tables: spawnTables() },
    runBonus: { cases: runBonusCases() },
  };

  // Ein Fixture ohne Inhalt bewiese nichts - die Faelle muessen die Regeln
  // wirklich beruehren.
  const allSteps = fixture.score.cases.flatMap((c) => c.steps);
  expect(allSteps.some((s) => (s.result as { crit?: boolean } | null)?.crit === true)).toBe(true);
  expect(
    allSteps.some((s) => (s.result as { comboRevived?: boolean } | null)?.comboRevived === true),
  ).toBe(true);
  expect(
    allSteps.some((s) => (s.result as { comboReset?: boolean } | null)?.comboReset === true),
  ).toBe(true);
  expect(allSteps.some((s) => (s.result as { holdStep?: boolean } | null)?.holdStep === true)).toBe(
    true,
  );
  expect(fixture.spawn.cases.every((c) => c.spawns.length > 50)).toBe(true);
  const spawnKinds = new Set(
    fixture.spawn.cases.flatMap((c) =>
      c.spawns.map((s) => (s as { request: { kind: string } }).request.kind),
    ),
  );
  expect(spawnKinds).toEqual(new Set(['collectible', 'obstacle']));
  expect(fixture.runBonus.cases.some((c) => c.result.capped)).toBe(true);

  mkdirSync(OUT_DIR, { recursive: true });
  writeFileSync(join(OUT_DIR, 'run.json'), JSON.stringify(fixture));
});
