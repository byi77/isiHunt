/**
 * Referenzdaten fuer Spielstand, Duell und Kosmetik (ADR-0043, Phase 1).
 *
 * Wie `generate.fixtures.ts` laeuft hier der ECHTE TypeScript-Code: Vitest
 * ruft `SaveSystem`, `ChallengeSystem` und `CosmeticCollectionSystem` auf,
 * Swift muss dieselben Ausgaben liefern. Geschrieben wird `save.json`.
 *
 * **Sonderwerte.** JSON kennt weder NaN noch Infinity noch `undefined`, die
 * Fuzz-Tests des Web-Spiels fuettern `reconcile()` aber genau damit. Solche
 * Werte stehen hier als Marken: `{"$num": "NaN" | "Infinity" | "-Infinity"}`
 * und `{"$undefined": true}`; der Swift-Test stellt sie wieder her.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { beforeEach, expect, test, vi } from 'vitest';

import { CHALLENGE_BOT_DIFFICULTY_RATIOS } from '@/config/challenge';
import { MAX_LEVEL, SAVE_KEY, SAVE_VERSION } from '@/config/GameConfig';
import { RARITY_IDS } from '@/config/rarities';
import { sanitizePlayerName, isValidPlayerName } from '@/config/playerName';
import {
  auraLevelReached,
  getShipAura,
  getShipColor,
  getShipShape,
  shapesEarnedByLegacyLevel,
  shipAuraAssetId,
  shipAuraIndex,
  shipHullTint,
  shipTint,
  SHIP_AURAS,
  SHIP_COLORS,
  SHIP_SHAPES,
} from '@/config/shop';
import * as ChallengeSystem from '@/systems/ChallengeSystem';
import {
  cosmeticStatusText,
  getAllCosmeticCollectionSummaries,
  getShopCollectionSummaryText,
} from '@/systems/CosmeticCollectionSystem';
import * as SaveSystem from '@/systems/SaveSystem';
import { TALENTS } from '@/config/talents';
import type { TalentRanks } from '@/config/talents';
import {
  changeTalentRank,
  normalizeTalentRanks,
  talentPointsSpent,
} from '@/systems/TalentAllocationSystem';
import type { RunStats } from '@/types';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');

// --- Sonderwerte -------------------------------------------------------------

function tag(value: unknown): unknown {
  if (value === undefined) return { $undefined: true };
  if (typeof value === 'number' && !Number.isFinite(value)) {
    return { $num: Number.isNaN(value) ? 'NaN' : value > 0 ? 'Infinity' : '-Infinity' };
  }
  if (Array.isArray(value)) return value.map(tag);
  if (value && typeof value === 'object') {
    return Object.fromEntries(
      Object.entries(value as Record<string, unknown>)
        .filter(([, entry]) => entry !== undefined)
        .map(([key, entry]) => [key, tag(entry)]),
    );
  }
  return value;
}

// --- Eingaben fuer reconcile/migrate ----------------------------------------

const NAN = Number.NaN;
const INF = Number.POSITIVE_INFINITY;

/** Zugestaendnis: Zahlen oberhalb von 2^63 gibt es nur in JS, nicht in Swifts `Int`. */
const BIG = 4_000_000_000_000;

function populated(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    ...SaveSystem.createDefaultSave(),
    level: 17,
    xp: 321,
    talentPoints: 4,
    coins: 1234,
    talents: { reach: 3, swiftness: 2, luck: 5 },
    bestScore: 9876,
    bestScoreRecordedAt: '2026-08-17T10:20:30.456Z',
    bestCombo: 33,
    totalScore: 123456,
    totalRuns: 41,
    totalPlayTimeMs: 3_690_000.5,
    totalCoinsEarned: 4321,
    coinsSpent: 800,
    lastLoginBonusKey: '2026-08-17',
    lastDailyKey: '2026-08-16',
    dailyBestScore: 777,
    totalDailyRuns: 5,
    pendingDailyKey: '2026-08-16',
    pendingDailyEventId: 'evt-1',
    pendingDailyCoins: 40,
    pendingDailyScore: 777,
    collected: { poor: 10, common: 9, uncommon: 8, rare: 7, epic: 6, legendary: 5 },
    unlockedAchievements: ['first-run', 'collector'],
    lastWorldId: 'frostzinne',
    ownedShipShapes: ['arrow', 'delta', 'eagle'],
    ownedShipColors: ['world', 'gold'],
    ownedShipAuras: ['none', 'wingbeat'],
    shipShape: 'delta',
    shipColor: 'gold',
    shipAura: 'wingbeat',
    newCosmeticIds: ['shapes:eagle', 'auras:wingbeat'],
    lastPurchasedCosmetic: { category: 'auras', id: 'wingbeat' },
    soundEnabled: false,
    hapticsEnabled: false,
    showFrameRate: true,
    effectsQuality: 'reduced',
    effectsQualityAutoLowered: true,
    effectsDefaultRevision: 1,
    playerName: 'Alice',
    pendingPlayerName: 'Alicia',
    cloudId: '0b8e5d6a-1111-4222-8333-444455556666',
    cloudUpdatedAt: '2026-08-17T10:20:30.456Z',
    ...overrides,
  };
}

const NUMBER_FORMS: readonly unknown[] = [
  12,
  12.9,
  -3,
  0,
  '12',
  ' 7 ',
  '',
  '0x10',
  '0b11',
  '0o17',
  '1e3',
  '5.',
  '.5',
  '+4',
  '-2',
  '1_000',
  'abc',
  '12px',
  'Infinity',
  '-Infinity',
  'NaN',
  ' 42 ',
  [],
  [5],
  [1, 2],
  [[]],
  [null],
  {},
  true,
  false,
  null,
  undefined,
  NAN,
  INF,
  -INF,
  BIG,
];

const RECONCILE_INPUTS: readonly { label: string; input: unknown }[] = [
  { label: 'leeres Objekt', input: {} },
  { label: 'null', input: null },
  { label: 'Zahl', input: 5 },
  { label: 'Text', input: 'save' },
  { label: 'Liste', input: [] },
  { label: 'aktuelle Fassung, vollbesetzt', input: populated() },
  { label: 'nur version 9', input: { version: SAVE_VERSION } },
  { label: 'Zukunftsversion', input: { version: SAVE_VERSION + 3, level: 12, xp: 50, coins: 10 } },
  {
    label: 'version als Text',
    input: { version: '3', level: 12, xp: 50, coins: 10, talentPoints: 2 },
  },
  { label: 'version Kommazahl', input: { version: 8.7, level: 30, coins: 5000, totalRuns: 80 } },
  { label: 'version NaN', input: { version: NAN, level: 12, xp: 50, talentPoints: 2 } },
  { label: 'version negativ', input: { version: -5, level: 6, xp: 10, talentPoints: 1 } },
  { label: 'Stand ohne version', input: { level: 5, xp: 0, coins: 0, talentPoints: 3 } },
  { label: 'v1', input: { version: 1, level: 20, xp: 1234, coins: 10, talentPoints: 6 } },
  { label: 'v2', input: { version: 2, level: 20, xp: 1234, coins: 10, talentPoints: 6 } },
  { label: 'v3', input: { version: 3, level: 12, xp: 100, coins: 500, talentPoints: 3 } },
  { label: 'v3 Level 5', input: { version: 3, level: 5, xp: 0, coins: 100, talentPoints: 2 } },
  { label: 'v4', input: { version: 4, level: 40, xp: 5000, coins: 77, talentPoints: 9 } },
  { label: 'v5', input: { version: 5, level: 40, xp: 5000, coins: 77, talentPoints: 9 } },
  { label: 'v6', input: { version: 6, level: 40, xp: 5000, coins: 77, talentPoints: 9 } },
  { label: 'v7', input: { version: 7, level: 40, xp: 5000, coins: 77, talentPoints: 9 } },
  {
    label: 'v8 (Wirtschaftsreset)',
    input: populated({ version: SAVE_VERSION - 1, level: 30, coins: 5000, totalRuns: 80 }),
  },
  {
    label: 'v1 mit Maximallevel',
    input: { version: 1, level: MAX_LEVEL, xp: 99, coins: 5, talentPoints: 2 },
  },
  {
    label: 'v6 mit Maximallevel',
    input: { version: 6, level: MAX_LEVEL, xp: 99, coins: 5, talentPoints: 2 },
  },
  { label: 'v9 mit Maximallevel und XP', input: { version: 9, level: MAX_LEVEL, xp: 99 } },
  { label: 'Level ueber Maximum', input: { version: 9, level: MAX_LEVEL + 50, xp: 7 } },
  { label: 'Level negativ', input: { version: 9, level: -4, xp: -9, coins: -1 } },
  { label: 'Level Kommazahl', input: { version: 9, level: 7.99, xp: 3.5, coins: 2.5 } },
  { label: 'Spielzeit fehlt', input: { version: 9, totalRuns: 7 } },
  { label: 'Spielzeit Kommazahl', input: { version: 9, totalRuns: 7, totalPlayTimeMs: 1234.5 } },
  {
    label: 'Talente gemischt',
    input: {
      version: 9,
      talents: {
        reach: 99,
        swiftness: -3,
        luck: 2.7,
        shield: '3',
        fortune: true,
        resonance: NAN,
        insight: INF,
        focus: 0,
        injected: 5,
      },
    },
  },
  { label: 'Talente kein Objekt', input: { version: 9, talents: [1, 2] } },
  {
    label: 'collected gemischt',
    input: {
      version: 9,
      collected: { poor: '4', common: -2, uncommon: 3.9, rare: NAN, epic: null, legendary: 'x' },
    },
  },
  { label: 'collected kein Objekt', input: { version: 9, collected: 'viel' } },
  {
    label: 'Besitzlisten mit Muell',
    input: {
      version: 9,
      ownedShipShapes: ['star', 7, null, 'star', 'eagle'],
      ownedShipColors: ['gold', {}, 'gold'],
      ownedShipAuras: [false, 'ember'],
      shipShape: 'eagle',
      shipColor: 'world',
      shipAura: 'ember',
    },
  },
  {
    label: 'Auswahl ohne Besitz',
    input: {
      version: 9,
      ownedShipShapes: ['star'],
      ownedShipColors: ['gold'],
      ownedShipAuras: ['ember'],
      shipShape: 'not-owned',
      shipColor: 'not-owned',
      shipAura: 'not-owned',
    },
  },
  {
    label: 'Besitzlisten kein Array',
    input: { version: 9, ownedShipShapes: 'star', ownedShipAuras: 5 },
  },
  {
    label: 'Kosmetikhinweise gueltig',
    input: {
      version: 9,
      newCosmeticIds: ['shapes:eagle', 'shapes:eagle', 3],
      lastPurchasedCosmetic: { category: 'colors', id: 'gold' },
    },
  },
  {
    label: 'Kosmetikhinweise ungueltig',
    input: {
      version: 9,
      newCosmeticIds: 'x',
      lastPurchasedCosmetic: { category: 'hats', id: 'gold' },
    },
  },
  {
    label: 'letzter Kauf ohne id',
    input: { version: 9, lastPurchasedCosmetic: { category: 'auras' } },
  },
  {
    label: 'Zeitstempel normalisiert',
    input: {
      version: 9,
      bestScoreRecordedAt: '2026-08-17T10:00:00+02:00',
      cloudUpdatedAt: '2026-08-17T10:00:00+02:00',
    },
  },
  {
    label: 'Zeitstempel nur Datum',
    input: { version: 9, bestScoreRecordedAt: '2026-08-17', cloudUpdatedAt: '2026-08-17' },
  },
  {
    label: 'Zeitstempel kaputt',
    input: { version: 9, bestScoreRecordedAt: 'gestern', cloudUpdatedAt: 12345 },
  },
  {
    label: 'Zeitstempel mit Millisekunden',
    input: {
      version: 9,
      bestScoreRecordedAt: '2026-08-17T10:00:00.5Z',
      cloudUpdatedAt: '2026-08-17T10:00:00.5Z',
    },
  },
  {
    label: 'Nullwerte erhalten',
    input: { version: 9, cloudId: null, lastDailyKey: null, pendingPlayerName: null },
  },
  {
    label: 'Textfelder',
    input: {
      version: 9,
      lastDailyKey: '2026-08-17',
      lastLoginBonusKey: 7,
      pendingDailyKey: 'k',
      pendingDailyEventId: 'e',
      lastWorldId: 5,
      cloudId: 'abc',
    },
  },
  {
    label: 'Namen bereinigt',
    input: { version: 9, playerName: 'max_12345', pendingPlayerName: 'alt!2' },
  },
  {
    label: 'Name nur Zahlen',
    input: { version: 9, playerName: '12345678', pendingPlayerName: '' },
  },
  { label: 'Name zu lang', input: { version: 9, playerName: 'abcdefghijklmnopqrstuvwxyz' } },
  { label: 'Name mit Umlauten', input: { version: 9, playerName: ' Ünï Tést99 ' } },
  { label: 'Name kein Text', input: { version: 9, playerName: 42, pendingPlayerName: 42 } },
  {
    label: 'Schalter',
    input: { version: 9, soundEnabled: 'nein', hapticsEnabled: 0, showFrameRate: true },
  },
  { label: 'Effekte voll ohne Revision', input: { version: 9, effectsQuality: 'full' } },
  {
    label: 'Effekte voll mit Revision',
    input: {
      version: 9,
      effectsQuality: 'full',
      effectsDefaultRevision: 1,
      effectsQualityAutoLowered: true,
    },
  },
  {
    label: 'Effekte voll alte Revision 0',
    input: {
      version: 9,
      effectsQuality: 'full',
      effectsDefaultRevision: 0,
      effectsQualityAutoLowered: true,
    },
  },
  {
    label: 'Effekte sparsam',
    input: { version: 9, effectsQuality: 'reduced', effectsQualityAutoLowered: true },
  },
  {
    label: 'Effekte unbekannt',
    input: { version: 9, effectsQuality: 'ultra', effectsDefaultRevision: '4' },
  },
  {
    label: 'Effekte Revision hoeher',
    input: { version: 9, effectsQuality: 'medium', effectsDefaultRevision: 7 },
  },
  {
    label: 'Effekte voll bei v8 (Reset behaelt Einstellung)',
    input: {
      version: SAVE_VERSION - 1,
      effectsQuality: 'full',
      effectsDefaultRevision: 1,
      playerName: 'Ben',
      soundEnabled: false,
      showFrameRate: true,
    },
  },
];

/** Jede Zahlenform in jedem Zahlenfeld - belegt `Number(value)` fuer alle Eingaben. */
const NUMBER_FIELDS = [
  'coins',
  'xp',
  'talentPoints',
  'bestScore',
  'totalRuns',
  'totalPlayTimeMs',
  'pendingDailyCoins',
];
const NUMBER_FORM_INPUTS = NUMBER_FIELDS.flatMap((field) =>
  NUMBER_FORMS.map((form, index) => ({
    label: `${field} #${index}`,
    input: { version: SAVE_VERSION, [field]: form },
  })),
);

function summary(save: { level: number; xp: number; coins: number; talentPoints: number }) {
  return { level: save.level, xp: save.xp, coins: save.coins, talentPoints: save.talentPoints };
}

/** Level-Rasterung je Fassung: belegt `pow`/`sqrt` der eingefrorenen Kurven. */
function migrationSweep() {
  const out: {
    version: number;
    level: number;
    xp: number;
    talentPoints: number;
    result: unknown;
  }[] = [];
  for (const version of [1, 2, 3, 4, 5, 6, 7]) {
    for (let level = 1; level <= MAX_LEVEL; level++) {
      for (const xp of [0, 311]) {
        const talentPoints = level % 7;
        out.push({
          version,
          level,
          xp,
          talentPoints,
          result: summary(
            SaveSystem.normalizeForComparison({ version, level, xp, coins: 25, talentPoints }),
          ),
        });
      }
    }
  }
  return out;
}

// --- Fuzz aus SaveSystem.fuzz.test.ts ---------------------------------------

function random(seed: number): () => number {
  let value = seed >>> 0;
  return () => {
    value = (value * 1_664_525 + 1_013_904_223) >>> 0;
    return value / 0x1_0000_0000;
  };
}

function malformedSave(seed: number): Record<string, unknown> {
  const next = random(seed);
  const weird = [undefined, null, '', 'NaN', Number.NaN, Number.POSITIVE_INFINITY, -42];
  const pick = () => weird[Math.floor(next() * weird.length)];
  return {
    version: pick(),
    level: next() > 0.5 ? Math.floor(next() * 1000) - 500 : pick(),
    xp: pick(),
    talentPoints: pick(),
    coins: pick(),
    bestScore: pick(),
    bestCombo: pick(),
    totalScore: pick(),
    totalRuns: pick(),
    totalPlayTimeMs: pick(),
    totalCoinsEarned: pick(),
    coinsSpent: pick(),
    dailyBestScore: pick(),
    totalDailyRuns: pick(),
    pendingDailyCoins: pick(),
    pendingDailyScore: pick(),
    collected: next() > 0.4 ? Object.fromEntries(RARITY_IDS.map((id) => [id, pick()])) : pick(),
    talents: next() > 0.4 ? { reach: pick(), magnetism: pick(), injected: pick() } : pick(),
    unlockedAchievements: next() > 0.4 ? ['first-run', 4, null, 'first-run'] : pick(),
    ownedShipShapes: next() > 0.4 ? ['arrow', 'star', 7, null] : pick(),
    ownedShipColors: next() > 0.4 ? ['world', 'gold', {}, 'gold'] : pick(),
    ownedShipAuras: next() > 0.4 ? ['none', 'ember', false, 'ember'] : pick(),
    shipShape: next() > 0.5 ? 'not-owned' : pick(),
    shipColor: next() > 0.5 ? 'not-owned' : pick(),
    shipAura: next() > 0.5 ? 'not-owned' : pick(),
    soundEnabled: pick(),
    playerName: pick(),
    cloudId: pick(),
  };
}

// --- load()/Persistenz und Abgleich mit dem echten Modul ---------------------

async function freshSaveSystem(): Promise<typeof SaveSystem> {
  window.localStorage.clear();
  vi.resetModules();
  return import('@/systems/SaveSystem');
}

function stored(key: string): unknown {
  const raw = window.localStorage.getItem(key);
  if (raw === null) return null;
  try {
    return JSON.parse(raw) as unknown;
  } catch {
    // Ein unlesbarer Stand bleibt unlesbar im Speicher stehen - `load()` ersetzt ihn nur im Cache.
    return { $raw: raw };
  }
}

const LOAD_CASES: readonly { label: string; stored: string | null }[] = [
  { label: 'leerer Speicher', stored: null },
  { label: 'aktuelle Fassung', stored: JSON.stringify(populated()) },
  {
    label: 'aktuelle Fassung, Schluessel fehlen',
    stored: JSON.stringify({ version: 9, level: 4 }),
  },
  {
    label: 'version 3',
    stored: JSON.stringify({ version: 3, level: 12, xp: 100, coins: 500, talentPoints: 3 }),
  },
  { label: 'ohne version', stored: JSON.stringify({ level: 5, xp: 0, coins: 0, talentPoints: 3 }) },
  {
    label: 'v8',
    stored: JSON.stringify({
      version: 8,
      level: 30,
      coins: 5000,
      totalRuns: 80,
      playerName: 'Testprofil',
    }),
  },
  {
    label: 'Namen bereinigen',
    stored: JSON.stringify({ version: 9, playerName: 'max_12345', pendingPlayerName: 'alt!2' }),
  },
  { label: 'kaputtes JSON', stored: '{kaputt' },
  { label: 'JSON null', stored: 'null' },
  { label: 'JSON Zahl 0', stored: '0' },
  { label: 'JSON Zahl 5', stored: '5' },
  { label: 'JSON Liste', stored: '[]' },
  { label: 'leerer Text', stored: '' },
];

async function loadCases() {
  const results: unknown[] = [];
  for (const entry of LOAD_CASES) {
    const system = await freshSaveSystem();
    if (entry.stored !== null) window.localStorage.setItem(SAVE_KEY, entry.stored);
    const loaded = system.load();
    results.push({
      label: entry.label,
      stored: entry.stored,
      loaded: tag(loaded),
      persisted: tag(stored(SAVE_KEY)),
      backup: tag(stored('isihunt.pre-v9-save-backup.v1')),
    });
  }
  return results;
}

const ADOPT_CASES: readonly {
  label: string;
  local: Record<string, unknown>;
  remote: Record<string, unknown>;
  resetDetected?: boolean;
  accessToken?: string;
  cloudUpdatedAt?: string | null;
  profile?: boolean;
}[] = [
  {
    label: 'Besitz vereinigt, Auswahl lokal',
    local: populated({
      ownedShipShapes: ['arrow', 'eagle'],
      shipShape: 'eagle',
      coinsSpent: 900,
      coins: 100,
    }),
    remote: {
      version: 9,
      level: 20,
      xp: 5,
      totalRuns: 50,
      coins: 1000,
      coinsSpent: 500,
      ownedShipShapes: ['arrow', 'delta'],
    },
  },
  {
    label: 'Auswahl vom Cloud-Stand, wenn bekannt und besessen',
    local: populated({ ownedShipShapes: ['arrow', 'delta'], shipShape: 'delta' }),
    remote: {
      version: 9,
      level: 20,
      totalRuns: 50,
      ownedShipShapes: ['arrow', 'delta', 'eagle'],
      shipShape: 'eagle',
      shipColor: 'world',
      shipAura: 'none',
    },
  },
  {
    label: 'Reset erkannt (Aufrufer)',
    local: populated({
      level: 1,
      xp: 0,
      totalRuns: 0,
      ownedShipShapes: ['arrow', 'eagle'],
      ownedShipAuras: ['none', 'wingbeat'],
    }),
    remote: { level: 1, xp: 0, totalRuns: 0, coins: 0, bestScore: 0 },
    resetDetected: true,
  },
  {
    label: 'ohne Reset behaelt Neuling den Kauf',
    local: populated({ level: 1, xp: 0, totalRuns: 0, ownedShipShapes: ['arrow', 'eagle'] }),
    remote: { level: 1, xp: 0, totalRuns: 0, coins: 0, bestScore: 0 },
  },
  {
    label: 'eigene Herleitung des Resets',
    local: populated({ level: 30, totalRuns: 40, ownedShipShapes: ['arrow', 'eagle'] }),
    remote: { level: 1, xp: 0, totalRuns: 0, coins: 0, bestScore: 0 },
  },
  {
    label: 'offener Name und Tagesbonus bleiben',
    local: populated({
      pendingPlayerName: 'Offline',
      playerName: 'Offline',
      pendingDailyKey: 'k',
      pendingDailyEventId: 'e',
      pendingDailyCoins: 9,
      pendingDailyScore: 8,
    }),
    remote: { version: 9, level: 8, playerName: 'CloudName', totalRuns: 3 },
  },
  {
    label: 'Zugriffstoken und Revision',
    local: populated({}),
    remote: { version: 9, level: 9, totalRuns: 4 },
    accessToken: 'a'.repeat(64),
    cloudUpdatedAt: '2026-08-17T10:00:00.000Z',
  },
  {
    label: 'kaputte Revision',
    local: populated({}),
    remote: { version: 9, level: 9, totalRuns: 4 },
    cloudUpdatedAt: 'gestern',
  },
  {
    label: 'alter Cloud-Stand wird migriert',
    local: populated({ coinsSpent: 0 }),
    remote: { version: 3, level: 12, xp: 100, coins: 500, talentPoints: 3, totalRuns: 6 },
  },
  {
    label: 'Auth-Profilstand behaelt lokale Cloud-ID',
    local: populated({}),
    remote: { version: 9, level: 11, totalRuns: 9, cloudId: 'fremd' },
    profile: true,
  },
];

async function adoptCases() {
  const results: unknown[] = [];
  for (const entry of ADOPT_CASES) {
    const system = await freshSaveSystem();
    window.localStorage.setItem(SAVE_KEY, JSON.stringify(entry.local));
    const result = entry.profile
      ? system.adoptProfileProgress(entry.remote)
      : system.adoptRemote(
          entry.remote,
          'cloud-1',
          entry.resetDetected ?? false,
          entry.accessToken,
          entry.cloudUpdatedAt,
        );
    results.push({
      label: entry.label,
      local: tag(entry.local),
      remote: tag(entry.remote),
      resetDetected: entry.resetDetected ?? false,
      accessToken: entry.accessToken ?? null,
      cloudUpdatedAt: entry.cloudUpdatedAt ?? null,
      profile: entry.profile ?? false,
      result: tag(result),
      token: system.getCloudAccessToken(),
    });
  }
  return results;
}

async function testProfileCases() {
  const system = await freshSaveSystem();
  system.update((d) => {
    d.level = 30;
    d.coins = 5000;
    d.totalRuns = 120;
    d.totalCoinsEarned = 7;
    d.pendingDailyKey = 'k';
    d.pendingDailyEventId = 'e';
    d.pendingDailyCoins = 5;
    d.pendingDailyScore = 6;
    d.cloudId = 'cloud-x';
    d.talents = { reach: 2 };
  });
  const before = structuredClone(system.load());
  const enabled = system.enableTestProfile();
  const active = system.isTestProfileActive();
  const restored = system.disableTestProfile();
  return {
    before: tag(before),
    enabled: tag(enabled),
    active,
    restored: tag(restored),
    activeAfter: system.isTestProfileActive(),
  };
}

// --- Duell --------------------------------------------------------------------

function run(overrides: Partial<RunStats>): RunStats {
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

const PLAYER_RUNS: readonly RunStats[] = [
  run({}),
  run({ score: 1, bestCombo: 1, totalCollected: 1 }),
  run({ score: 200, bestCombo: 10, totalCollected: 40 }),
  run({ score: 1000, bestCombo: 20, totalCollected: 80 }),
  run({ score: 16_500, bestCombo: 30, totalCollected: 160 }),
  run({ score: 123_456, bestCombo: 77, totalCollected: 999 }),
];

function botRoundCases() {
  const results: unknown[] = [];
  const nows = [0, 1_700_000_000_000, 1_786_000_000_123, 36 ** 8, 1];
  const randoms = [0, 0.000001, 0.25, 0.5, 0.123456789, 0.999999999, 1 / 3];
  let index = 0;
  for (const now of nows) {
    for (const rnd of randoms) {
      const difficulty = (['easy', 'normal', 'hard'] as const)[index % 3]!;
      index += 1;
      ChallengeSystem.clear();
      const nowSpy = vi.spyOn(Date, 'now').mockReturnValue(now);
      const randomSpy = vi.spyOn(Math, 'random').mockReturnValue(rnd);
      const state = ChallengeSystem.startBot('silberhain', difficulty);
      nowSpy.mockRestore();
      randomSpy.mockRestore();
      const seed = state.seed;
      const rounds = PLAYER_RUNS.map((player) => {
        ChallengeSystem.startBot('silberhain', difficulty);
        // Seed ueberschreiben, damit jeder Lauf dieselbe Ausgangslage hat.
        ChallengeSystem.getState()!.seed = seed;
        ChallengeSystem.submitRound(player);
        return {
          player: {
            score: player.score,
            bestCombo: player.bestCombo,
            totalCollected: player.totalCollected,
          },
          bot: ChallengeSystem.getState()!.rounds[1],
        };
      });
      results.push({ now, random: rnd, difficulty, seed, rounds });
    }
  }
  // Zusaetzlich feste Seeds mit Sonderzeichen, alle Schwierigkeiten.
  for (const seed of [
    '',
    'a',
    'seed-abc',
    'K7QX-2Z9P',
    'daily-2026-12-09-silberhain',
    'käse ★ \u{1F3AF}',
    'x'.repeat(200),
  ]) {
    for (const difficulty of Object.keys(CHALLENGE_BOT_DIFFICULTY_RATIOS) as (
      'easy' | 'normal' | 'hard'
    )[]) {
      const rounds = PLAYER_RUNS.map((player) => {
        ChallengeSystem.startBot('silberhain', difficulty);
        ChallengeSystem.getState()!.seed = seed;
        ChallengeSystem.submitRound(player);
        return {
          player: {
            score: player.score,
            bestCombo: player.bestCombo,
            totalCollected: player.totalCollected,
          },
          bot: ChallengeSystem.getState()!.rounds[1],
        };
      });
      results.push({ now: null, random: null, difficulty, seed, rounds });
    }
  }
  return results;
}

function localDate(y: number, m: number, d: number, h: number, mi: number): Date {
  return new Date(y, m - 1, d, h, mi, 0);
}

function dailyKeyCases() {
  const dates: [number, number, number, number, number][] = [
    [2026, 8, 17, 23, 59],
    [2026, 8, 17, 0, 1],
    [2026, 1, 1, 12, 0],
    [2026, 12, 31, 23, 30],
    [2024, 2, 29, 12, 0],
    [2026, 3, 9, 6, 5],
    [1999, 11, 30, 18, 0],
  ];
  const keys = [
    '2026-08-16',
    '2026-08-17',
    '2026-08-18',
    '2026-08-15',
    '2026-08-19',
    'kein-datum',
    '2026-02-30',
    '2026-13-01',
    '2026-00-10',
    '2026-8-17',
    '2026-08-1',
    '2026-08-17 ',
    ' 2026-08-17',
    '20260817',
    '2024-02-29',
    '2024-02-30',
    '2025-02-29',
    '2026-12-31',
    '2027-01-01',
    '2026-01-01',
    '2025-12-31',
    '2026-04-31',
    '2026-06-31',
    '٢٠٢٦-08-17',
    '',
  ];
  return {
    keys: dates.map(([y, m, d, h, mi]) => ({
      date: { y, m, d, h, mi },
      key: ChallengeSystem.dailyKeyForDate(localDate(y, m, d, h, mi)),
    })),
    windows: dates.flatMap(([y, m, d, h, mi]) =>
      keys.map((key) => ({
        now: { y, m, d, h, mi },
        key,
        within: ChallengeSystem.isDailyKeyWithinClientWindow(key, localDate(y, m, d, h, mi)),
      })),
    ),
  };
}

async function dailyRewardCases() {
  const results: unknown[] = [];
  for (const score of [0, 1, 99, 1_000, 1_499, 1_500, 3_000, 4_499, 6_000, 12_000, 1_000_000]) {
    const system = await freshSaveSystem();
    const daily = await import('@/systems/ChallengeSystem');
    daily.clear();
    for (const eventId of [null, 'event-1'] as const) {
      system.reset();
      daily.startDaily('silberhain');
      const reward = daily.completeDaily(run({ score }), eventId);
      const saved = system.load();
      results.push({
        score,
        eventId,
        reward,
        lastDailyKey: saved.lastDailyKey,
        dailyBestScore: saved.dailyBestScore,
        totalDailyRuns: saved.totalDailyRuns,
        pendingDailyKey: saved.pendingDailyKey,
        pendingDailyEventId: saved.pendingDailyEventId,
        pendingDailyCoins: saved.pendingDailyCoins,
        pendingDailyScore: saved.pendingDailyScore,
        dailyRewardCoins: daily.getState()?.dailyRewardCoins,
        dailyRewardXp: daily.getState()?.dailyRewardXp,
        tier: daily.getState()?.dailyPerformanceTier,
        coins: saved.coins,
        level: saved.level,
      });
    }
  }
  return results;
}

// --- Kosmetik ------------------------------------------------------------------

function cosmeticCases() {
  const cases: { label: string; save: unknown }[] = [];
  SaveSystem.reset();
  cases.push({ label: 'Standard', save: structuredClone(SaveSystem.load()) });
  SaveSystem.recordCosmeticPurchase('auras', 'prismasurge');
  SaveSystem.recordCosmeticPurchase('shapes', 'eagle');
  SaveSystem.recordCosmeticPurchase('shapes', 'eagle');
  cases.push({ label: 'zwei Kaeufe', save: structuredClone(SaveSystem.load()) });
  SaveSystem.markCosmeticsSeen('auras');
  cases.push({ label: 'Auren gesehen', save: structuredClone(SaveSystem.load()) });
  SaveSystem.markCosmeticsSeen('shapes');
  cases.push({ label: 'alles gesehen', save: structuredClone(SaveSystem.load()) });
  SaveSystem.update((d) => {
    d.ownedShipShapes = ['arrow', 'delta', 'cc0-3d-ship-1', 'ghost'];
    d.ownedShipColors = ['world', 'gold', 'platinum'];
    d.ownedShipAuras = ['none', 'heartbeat'];
    d.newCosmeticIds = ['shapes:ghost', 'shapes:delta', 'colors:gold', 'auras:heartbeat', 'hats:x'];
    d.lastPurchasedCosmetic = { category: 'colors', id: 'platinum' };
  });
  cases.push({ label: 'gemischt', save: structuredClone(SaveSystem.load()) });
  SaveSystem.update((d) => {
    d.lastPurchasedCosmetic = { category: 'shapes', id: 'unbekannt' };
    d.newCosmeticIds = undefined;
  });
  cases.push({
    label: 'letzter Kauf unbekannt, Hinweise fehlen',
    save: structuredClone(SaveSystem.load()),
  });

  return cases.map(({ label, save }) => {
    const typed = save as ReturnType<typeof SaveSystem.load>;
    const ids = [
      ...SHIP_SHAPES.map((s) => ['shapes', s.id] as const),
      ...SHIP_COLORS.map((c) => ['colors', c.id] as const),
      ...SHIP_AURAS.map((a) => ['auras', a.id] as const),
      ['shapes', 'nicht-da'] as const,
    ];
    return {
      label,
      save: tag(typed),
      summaries: getAllCosmeticCollectionSummaries(typed),
      text: getShopCollectionSummaryText(typed),
      statuses: ids.flatMap(([category, id]) =>
        [false, true].map((equipped) => ({
          category,
          id,
          equipped,
          text: cosmeticStatusText(typed, category, id, equipped),
        })),
      ),
    };
  });
}

function shopFixture() {
  const owned = ['none', 'wingbeat', 'prismasurge', 'spin'];
  return {
    shapes: SHIP_SHAPES.map((s) => ({
      id: s.id,
      name: s.name,
      cost: s.cost,
      skinIndex: s.skinIndex,
      assetId: s.assetId ?? null,
      threeDAssetId: s.threeDAssetId ?? null,
    })),
    colors: SHIP_COLORS.map((c) => ({ id: c.id, name: c.name, cost: c.cost, color: c.color })),
    // Namen der Auren fehlen mit Absicht: zwei stehen in TS als Mojibake.
    auras: SHIP_AURAS.map((a) => ({
      id: a.id,
      cost: a.cost,
      animIndex: a.animIndex,
      minLevel: a.minLevel,
      assetId: a.assetId ?? null,
    })),
    fallbacks: {
      shape: getShipShape('gibt-es-nicht').id,
      color: getShipColor('gibt-es-nicht').id,
      aura: getShipAura('gibt-es-nicht').id,
    },
    legacyShapes: Array.from({ length: 121 }, (_, level) => ({
      level,
      ids: shapesEarnedByLegacyLevel(level),
    })),
    auraLevels: SHIP_AURAS.flatMap((aura) =>
      [0, 1, 49, 50, 51].map((level) => ({
        id: aura.id,
        level,
        reached: auraLevelReached(aura, level),
      })),
    ),
    wear: ['none', 'wingbeat', 'prismasurge', 'gibt-es-nicht', 'spin'].map((shipAura) => ({
      shipAura,
      index: shipAuraIndex({ shipAura, ownedShipAuras: owned }),
      assetId: shipAuraAssetId({ shipAura, ownedShipAuras: owned }) ?? null,
    })),
    tints: ['world', 'gold', 'platinum', 'gibt-es-nicht'].flatMap((shipColor) =>
      [
        ['world', 'gold'],
        ['world', 'gold', 'platinum'],
      ].map((ownedShipColors) => ({
        shipColor,
        ownedShipColors,
        tint: shipTint({ shipColor, ownedShipColors }, 0x123456),
        hull: shipHullTint({ shipColor, ownedShipColors }),
      })),
    ),
  };
}

// --- Talentvergabe --------------------------------------------------------------

function talentAllocationFixture() {
  const rankSets: TalentRanks[] = [
    {},
    { reach: 3, fortune: 2 },
    { reach: 99, swiftness: -3, luck: 2.7, magnetism: Number.NaN, focus: Number.POSITIVE_INFINITY },
    { reach: 5, swiftness: 5, magnetism: 4, endurance: 4, focus: 4, prospector: 3, insight: 5 },
    { luck: 5, shield: 3, resonance: 3, fortune: 5 },
  ];
  const budgets: (number | undefined)[] = [undefined, 0, 1, 4, 10, 2.9, -3];
  return {
    normalize: rankSets.flatMap((ranks) =>
      budgets.map((budget) => ({
        ranks: tag(ranks),
        budget: budget ?? null,
        result: tag(
          budget === undefined ? normalizeTalentRanks(ranks) : normalizeTalentRanks(ranks, budget),
        ),
        spent: talentPointsSpent(ranks),
      })),
    ),
    change: rankSets.flatMap((ranks) =>
      TALENTS.flatMap((talent) =>
        ([-1, 1] as const).flatMap((delta) =>
          [undefined, 3, 10].map((budget) => ({
            ranks: tag(ranks),
            talent: talent.id,
            delta,
            budget: budget ?? null,
            result: tag(
              budget === undefined
                ? changeTalentRank(ranks, talent.id, delta)
                : changeTalentRank(ranks, talent.id, delta, budget),
            ),
          })),
        ),
      ),
    ),
  };
}

// --- Namen, Zahlen, Daten ------------------------------------------------------

const NAME_SAMPLES = [
  '',
  ' ',
  'alice',
  'Alice',
  'a1b2c3d4e5f6',
  '12345678',
  '1abc',
  'max_12345',
  'alt!2',
  'abcdefghijklmnopqrstuvwxyz',
  'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
  'Ünï Tést99',
  '\u{1F3AF}x',
  'x\u{1F3AF}y',
  'a b c',
  '9a9a9a9a9a9a9a9a9a9a',
  'ab12cd34ef56gh78',
  '0',
  'z',
  'Zoë',
];

function dateSamples() {
  const samples = [
    '2026-08-17',
    '2026-08',
    '2026',
    '2026-08-17T10:00:00Z',
    '2026-08-17T10:00:00.123Z',
    '2026-08-17T10:00:00.5Z',
    '2026-08-17T10:00:00.123456Z',
    '2026-08-17T10:00Z',
    '2026-08-17T10:00:00+02:00',
    '2026-08-17T10:00:00-05:30',
    '2026-08-17T24:00:00Z',
    '2026-08-17T24:00:01Z',
    '2026-08-17T25:00:00Z',
    '2026-08-17T10:60:00Z',
    '2026-02-30T00:00:00Z',
    '2026-02-28T00:00:00Z',
    '2024-02-29T12:00:00Z',
    '2026-13-01',
    '2026-00-01',
    '2026-08-32',
    '2026-08-00',
    '+002026-08-17T00:00:00Z',
    '-000001-01-01T00:00:00Z',
    '-000000-01-01T00:00:00Z',
    '+275760-09-13T00:00:00.000Z',
    '+275760-09-13T00:00:00.001Z',
    '-271821-04-20T00:00:00.000Z',
    '1970-01-01T00:00:00Z',
    '1969-12-31T23:59:59.999Z',
    '0001-01-01T00:00:00Z',
    '9999-12-31T23:59:59.999Z',
    '2026-08-17t10:00:00z',
    'gestern',
    '',
    '2026-8-17',
    '2026-08-17T10',
    '2026-08-17T10:00:00+0200',
    '2026-08-17T10:00:00 Z',
    ' 2026-08-17',
    '2026-08-17 ',
    '12345',
    '2026-08-17T10:00:00.Z',
  ];
  return samples.map((text) => {
    const ms = Date.parse(text);
    return {
      text,
      ms: Number.isFinite(ms) ? ms : null,
      iso: Number.isFinite(ms) ? new Date(ms).toISOString() : null,
    };
  });
}

// ------------------------------------------------------------------------------

beforeEach(() => {
  window.localStorage.clear();
  ChallengeSystem.clear();
});

test('schreibt die Referenzdaten fuer Spielstand, Duell und Kosmetik', async () => {
  const reconcile = [...RECONCILE_INPUTS, ...NUMBER_FORM_INPUTS].map(({ label, input }) => ({
    label,
    input: tag(input),
    output: tag(SaveSystem.normalizeForComparison(input as never)),
  }));
  const fuzz = Array.from({ length: 250 }, (_, i) => {
    const input = malformedSave(i + 1);
    return {
      seed: i + 1,
      input: tag(input),
      output: tag(SaveSystem.normalizeForComparison(input as never)),
    };
  });
  const numberForms = NUMBER_FORMS.map((value) => ({
    input: tag(value),
    number: tag(Number(value)),
  }));

  const data = {
    saveVersion: SAVE_VERSION,
    defaultSave: tag(SaveSystem.createDefaultSave()),
    reconcile,
    migrationSweep: migrationSweep(),
    fuzz,
    numberForms,
    names: NAME_SAMPLES.map((raw) => ({
      raw,
      sanitized: sanitizePlayerName(raw),
      valid: isValidPlayerName(raw),
      valid3: isValidPlayerName(raw, 3),
    })),
    dates: dateSamples(),
    load: await loadCases(),
    adopt: await adoptCases(),
    testProfile: await testProfileCases(),
    shop: shopFixture(),
    talentAllocation: talentAllocationFixture(),
    cosmetics: cosmeticCases(),
    challenge: {
      botRounds: botRoundCases(),
      daily: dailyKeyCases(),
      dailyRewards: await dailyRewardCases(),
      dailySeeds: ['silberhain', 'frostzinne', 'horizonttor'].map((worldId) => {
        const state = ChallengeSystem.startDaily(worldId);
        return { worldId, seed: state.seed, dailyKey: state.dailyKey };
      }),
    },
  };

  mkdirSync(OUT_DIR, { recursive: true });
  // Kompakt: Die Datei traegt tausende Spielstaende, Einrueckung wuerde sie vervielfachen.
  writeFileSync(join(OUT_DIR, 'save.json'), `${JSON.stringify(data)}\n`);
  expect(reconcile.length).toBeGreaterThan(0);
});
