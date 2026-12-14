/**
 * Referenzdaten fuer das Online-Duell (Phase 5a, ADR-0043).
 *
 * Es laeuft der ECHTE `NetworkDuelSystem.ts`. Nachgebaut ist nur der
 * Supabase-Client: `rpc` antwortet nach Drehbuch und zeichnet jeden Aufruf
 * samt Parametern auf, `channel` liefert einen Kanal-Doppelgaenger, der
 * Topic, Konfiguration, Presence-Anmeldung und jede gesendete Nachricht
 * festhaelt. Die Swift-Tests spielen dieselben Drehbuecher gegen
 * `DuelService`, `DuelRoomChannel` und `DuelLobbyChannel` und muessen
 * dieselben Aufrufe senden, dieselben Nutzlasten verschicken und dieselben
 * Ergebnisse lesen - das ist der Beleg, dass Web und App im selben Raum
 * spielen koennen.
 *
 * Zufall und Zeit sind festgelegt: `crypto.getRandomValues` liefert eine
 * bekannte Bytefolge (Raumcode, Seed, Presence-Schluessel), `Date.now` laeuft
 * nur, wenn das Drehbuch es sagt (Uhrabgleich).
 *
 * Geschrieben wird `duel.json`. Kein Aufruf verlaesst den Prozess.
 *
 * Neu erzeugen (aus dem Repo-Wurzelverzeichnis):
 *   npx vitest run --config native/IsiHuntCore/fixtures/vitest.config.ts
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, expect, test, vi } from 'vitest';

import type * as BackendTransportModule from '@/systems/BackendTransport';
import type * as NetworkDuelSystemModule from '@/systems/NetworkDuelSystem';

const OUT_DIR = join(dirname(fileURLToPath(import.meta.url)), '../Tests/IsiHuntCoreTests/Fixtures');
const NOW = Date.UTC(2026, 11, 14, 9, 30, 0);
const ACCOUNT = 'user-1';
const TOKEN = 'ab'.repeat(32);
const TOKEN_2 = 'cd'.repeat(32);
const SEED = 'ef'.repeat(32);

type Answer =
  | { kind: 'ok'; data: unknown; advanceMs?: number }
  | { kind: 'reject'; message: string; code?: string }
  | { kind: 'network' }
  | { kind: 'throw' };

interface RpcCall {
  fn: string;
  params: unknown;
}

/**
 * Bekannte Bytefolge statt Zufall. Die Swift-Tests rechnen dieselbe Formel
 * nach (`FixtureBytes`), damit Raumcode und Seed vergleichbar werden.
 */
let byteCounter = 0;
function nextByte(): number {
  const value = (byteCounter * 73 + 41) % 256;
  byteCounter += 1;
  return value;
}

function fakeRpc(calls: RpcCall[], answers: Answer[]) {
  return (fn: string, params?: unknown) => {
    calls.push({ fn, params: params ?? {} });
    const answer = answers.shift() ?? { kind: 'network' };
    if (answer.kind === 'ok') {
      // Der Uhrabgleich misst die Laufzeit eines Aufrufs: das Drehbuch
      // laesst die Zeit waehrend der Antwort weiterlaufen.
      if (answer.advanceMs) vi.setSystemTime(Date.now() + answer.advanceMs);
      return Promise.resolve({ data: answer.data, error: null });
    }
    if (answer.kind === 'throw') return Promise.reject(new Error('Network request failed'));
    // Ein Funkloch meldet das SDK als aufgeloeste Antwort mit `error`
    // (CLAUDE.md "Wiederkehrende Fallen") - nicht als Ausnahme.
    if (answer.kind === 'network') {
      return Promise.resolve({ data: null, error: { message: 'TypeError: Failed to fetch' } });
    }
    return Promise.resolve({
      data: null,
      error: { message: answer.message, ...(answer.code ? { code: answer.code } : {}) },
    });
  };
}

// --- Kanal-Doppelgaenger ------------------------------------------------------

interface ChannelRecord {
  topic: string;
  config: unknown;
  tracks: unknown[];
  sent: unknown[];
}

interface FakeChannelControl {
  records: ChannelRecord[];
  fire: (event: string, payload: unknown) => void;
  presence: (event: 'join' | 'leave', key: string) => void;
  sync: (state: Record<string, unknown>) => void;
}

function fakeRealtime(subscribeStatus: { status: string; error?: string }): {
  channel: (topic: string, config: unknown) => unknown;
  control: FakeChannelControl;
} {
  const records: ChannelRecord[] = [];
  let broadcastHandlers = new Map<string, (message: unknown) => void>();
  let presenceHandlers = new Map<string, (message: unknown) => void>();
  let presenceState: Record<string, unknown> = {};

  const channel = (topic: string, config: unknown) => {
    const record: ChannelRecord = { topic, config, tracks: [], sent: [] };
    records.push(record);
    broadcastHandlers = new Map();
    presenceHandlers = new Map();
    presenceState = {};
    const handle = {
      on(type: string, filter: { event: string }, handler: (message: unknown) => void) {
        if (type === 'broadcast') broadcastHandlers.set(filter.event, handler);
        if (type === 'presence') presenceHandlers.set(filter.event, handler);
        return handle;
      },
      subscribe(callback?: (status: string, error?: Error) => void) {
        callback?.(
          subscribeStatus.status,
          subscribeStatus.error ? new Error(subscribeStatus.error) : undefined,
        );
        return handle;
      },
      track(payload: unknown) {
        record.tracks.push(payload);
        return Promise.resolve('ok');
      },
      send(message: unknown) {
        record.sent.push(message);
        return Promise.resolve('ok');
      },
      presenceState: () => presenceState,
      unsubscribe: () => Promise.resolve('ok'),
    };
    return handle;
  };

  return {
    channel,
    control: {
      records,
      fire: (event, payload) => broadcastHandlers.get(event)?.({ payload }),
      presence: (event, key) => presenceHandlers.get(event)?.({ key }),
      sync: (state) => {
        presenceState = state;
        presenceHandlers.get('sync')?.({});
      },
    },
  };
}

// --- Modul laden ----------------------------------------------------------------

async function load(answers: Answer[], subscribeStatus = { status: 'SUBSCRIBED' }) {
  vi.resetModules();
  window.localStorage.clear();
  vi.useFakeTimers();
  vi.setSystemTime(new Date(NOW));
  byteCounter = 0;
  vi.spyOn(crypto, 'getRandomValues').mockImplementation(
    <T extends ArrayBufferView | null>(array: T): T => {
      const bytes = array as unknown as Uint8Array;
      for (let index = 0; index < bytes.length; index += 1) bytes[index] = nextByte();
      return array;
    },
  );
  const calls: RpcCall[] = [];
  const realtime = fakeRealtime(subscribeStatus);
  const client = { rpc: fakeRpc(calls, answers), channel: realtime.channel };
  vi.doMock('@/systems/BackendTransport', async (importOriginal) => ({
    ...(await importOriginal<typeof BackendTransportModule>()),
    getSupabaseClient: () => client,
    isAvailable: () => true,
  }));
  vi.doMock('@/systems/AuthSystem', () => ({
    isSignedIn: () => true,
    currentUserId: () => ACCOUNT,
  }));
  const NetworkDuelSystem = await import('@/systems/NetworkDuelSystem');
  return { calls, client, control: realtime.control, NetworkDuelSystem };
}

afterEach(() => {
  vi.doUnmock('@/systems/BackendTransport');
  vi.doUnmock('@/systems/AuthSystem');
  vi.restoreAllMocks();
  vi.useRealTimers();
});

function outbox(): unknown {
  const raw = window.localStorage.getItem(`isihunt.duel-results.v1.${ACCOUNT}`);
  return raw ? (JSON.parse(raw) as unknown) : null;
}

// --- Drehbuecher fuer die Raum-RPCs ---------------------------------------------

interface RpcScenario {
  name: string;
  op: string;
  args: unknown[];
  answers: Answer[];
  /** Vorbelegte Outbox (nur `flushPendingRoundResults`). */
  outbox?: unknown;
}

const ROUND = { score: 1485, bestCombo: 5, totalCollected: 120 };
const FULL_ROUND = {
  ...ROUND,
  durationMs: 90_000,
  collected: { poor: 20, common: 60, uncommon: 25, rare: 10, epic: 4, legendary: 1 },
};

const STATUS_ROW = {
  seed: SEED,
  world_id: 'frostzinne',
  match_number: 2,
  host_ready: true,
  guest_ready: 0,
  guest_joined: 'ja',
  host_talent_ready: true,
  guest_talent_ready: false,
  host_talent_draft: { reach: 3, swiftness: 9, unbekannt: 4, focus: 'zwei' },
  guest_talent_draft: [1, 2],
  talent_draft_started_at: '2026-12-14T09:30:05.123456+00:00',
  talent_ready_count: '2',
  start_at: '2026-12-14T09:31:00+00:00',
  host_result: { score: 1200, bestCombo: 4, totalCollected: 90, durationMs: 90_000 },
  guest_result: { score: '1300', bestCombo: 6, totalCollected: 'viele' },
  player_count: 3,
  max_players: 4,
  player_results: [null, { score: 800, bestCombo: 2, totalCollected: 40 }, { score: 5 }, 'x', {}],
};

const SCENARIOS: RpcScenario[] = [
  // createRoom
  {
    name: 'createRoom: neue Antwort als JSON-Text',
    op: 'createRoom',
    args: ['silberhain'],
    answers: [
      {
        kind: 'ok',
        data: JSON.stringify({
          participantToken: TOKEN,
          seed: SEED,
          playerIndex: 0,
          playerCount: 1,
          maxPlayers: 4,
        }),
      },
    ],
  },
  {
    name: 'createRoom: alte Antwort nur Token',
    op: 'createRoom',
    args: ['silberhain'],
    answers: [{ kind: 'ok', data: TOKEN }],
  },
  {
    name: 'createRoom: Felder mit falschem Typ',
    op: 'createRoom',
    args: ['frostzinne'],
    answers: [
      {
        kind: 'ok',
        data: JSON.stringify({
          participantToken: TOKEN,
          seed: '',
          playerIndex: '0',
          playerCount: 1.5,
          maxPlayers: 3,
        }),
      },
    ],
  },
  {
    name: 'createRoom: Antwort als Objekt statt Text',
    op: 'createRoom',
    args: ['silberhain'],
    answers: [{ kind: 'ok', data: { participantToken: TOKEN } }],
  },
  {
    name: 'createRoom: ungueltiges Token',
    op: 'createRoom',
    args: ['silberhain'],
    answers: [{ kind: 'ok', data: JSON.stringify({ participantToken: 'kurz' }) }],
  },
  {
    name: 'createRoom: Code-Kollision, zweiter Versuch klappt',
    op: 'createRoom',
    args: ['silberhain'],
    answers: [
      { kind: 'reject', code: '23505', message: 'duplicate key value violates unique constraint' },
      { kind: 'ok', data: JSON.stringify({ participantToken: TOKEN, seed: SEED }) },
    ],
  },
  {
    name: 'createRoom: dreimal Kollision',
    op: 'createRoom',
    args: ['silberhain'],
    answers: [
      { kind: 'reject', code: '23505', message: 'duplicate key' },
      { kind: 'reject', code: '23505', message: 'duplicate key' },
      { kind: 'reject', code: '23505', message: 'duplicate key' },
    ],
  },
  {
    name: 'createRoom: Server lehnt ab',
    op: 'createRoom',
    args: ['nirgendwo'],
    answers: [{ kind: 'reject', code: 'P0001', message: 'Ungueltige Welt' }],
  },
  {
    name: 'createRoom: Funkloch',
    op: 'createRoom',
    args: ['silberhain'],
    answers: [{ kind: 'network' }],
  },
  // createDuelInvitation
  {
    name: 'createDuelInvitation: Antwort in snake_case',
    op: 'createDuelInvitation',
    args: ['silberhain', ' bob! '],
    answers: [
      {
        kind: 'ok',
        data: {
          invitation_id: 'inv-1',
          code: 'ABC234',
          seed: SEED,
          world_id: 'silberhain',
          participant_token: TOKEN,
          inviter_name: 'alice',
          expires_at: '2026-12-14T09:31:30Z',
        },
      },
    ],
  },
  {
    name: 'createDuelInvitation: bestehender Raum ohne Token',
    op: 'createDuelInvitation',
    args: ['silberhain', 'Cara'],
    answers: [
      {
        kind: 'ok',
        data: JSON.stringify({
          invitationId: 'inv-2',
          code: 'ABC234',
          seed: SEED,
          worldId: 'silberhain',
          participantToken: '',
          inviterName: 'Alice',
          expiresAt: '2026-12-14T09:31:30Z',
        }),
      },
    ],
  },
  {
    name: 'createDuelInvitation: unbrauchbarer Name',
    op: 'createDuelInvitation',
    args: ['silberhain', '!!!'],
    answers: [],
  },
  {
    name: 'createDuelInvitation: Feld fehlt',
    op: 'createDuelInvitation',
    args: ['silberhain', 'Bob'],
    answers: [{ kind: 'ok', data: { invitationId: 'inv-3', code: 'ABC234' } }],
  },
  {
    name: 'createDuelInvitation: Server lehnt ab',
    op: 'createDuelInvitation',
    args: ['silberhain', 'Bob'],
    answers: [{ kind: 'reject', message: 'Spieler ist bereits in einem Duell' }],
  },
  // listDuelInvitations
  {
    name: 'listDuelInvitations: gemischte Zeilen',
    op: 'listDuelInvitations',
    args: [],
    answers: [
      {
        kind: 'ok',
        data: [
          { id: 'i1', inviter_name: 'bob', world_id: 'silberhain', expires_at: 'x' },
          { id: 'i2', inviterName: 'Cara9999x', worldId: 'glutmark', expiresAt: 'y' },
          { id: 'i3', inviterName: '!!', worldId: 'glutmark', expiresAt: 'y' },
          'kaputt',
          JSON.stringify({ id: 'i4', inviterName: 'Dan', worldId: 'w', expiresAt: 'z' }),
        ],
      },
    ],
  },
  {
    name: 'listDuelInvitations: keine Liste',
    op: 'listDuelInvitations',
    args: [],
    answers: [{ kind: 'ok', data: { id: 'x' } }],
  },
  // acceptDuelInvitation
  {
    name: 'acceptDuelInvitation: Gastzugang',
    op: 'acceptDuelInvitation',
    args: ['inv-1'],
    answers: [
      {
        kind: 'ok',
        data: [
          {
            code: 'ABC234',
            seed: SEED,
            world_id: 'silberhain',
            participant_token: TOKEN_2,
            match_number: 3,
            player_index: 2,
            player_count: 3,
            max_players: 4,
          },
        ],
      },
    ],
  },
  {
    name: 'acceptDuelInvitation: Ersatzwerte',
    op: 'acceptDuelInvitation',
    args: ['inv-1'],
    answers: [
      {
        kind: 'ok',
        data: [{ code: 'ABC234', seed: SEED, worldId: 'silberhain', participantToken: TOKEN_2 }],
      },
    ],
  },
  {
    name: 'acceptDuelInvitation: Host-Slot ist ungueltig',
    op: 'acceptDuelInvitation',
    args: ['inv-1'],
    answers: [
      {
        kind: 'ok',
        data: [
          {
            code: 'ABC234',
            seed: SEED,
            world_id: 'silberhain',
            participant_token: TOKEN_2,
            player_index: 0,
          },
        ],
      },
    ],
  },
  {
    name: 'acceptDuelInvitation: zu viele Spieler',
    op: 'acceptDuelInvitation',
    args: ['inv-1'],
    answers: [
      {
        kind: 'ok',
        data: [
          {
            code: 'ABC234',
            seed: SEED,
            world_id: 'silberhain',
            participant_token: TOKEN_2,
            player_count: 5,
          },
        ],
      },
    ],
  },
  {
    name: 'acceptDuelInvitation: leere Kennung',
    op: 'acceptDuelInvitation',
    args: [''],
    answers: [],
  },
  {
    name: 'acceptDuelInvitation: Server lehnt ab',
    op: 'acceptDuelInvitation',
    args: ['inv-1'],
    answers: [{ kind: 'reject', message: 'Einladung abgelaufen' }],
  },
  // decline/cancel
  {
    name: 'declineDuelInvitation: ok',
    op: 'declineDuelInvitation',
    args: ['inv-1'],
    answers: [{ kind: 'ok', data: true }],
  },
  {
    name: 'cancelDuelInvitation: Funkloch',
    op: 'cancelDuelInvitation',
    args: ['inv-1'],
    answers: [{ kind: 'network' }],
  },
  {
    name: 'cancelDuelInvitation: leere Kennung',
    op: 'cancelDuelInvitation',
    args: [''],
    answers: [],
  },
  // joinRoom
  {
    name: 'joinRoom: Code wird normalisiert',
    op: 'joinRoom',
    args: [' ab3d el '],
    answers: [
      {
        kind: 'ok',
        data: [
          {
            seed: SEED,
            world_id: 'glutmark',
            participant_token: TOKEN_2,
            player_index: 1,
            player_count: 2,
            max_players: 4,
          },
        ],
      },
    ],
  },
  {
    name: 'joinRoom: Ersatzwerte',
    op: 'joinRoom',
    args: ['ABC234'],
    answers: [{ kind: 'ok', data: [{ participant_token: TOKEN_2, player_index: 'x' }] }],
  },
  {
    name: 'joinRoom: unbekannter Code',
    op: 'joinRoom',
    args: ['ABC234'],
    answers: [{ kind: 'ok', data: [] }],
  },
  {
    name: 'joinRoom: zu kurz',
    op: 'joinRoom',
    args: ['AB'],
    answers: [],
  },
  {
    name: 'joinRoom: ungueltiges Token',
    op: 'joinRoom',
    args: ['ABC234'],
    answers: [{ kind: 'ok', data: [{ seed: SEED, participant_token: null }] }],
  },
  {
    name: 'joinRoom: Raum voll',
    op: 'joinRoom',
    args: ['ABC234'],
    answers: [{ kind: 'reject', message: 'Raum bereits voll' }],
  },
  // markReady / submitTalentDraft / startTalentDraft / setStartTime
  {
    name: 'markReady: ok',
    op: 'markReady',
    args: ['ABC234', true, TOKEN],
    answers: [{ kind: 'ok', data: true }],
  },
  {
    name: 'submitTalentDraft: Build wird begrenzt',
    op: 'submitTalentDraft',
    args: ['ABC234', { reach: 9, swiftness: 4, focus: -2, luck: 2.7, unbekannt: 5 }, TOKEN],
    answers: [{ kind: 'ok', data: true }],
  },
  {
    name: 'submitTalentDraft: Server lehnt ab',
    op: 'submitTalentDraft',
    args: ['ABC234', {}, TOKEN],
    answers: [{ kind: 'reject', message: 'Talent-Build bereits gesperrt' }],
  },
  {
    name: 'startTalentDraft: Zeitstempel',
    op: 'startTalentDraft',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'ok', data: '2026-12-14T09:30:05.5+00:00' }],
  },
  {
    name: 'startTalentDraft: kein Zeitstempel',
    op: 'startTalentDraft',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'ok', data: null }],
  },
  {
    name: 'setStartTime: Zeitstempel',
    op: 'setStartTime',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'ok', data: '2026-12-14T09:30:10.123456+00:00' }],
  },
  {
    name: 'setStartTime: Server lehnt ab',
    op: 'setStartTime',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'reject', message: 'Alle Spieler muessen ihren Talent-Build bestaetigen' }],
  },
  // requestRematch
  {
    name: 'requestRematch: wartet auf den Freund',
    op: 'requestRematch',
    args: ['ABC234', { reach: 2 }, TOKEN],
    answers: [{ kind: 'ok', data: { ready: true, matchNumber: 1, seed: null } }],
  },
  {
    name: 'requestRematch: neue Generation als Text',
    op: 'requestRematch',
    args: ['ABC234', { swiftness: 3 }, TOKEN],
    answers: [{ kind: 'ok', data: JSON.stringify({ ready: 1, match_number: '2', seed: SEED }) }],
  },
  {
    name: 'requestRematch: ungueltige Generation',
    op: 'requestRematch',
    args: ['ABC234', {}, TOKEN],
    answers: [{ kind: 'ok', data: { ready: true, matchNumber: 0, seed: '' } }],
  },
  {
    name: 'requestRematch: keine Antwort',
    op: 'requestRematch',
    args: ['ABC234', {}, TOKEN],
    answers: [{ kind: 'ok', data: 'kein json' }],
  },
  // getRoomStatus
  {
    name: 'getRoomStatus: volle Zeile',
    op: 'getRoomStatus',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'ok', data: [STATUS_ROW] }],
  },
  {
    name: 'getRoomStatus: alte Zeile ohne Mehrspielerfelder',
    op: 'getRoomStatus',
    args: ['ABC234', TOKEN],
    answers: [
      {
        kind: 'ok',
        data: [
          {
            seed: SEED,
            world_id: 'silberhain',
            host_result: { score: 10, bestCombo: 1, totalCollected: 2 },
            guest_result: null,
            talent_draft_started_at: 'kein Datum',
            start_at: null,
          },
        ],
      },
    ],
  },
  {
    name: 'getRoomStatus: kein Raum',
    op: 'getRoomStatus',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'ok', data: [] }],
  },
  {
    name: 'getRoomStatus: Funkloch',
    op: 'getRoomStatus',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'throw' }],
  },
  // getDuelLobbyState
  {
    name: 'getDuelLobbyState: Host-Sicht',
    op: 'getDuelLobbyState',
    args: ['ABC234', TOKEN],
    answers: [
      {
        kind: 'ok',
        data: {
          code: 'ABC234',
          phase: 'talent',
          playerCount: 3,
          maxPlayers: 4,
          slots: [
            { index: 0, state: 'ready', playerName: 'alice', talentReady: true },
            { index: 1, state: 'connected', playerName: 'Bob!', talentReady: 'ja' },
            { index: 2, state: 'invited', playerName: 'Cara' },
            { index: 3, state: 'free', playerName: null, talentReady: false },
            { index: 4, state: 'free' },
            { index: 1, state: 'weg' },
            'kaputt',
          ],
          pendingInvitations: [
            { id: 'i9', inviteeName: 'cara', expiresAt: '2026-12-14T09:31:30Z' },
            { id: 'i8', invitee_name: 'Dan', expires_at: 'z' },
            { id: '', inviteeName: 'Eve', expiresAt: 'z' },
          ],
        },
      },
    ],
  },
  {
    name: 'getDuelLobbyState: Code fehlt, Text-Antwort',
    op: 'getDuelLobbyState',
    args: ['ABC234', TOKEN],
    answers: [
      {
        kind: 'ok',
        data: JSON.stringify({ phase: 'open', playerCount: 1, maxPlayers: 4, slots: null }),
      },
    ],
  },
  {
    name: 'getDuelLobbyState: alter Server, danach nie wieder gefragt',
    op: 'getDuelLobbyState',
    args: ['ABC234', TOKEN],
    answers: [
      { kind: 'reject', code: 'PGRST202', message: 'Could not find the function' },
      { kind: 'ok', data: { phase: 'open', playerCount: 1, maxPlayers: 4 } },
    ],
  },
  {
    name: 'getDuelLobbyState: Funktion existiert nicht',
    op: 'getDuelLobbyState',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'reject', message: 'function public.get_duel_lobby_state does not exist' }],
  },
  {
    name: 'getDuelLobbyState: ungueltige Phase',
    op: 'getDuelLobbyState',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'ok', data: { phase: 'running', playerCount: 1, maxPlayers: 4 } }],
  },
  {
    name: 'getDuelLobbyState: ungueltige Kapazitaet',
    op: 'getDuelLobbyState',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'ok', data: { phase: 'open', playerCount: 5, maxPlayers: 4 } }],
  },
  {
    name: 'getDuelLobbyState: keine Antwort',
    op: 'getDuelLobbyState',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'ok', data: null }],
  },
  {
    name: 'getDuelLobbyState: Server lehnt ab',
    op: 'getDuelLobbyState',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'reject', message: 'Duell-Teilnehmer nicht autorisiert' }],
  },
  // leaveRoom
  {
    name: 'leaveRoom: ohne Token kein Aufruf',
    op: 'leaveRoom',
    args: ['ABC234', ''],
    answers: [],
  },
  {
    name: 'leaveRoom: ok',
    op: 'leaveRoom',
    args: ['ABC234', TOKEN],
    answers: [{ kind: 'ok', data: true }],
  },
  // measureClockOffset
  {
    name: 'measureClockOffset: Median aus drei Messungen',
    op: 'measureClockOffset',
    args: [],
    answers: [
      { kind: 'ok', data: new Date(NOW + 2_100).toISOString(), advanceMs: 200 },
      { kind: 'ok', data: new Date(NOW + 1_000).toISOString(), advanceMs: 60 },
      { kind: 'ok', data: new Date(NOW + 9_000).toISOString(), advanceMs: 1_001 },
    ],
  },
  {
    name: 'measureClockOffset: ungueltige Serverzeit',
    op: 'measureClockOffset',
    args: [],
    answers: [{ kind: 'ok', data: 'irgendwann', advanceMs: 10 }],
  },
  {
    name: 'measureClockOffset: zweite Messung scheitert',
    op: 'measureClockOffset',
    args: [],
    answers: [
      { kind: 'ok', data: new Date(NOW).toISOString(), advanceMs: 10 },
      { kind: 'reject', message: 'permission denied' },
    ],
  },
  // submitRoundResult
  {
    name: 'submitRoundResult: sofort angenommen',
    op: 'submitRoundResult',
    args: ['ABC234', false, FULL_ROUND, TOKEN],
    answers: [{ kind: 'ok', data: true }],
  },
  {
    name: 'submitRoundResult: Funkloch, dann angenommen',
    op: 'submitRoundResult',
    args: ['ABC234', false, FULL_ROUND, TOKEN],
    answers: [{ kind: 'throw' }, { kind: 'network' }, { kind: 'ok', data: true }],
  },
  {
    name: 'submitRoundResult: dauerhaft offline bleibt in der Outbox',
    op: 'submitRoundResult',
    args: ['ABC234', true, FULL_ROUND, TOKEN],
    answers: [{ kind: 'network' }, { kind: 'network' }, { kind: 'throw' }, { kind: 'network' }],
  },
  {
    name: 'submitRoundResult: fachliche Ablehnung verlaesst die Outbox',
    op: 'submitRoundResult',
    args: ['ABC234', true, FULL_ROUND, TOKEN],
    answers: [{ kind: 'reject', message: 'ERROR: Ergebnis nicht plausibel' }],
  },
  {
    name: 'submitRoundResult: noch nicht gestartet wird wiederholt',
    op: 'submitRoundResult',
    args: ['ABC234', true, ROUND, TOKEN],
    answers: [
      { kind: 'reject', message: 'Duell noch nicht gestartet' },
      { kind: 'reject', message: 'Duell noch nicht gestartet' },
      { kind: 'reject', message: 'Duell noch nicht gestartet' },
      { kind: 'reject', message: 'Duell noch nicht gestartet' },
    ],
  },
  // flushPendingRoundResults
  {
    name: 'flushPendingRoundResults: liefert nach und haelt beim ersten Funkloch an',
    op: 'flushPendingRoundResults',
    args: [],
    outbox: [
      { code: 'ABC234', participantToken: TOKEN, result: FULL_ROUND, queuedAt: NOW - 3 },
      { code: 'abc234', participantToken: TOKEN, result: ROUND, queuedAt: NOW - 2 },
      { code: 'DEF567', participantToken: TOKEN_2, result: { ...ROUND, score: -1 }, queuedAt: 1 },
      { code: 'DEF567', participantToken: TOKEN_2, result: ROUND, queuedAt: NOW - 1 },
      { code: 'GHJ789', participantToken: TOKEN, result: ROUND, queuedAt: NOW },
    ],
    answers: [
      { kind: 'ok', data: true },
      { kind: 'reject', message: 'Ungueltige Rundendauer' },
      { kind: 'network' },
      { kind: 'network' },
      { kind: 'network' },
      { kind: 'network' },
    ],
  },
];

const OPERATIONS: Record<
  string,
  (system: typeof NetworkDuelSystemModule, args: unknown[]) => Promise<unknown>
> = {
  createRoom: (s, a) => s.createRoom(a[0] as string),
  createDuelInvitation: (s, a) => s.createDuelInvitation(a[0] as string, a[1] as string),
  listDuelInvitations: (s) => s.listDuelInvitations(),
  acceptDuelInvitation: (s, a) => s.acceptDuelInvitation(a[0] as string),
  declineDuelInvitation: (s, a) => s.declineDuelInvitation(a[0] as string),
  cancelDuelInvitation: (s, a) => s.cancelDuelInvitation(a[0] as string),
  joinRoom: (s, a) => s.joinRoom(a[0] as string),
  markReady: (s, a) => s.markReady(a[0] as string, a[1] as boolean, a[2] as string),
  submitTalentDraft: (s, a) => s.submitTalentDraft(a[0] as string, a[1] as never, a[2] as string),
  startTalentDraft: (s, a) => s.startTalentDraft(a[0] as string, a[1] as string),
  setStartTime: (s, a) => s.setStartTime(a[0] as string, a[1] as string),
  requestRematch: (s, a) => s.requestRematch(a[0] as string, a[1] as never, a[2] as string),
  getRoomStatus: (s, a) => s.getRoomStatus(a[0] as string, a[1] as string),
  getDuelLobbyState: async (s, a) => {
    // Zweimal fragen: der zweite Aufruf zeigt, ob ein alter Server dauerhaft
    // als "kein Vertrag" gemerkt wird.
    const first = await s.getDuelLobbyState(a[0] as string, a[1] as string);
    const second = await s.getDuelLobbyState(a[0] as string, a[1] as string);
    return { first, second };
  },
  leaveRoom: (s, a) => s.leaveRoom(a[0] as string, a[1] as string),
  measureClockOffset: (s) => s.measureClockOffset(),
  submitRoundResult: (s, a) =>
    s.submitRoundResult(a[0] as string, a[1] as boolean, a[2] as never, a[3] as string),
  flushPendingRoundResults: async (s) => {
    await s.flushPendingRoundResults();
    return null;
  },
};

async function runScenario(scenario: RpcScenario) {
  const { calls, NetworkDuelSystem } = await load([...scenario.answers]);
  if (scenario.outbox) {
    window.localStorage.setItem(
      `isihunt.duel-results.v1.${ACCOUNT}`,
      JSON.stringify(scenario.outbox),
    );
  }
  const operation = OPERATIONS[scenario.op];
  if (!operation) throw new Error(`Unbekannte Operation ${scenario.op}`);
  const pending = operation(NetworkDuelSystem, scenario.args);
  await vi.runAllTimersAsync();
  const result = await pending;
  return {
    name: scenario.name,
    op: scenario.op,
    args: scenario.args,
    answers: scenario.answers,
    presetOutbox: scenario.outbox ?? null,
    calls,
    result,
    outbox: outbox(),
    nowAfter: Date.now(),
  };
}

// --- Drehbuecher fuer den Raumkanal ---------------------------------------------

type Step =
  | { fire: string; payload: unknown }
  | { presence: 'join' | 'leave'; key: string }
  | { sync: Record<string, unknown> }
  | { advance: number }
  | { send: string; args: unknown[] };

interface ChannelScenario {
  name: string;
  subscribe: {
    code: string;
    localPlayerIndex: number;
    localPlayerName: string;
    participantToken: string;
    sharedChannelKey: string;
  };
  status?: { status: string; error?: string };
  steps: Step[];
}

const CHANNEL_SCENARIOS: ChannelScenario[] = [
  {
    name: 'Host mit Namen: alle Ereignisse',
    subscribe: {
      code: 'ABC234',
      localPlayerIndex: 0,
      localPlayerName: 'alice!',
      participantToken: TOKEN,
      sharedChannelKey: SEED,
    },
    steps: [
      { fire: 'ready', payload: {} },
      { fire: 'talent-draft-start', payload: { startedAtMs: 1234.5 } },
      { fire: 'talent-draft-start', payload: { startedAtMs: 'bald' } },
      { fire: 'start', payload: { startAtMs: '456' } },
      { fire: 'start', payload: {} },
      { fire: 'round-result', payload: { playerIndex: 1, ...FULL_ROUND } },
      { fire: 'round-result', payload: { playerIndex: '2', score: 'abc', bestCombo: null } },
      { fire: 'round-result', payload: { playerIndex: 7, score: 10 } },
      { fire: 'round-result', payload: { playerIndex: 1.5, score: 10 } },
      { fire: 'live', payload: { playerIndex: 1, score: 1402, activity: 'playing' } },
      { fire: 'live', payload: { playerIndex: 0, score: 999, activity: 'playing' } },
      { fire: 'live', payload: { playerIndex: 2, score: '77', activity: 'away' } },
      { fire: 'live', payload: { playerIndex: 3, score: 10, activity: 'finished' } },
      { fire: 'live', payload: { playerIndex: 1, score: 10, activity: 'left' } },
      { fire: 'live', payload: { playerIndex: 1, score: 10, activity: 'gone' } },
      { fire: 'live', payload: { playerIndex: 1, score: 'viele', activity: 'playing' } },
      { fire: 'live', payload: { playerIndex: 4, score: 1, activity: 'playing' } },
      { fire: 'player-info', payload: { playerIndex: 2, playerName: 'cara!' } },
      { fire: 'player-info', payload: { playerIndex: 2, playerName: '!!' } },
      { fire: 'player-info', payload: { playerIndex: 9, playerName: 'Dan' } },
      { presence: 'join', key: '1' },
      { presence: 'join', key: '0' },
      { presence: 'leave', key: '1' },
      { advance: 999 },
      { presence: 'join', key: '1' },
      { advance: 2_000 },
      { presence: 'leave', key: '2' },
      { presence: 'leave', key: '2' },
      { advance: 1_000 },
      { presence: 'leave', key: '0' },
      { presence: 'leave', key: 'x' },
      { advance: 1_000 },
      {
        sync: {
          '0': [{ playerName: 'Alice', online: true }],
          '1': [{ playerName: 'bob' }, { playerName: 'Bobby' }],
          '3': [{ online: true }],
          lobby: [{ playerName: 'Fremd' }],
        },
      },
      { sync: {} },
      { send: 'broadcastReady', args: [] },
      { send: 'broadcastTalentDraftStarted', args: [1234] },
      { send: 'broadcastStartTime', args: [5678] },
      { send: 'broadcastRoundResult', args: [0, FULL_ROUND] },
      { send: 'broadcastLiveState', args: [0, { score: 321, activity: 'away' }] },
    ],
  },
  {
    name: 'Gast ohne Namen, Kanal nur ueber Token',
    subscribe: {
      code: 'ABC234',
      localPlayerIndex: 2,
      localPlayerName: '',
      participantToken: TOKEN_2,
      sharedChannelKey: '',
    },
    steps: [
      { presence: 'join', key: '0' },
      { sync: { '0': [{ playerName: 'Alice' }], '2': [{ online: true }] } },
      { fire: 'live', payload: { playerIndex: 2, score: 5, activity: 'playing' } },
      { fire: 'live', payload: { playerIndex: 0, score: 5, activity: 'playing' } },
      { send: 'broadcastLiveState', args: [2, { score: 5, activity: 'playing' }] },
    ],
  },
  {
    name: 'Kanalfehler mit Meldung',
    subscribe: {
      code: 'ABC234',
      localPlayerIndex: 1,
      localPlayerName: 'Bob',
      participantToken: TOKEN_2,
      sharedChannelKey: SEED,
    },
    status: { status: 'CHANNEL_ERROR', error: 'Unauthorized: You do not have permissions' },
    steps: [],
  },
  {
    name: 'Kanal laeuft ab',
    subscribe: {
      code: 'ABC234',
      localPlayerIndex: 1,
      localPlayerName: 'Bob',
      participantToken: TOKEN_2,
      sharedChannelKey: SEED,
    },
    status: { status: 'TIMED_OUT' },
    steps: [],
  },
];

function recordingHandlers(log: unknown[]) {
  const record =
    (handler: string) =>
    (...args: unknown[]) =>
      log.push({ handler, args });
  return {
    onOpponentReady: record('onOpponentReady'),
    onTalentDraftStarted: record('onTalentDraftStarted'),
    onStartTimeSet: record('onStartTimeSet'),
    onOpponentDisconnected: record('onOpponentDisconnected'),
    onChannelError: record('onChannelError'),
    onOpponentRoundResult: record('onOpponentRoundResult'),
    onOpponentLiveState: record('onOpponentLiveState'),
    onPresenceSync: record('onPresenceSync'),
  };
}

async function runChannelScenario(scenario: ChannelScenario) {
  const { client, control, NetworkDuelSystem } = await load([], scenario.status);
  const events: unknown[] = [];
  const { code, localPlayerIndex, localPlayerName, participantToken, sharedChannelKey } =
    scenario.subscribe;
  NetworkDuelSystem.subscribeToRoom(
    client as never,
    code,
    localPlayerIndex,
    recordingHandlers(events),
    localPlayerName,
    participantToken,
    sharedChannelKey,
  );
  // `track()` und `send()` liefern Promises - einmal abwarten, damit die
  // Anmeldung vor dem ersten Schritt steht.
  await Promise.resolve();
  const steps: unknown[] = [];
  for (const step of scenario.steps) {
    const record = control.records[control.records.length - 1]!;
    const sentBefore = record.sent.length;
    const eventsBefore = events.length;
    if ('fire' in step) control.fire(step.fire, step.payload);
    else if ('presence' in step) control.presence(step.presence, step.key);
    else if ('sync' in step) control.sync(step.sync);
    else if ('advance' in step) vi.advanceTimersByTime(step.advance);
    else {
      const send = NetworkDuelSystem[step.send as 'broadcastReady'] as (...args: unknown[]) => void;
      send(...step.args);
    }
    await Promise.resolve();
    steps.push({
      step,
      events: events.slice(eventsBefore),
      sent: record.sent.slice(sentBefore),
    });
  }
  const record = control.records[control.records.length - 1]!;
  NetworkDuelSystem.unsubscribeFromRoom();
  return {
    name: scenario.name,
    subscribe: scenario.subscribe,
    status: scenario.status ?? { status: 'SUBSCRIBED' },
    topic: record.topic,
    config: record.config,
    tracks: record.tracks,
    // Was vor dem ersten Schritt gesendet wurde (Name nach SUBSCRIBED).
    initialSent: record.sent.slice(
      0,
      record.sent.length -
        steps.reduce<number>((sum, entry) => sum + (entry as { sent: unknown[] }).sent.length, 0),
    ),
    initialEvents: events.slice(
      0,
      events.length -
        steps.reduce<number>(
          (sum, entry) => sum + (entry as { events: unknown[] }).events.length,
          0,
        ),
    ),
    steps,
  };
}

// --- Globale Lobby -------------------------------------------------------------

async function runLobbyScenario() {
  const { client, control, NetworkDuelSystem } = await load([
    {
      kind: 'ok',
      data: {
        invitationId: 'inv-7',
        code: 'ABC234',
        seed: SEED,
        worldId: 'silberhain',
        participantToken: TOKEN,
        inviterName: 'Alice',
        expiresAt: 'z',
      },
    },
  ]);
  const events: unknown[] = [];
  NetworkDuelSystem.subscribeToDuelLobby(client as never, ' alice! ', {
    onPlayersSync: (players) => events.push({ handler: 'onPlayersSync', args: [players] }),
    onInvitationReceived: (id) => events.push({ handler: 'onInvitationReceived', args: [id] }),
    onChannelError: (reason) => events.push({ handler: 'onChannelError', args: [reason] }),
  });
  await Promise.resolve();
  const record = control.records[0]!;
  const presenceKey = (record.config as { config: { presence: { key: string } } }).config.presence
    .key;
  control.sync({
    [presenceKey]: [{ playerName: 'Alice', availability: 'available' }],
    tab1: [{ playerName: 'Bob', availability: 'busy' }],
    tab2: [{ playerName: 'bob', availability: 'available' }],
    tab3: [{ playerName: 'Cara!', availability: 'available' }],
    tab4: [{ playerName: '!!', availability: 'available' }],
    tab5: [{ playerName: 'Dan', availability: 'irgendwas' }],
    tab6: [{ playerName: 'Eve', availability: 'busy' }, { playerName: 'eve' }],
    tab7: [],
    tab8: 'kaputt',
  });
  control.fire('duel-invitation', { invitationId: 'invite-1', targetPlayerName: 'ALICE' });
  control.fire('duel-invitation', { invitationId: 'invite-2', targetPlayerName: 'Bob' });
  control.fire('duel-invitation', { invitationId: '', targetPlayerName: 'Alice' });
  control.fire('duel-invitation', { invitationId: 'invite-3', targetPlayerName: 'alice!!' });
  NetworkDuelSystem.setDuelLobbyAvailability('busy');
  const created = await NetworkDuelSystem.createDuelInvitation('silberhain', 'bob');
  await Promise.resolve();
  NetworkDuelSystem.unsubscribeFromDuelLobby();
  return {
    topic: record.topic,
    config: record.config,
    tracks: record.tracks,
    sent: record.sent,
    events,
    created,
  };
}

// --- Schreiben -----------------------------------------------------------------

function write(name: string, data: unknown): void {
  mkdirSync(OUT_DIR, { recursive: true });
  writeFileSync(join(OUT_DIR, name), `${JSON.stringify(data, null, 1)}\n`);
}

const ROOM_CODES = [' ab3d ef ', 'OIL123', 'ABCDEFGH', 'o0 i1 l1', 'äb-c_d', ''];

test('schreibt die Referenzdaten fuer das Online-Duell', async () => {
  const { NetworkDuelSystem } = await load([]);
  const normalized = ROOM_CODES.map((input) => ({
    input,
    output: NetworkDuelSystem.normalizeRoomCode(input),
  }));
  const scenarios = [];
  for (const scenario of SCENARIOS) scenarios.push(await runScenario(scenario));
  const channels = [];
  for (const scenario of CHANNEL_SCENARIOS) channels.push(await runChannelScenario(scenario));
  const lobby = await runLobbyScenario();
  write('duel.json', {
    now: NOW,
    account: ACCOUNT,
    normalized,
    scenarios,
    channels,
    lobby,
  });
  expect(scenarios.length).toBe(SCENARIOS.length);
});
