import { readFileSync, readdirSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const sqlDir = resolve(root, 'supabase');
const migration = readFileSync(resolve(sqlDir, 'phase_2_28_integrity_hardening.sql'), 'utf8');
const exploitMigration = readFileSync(resolve(sqlDir, 'phase_2_29_exploit_hardening.sql'), 'utf8');
const authCatalogMigration = readFileSync(
  resolve(sqlDir, 'phase_2_30_auth_catalog_limits.sql'),
  'utf8',
);
const duelLeaderboardRankingMigration = readFileSync(
  resolve(sqlDir, 'phase_2_31_duel_leaderboard_outbox.sql'),
  'utf8',
);
const migrationState = readFileSync(resolve(sqlDir, 'phase_2_32_migration_state.sql'), 'utf8');
const leaderboardAuthMigration = readFileSync(
  resolve(sqlDir, 'phase_2_33_leaderboard_auth_only.sql'),
  'utf8',
);
const playerNameMigration = readFileSync(
  resolve(sqlDir, 'phase_2_34_player_name_rules.sql'),
  'utf8',
);
const duelTalentMigration = readFileSync(
  resolve(sqlDir, 'phase_2_35_duel_talents_rematch.sql'),
  'utf8',
);
const duelLobbyMigration = readFileSync(
  resolve(sqlDir, 'phase_2_36_duel_lobby_invitations.sql'),
  'utf8',
);
const duelSharedTopicMigration = readFileSync(
  resolve(sqlDir, 'phase_2_37_duel_shared_realtime_topic.sql'),
  'utf8',
);
const duelFourPlayerMigration = readFileSync(
  resolve(sqlDir, 'phase_2_38_duel_four_player_lobby.sql'),
  'utf8',
);
const duelMultiInviteMigration = readFileSync(
  resolve(sqlDir, 'phase_2_39_duel_lobby_multi_invites.sql'),
  'utf8',
);
const duelInvitationListingFixMigration = readFileSync(
  resolve(sqlDir, 'phase_2_40_fix_duel_invitation_listing.sql'),
  'utf8',
);
const duelInvitationAcceptFixMigration = readFileSync(
  resolve(sqlDir, 'phase_2_41_fix_duel_invitation_accept.sql'),
  'utf8',
);
const duelInitialTalentDraftMigration = readFileSync(
  resolve(sqlDir, 'phase_2_42_duel_initial_talent_draft.sql'),
  'utf8',
);
const duelRoomLeaveMigration = readFileSync(
  resolve(sqlDir, 'phase_2_43_duel_room_leave.sql'),
  'utf8',
);
const duelLeaderboardMigration = readFileSync(
  resolve(sqlDir, 'phase_2_44_duel_leaderboard.sql'),
  'utf8',
);
const balanceResyncMigration = readFileSync(
  resolve(sqlDir, 'phase_2_48_balance_config_resync.sql'),
  'utf8',
);
const botMatchChallengeMigration = readFileSync(
  resolve(sqlDir, 'phase_2_49_bot_match_challenge.sql'),
  'utf8',
);
const botMatchRetentionMigration = readFileSync(
  resolve(sqlDir, 'phase_2_50_bot_match_retention.sql'),
  'utf8',
);
const verification = readFileSync(resolve(sqlDir, 'verify_security_hardening.sql'), 'utf8');
const migrationVerification = readFileSync(resolve(sqlDir, 'verify_migration_state.sql'), 'utf8');
const rewardCodeCoreMigration = readFileSync(
  resolve(sqlDir, 'phase_2_58_reward_code_core.sql'),
  'utf8',
);
const rewardCodeAdminMigration = readFileSync(
  resolve(sqlDir, 'phase_2_59_reward_code_admin.sql'),
  'utf8',
);
const boostedRunsMigration = readFileSync(resolve(sqlDir, 'phase_2_60_boosted_runs.sql'), 'utf8');
const completionBonusMigration = readFileSync(
  resolve(sqlDir, 'phase_2_61_completion_run_bonus.sql'),
  'utf8',
);
const boostedCompletionBonusMigration = readFileSync(
  resolve(sqlDir, 'phase_2_62_run_bonus_boost.sql'),
  'utf8',
);
const duelLobbyContractMigration = readFileSync(
  resolve(sqlDir, 'phase_2_65_duel_lobby_contract.sql'),
  'utf8',
);

const failures = [];
function requireText(text, fragment, label) {
  if (!text.includes(fragment)) failures.push(`${label}: fehlt "${fragment}"`);
}

requireText(migration, 'add column if not exists daily_key text', 'Tages-Event-Spalte');
requireText(migration, 'daily_key is distinct from p_daily_key', 'Tages-Event-Identitaet');
requireText(
  migration,
  'drop function if exists public.claim_daily_bonus(text, integer, uuid)',
  'alter Tagesbonus-Signatur',
);
requireText(
  migration,
  'create or replace function public.claim_daily_bonus(\n  p_daily_key text,\n  p_event_id uuid',
  'neue Tagesbonus-Signatur',
);
requireText(migration, 'event_daily_key is distinct from p_daily_key', 'Tagesbonus-Eventbindung');
requireText(
  migration,
  "server_daily_key text := to_char((now() at time zone 'UTC')::date",
  'serverseitiger Login-Tag',
);
requireText(
  migration,
  'create or replace function public.claim_daily_login_bonus()',
  'Loginbonus ohne Client-Tag',
);
requireText(migration, 'p_expected_updated_at timestamptz', 'Save-CAS-Parameter');
requireText(migration, "using errcode = '40001'", 'Save-CAS-Konflikt');
requireText(migration, 'add column if not exists host_token_hash text', 'Duell-Host-Token');
requireText(migration, 'add column if not exists guest_token_hash text', 'Duell-Gast-Token');
requireText(migration, 'p_participant_token text', 'Duell-Teilnehmer-Token');
requireText(migration, 'duel_channel_is_authorized', 'Duell-Realtime-Bindung');
requireText(
  migration,
  'revoke all on public.duel_rooms from anon, authenticated',
  'Duell-Tabellenschutz',
);
requireText(exploitMigration, 'daily_bonus_claims', 'Einmaliger Tagesbonus');
requireText(exploitMigration, 'redeemed_at', 'Einmaliger Sync-Code');
requireText(exploitMigration, 'profile_progress_event_cooldown', 'Progress-Drosselung');
requireText(authCatalogMigration, 'cosmetic_catalog', 'Kosmetik-Katalog');
requireText(authCatalogMigration, 'save_payload_limits', 'Save-Payload-Grenze');
requireText(authCatalogMigration, 'duel_room_limits', 'Duell-Payload-Grenze');
requireText(duelLeaderboardRankingMigration, 'server_seed', 'Server-Duell-Seed');
requireText(duelLeaderboardRankingMigration, 'max_plausible_score', 'Duell-Ergebnispruefung');
requireText(
  duelLeaderboardRankingMigration,
  'authenticated_score_evidence',
  'Leaderboard-Nachweis',
);
requireText(migrationState, 'isihunt_schema_state', 'Migrationsmarker-Tabelle');
requireText(migrationState, 'schema_version, migration_name', 'Migrationsmarker-Version');
requireText(
  migrationState,
  'Migrationsstand unvollstaendig',
  'Migrationsstand-Vollstaendigkeitspruefung',
);
requireText(leaderboardAuthMigration, 'from anon', 'Anonyme Bestenlisten-Sperre');
requireText(leaderboardAuthMigration, 'schema_version = 33', 'Migrationsmarker Phase 2.33');
requireText(playerNameMigration, 'normalize_player_name', 'Spielernamen-Normalisierung');
requireText(
  playerNameMigration,
  "regexp_replace(raw_name, '[^0-9]', '', 'g')) > 4",
  'Spielernamen-Ziffernlimit',
);
requireText(playerNameMigration, 'schema_version = 34', 'Migrationsmarker Phase 2.34');
requireText(duelTalentMigration, 'submit_duel_talent_draft', 'Duell-Talent-Build-RPC');
requireText(duelTalentMigration, 'request_duel_rematch', 'Duell-Rematch-RPC');
requireText(duelTalentMigration, 'schema_version = 35', 'Migrationsmarker Phase 2.35');
requireText(duelLobbyMigration, 'duel_invitations', 'Duell-Einladungstabelle');
requireText(duelLobbyMigration, 'create_duel_invitation', 'Duell-Einladungserzeuger');
requireText(duelLobbyMigration, 'accept_duel_invitation', 'Duell-Einladungsannahme');
requireText(duelLobbyMigration, 'invite_only', 'Invite-only-Raumzugriff');
requireText(duelLobbyMigration, 'schema_version = 36', 'Migrationsmarker Phase 2.36');
requireText(
  duelSharedTopicMigration,
  'duel_channel_is_authorized',
  'Gemeinsamer Duell-Realtime-Kanal',
);
requireText(duelSharedTopicMigration, "seed = split_part(p_topic, ':', 2)", 'Realtime-Seedbindung');
requireText(duelSharedTopicMigration, 'schema_version = 36', 'Migrationsguard Phase 2.37');
requireText(duelSharedTopicMigration, 'schema_version = 37', 'Migrationsmarker Phase 2.37');
requireText(duelFourPlayerMigration, 'duel_room_participants', 'Mehrspieler-Teilnehmertabelle');
requireText(duelFourPlayerMigration, 'p_max_players integer', 'Mehrspieler-Raumkapazitaet');
requireText(duelFourPlayerMigration, 'set_duel_start_time', 'Host-Start-RPC');
requireText(duelFourPlayerMigration, 'schema_version = 37', 'Migrationsguard Phase 2.38');
requireText(duelFourPlayerMigration, 'schema_version = 38', 'Migrationsmarker Phase 2.38');
requireText(duelMultiInviteMigration, 'duel_invitations_room_uidx', 'Alte Raum-Eindeutigkeit');
requireText(duelMultiInviteMigration, 'duel_room_participants', 'Einladungs-Slot-Pruefung');
requireText(duelMultiInviteMigration, 'schema_version = 38', 'Migrationsguard Phase 2.39');
requireText(duelMultiInviteMigration, 'schema_version = 39', 'Migrationsmarker Phase 2.39');
requireText(
  duelInvitationListingFixMigration,
  'update public.duel_invitations as i',
  'Eindeutige Ablaufspalte im Einladungslisting',
);
requireText(
  duelInvitationListingFixMigration,
  'i.expires_at <= now()',
  'Qualifizierte Ablaufpruefung im Einladungslisting',
);
requireText(duelInvitationListingFixMigration, 'schema_version = 39', 'Migrationsguard Phase 2.40');
requireText(
  duelInvitationListingFixMigration,
  'schema_version = 40',
  'Migrationsmarker Phase 2.40',
);
requireText(
  duelInvitationAcceptFixMigration,
  'from public.duel_rooms as r',
  'Qualifizierte Raumabfrage im Einladungsaccept',
);
requireText(
  duelInvitationAcceptFixMigration,
  'where r.code = invitation.room_code and r.expires_at > now()',
  'Eindeutige Raumspalten im Einladungsaccept',
);
requireText(duelInvitationAcceptFixMigration, 'schema_version = 40', 'Migrationsguard Phase 2.41');
requireText(duelInvitationAcceptFixMigration, 'schema_version = 41', 'Migrationsmarker Phase 2.41');
requireText(
  duelInitialTalentDraftMigration,
  'add column if not exists talent_draft_started_at timestamptz',
  'Persistenter Start der Talentphase',
);
requireText(
  duelInitialTalentDraftMigration,
  'start_duel_talent_draft',
  'RPC zum Start der Talentphase',
);
requireText(
  duelInitialTalentDraftMigration,
  'talent_ready_count',
  'Mehrspieler-Talentbereitschaft',
);
requireText(
  duelInitialTalentDraftMigration,
  'Alle Spieler muessen ihren Talent-Build bestaetigen',
  'Servergate vor dem Duellstart',
);
requireText(duelInitialTalentDraftMigration, 'schema_version = 41', 'Migrationsguard Phase 2.42');
requireText(duelInitialTalentDraftMigration, 'schema_version = 42', 'Migrationsmarker Phase 2.42');
requireText(duelRoomLeaveMigration, 'leave_duel_room', 'Duellraum sofort verlassen');
requireText(duelRoomLeaveMigration, 'schema_version = 42', 'Migrationsguard Phase 2.43');
requireText(duelRoomLeaveMigration, 'schema_version = 43', 'Migrationsmarker Phase 2.43');
requireText(duelLeaderboardMigration, 'duel_leaderboard', 'Mehrspieler-Duellrangliste');
requireText(duelLeaderboardMigration, 'record_duel_leaderboard_match', 'Duellwertungstrigger');
requireText(duelLeaderboardMigration, 'get_duel_leaderboard', 'Duellranglisten-RPC');
requireText(duelLeaderboardMigration, 'schema_version = 43', 'Migrationsguard Phase 2.44');
requireText(duelLeaderboardMigration, 'schema_version = 44', 'Migrationsmarker Phase 2.44');

const cosmeticFixMigration = readFileSync(
  resolve(sqlDir, 'phase_2_45_fix_cosmetic_sync_ambiguity.sql'),
  'utf8',
);
const duelResultGraceMigration = readFileSync(
  resolve(sqlDir, 'phase_2_46_duel_result_grace.sql'),
  'utf8',
);
const botVictoryMigration = readFileSync(
  resolve(sqlDir, 'phase_2_47_bot_victory_bonus.sql'),
  'utf8',
);

requireText(cosmeticFixMigration, 'cosmetic_id', 'Kosmetik-Schleifenvariable ohne Namenskonflikt');
requireText(cosmeticFixMigration, 'schema_version = 44', 'Migrationsguard Phase 2.45');
requireText(cosmeticFixMigration, 'schema_version = 45', 'Migrationsmarker Phase 2.45');
requireText(
  duelResultGraceMigration,
  'duel_result_slot',
  'Ergebnisannahme getrennt vom Lobby-Ablauf',
);
requireText(duelResultGraceMigration, 'duel_result_grace', 'Abschlussfenster fuer Duellergebnisse');
requireText(duelResultGraceMigration, 'schema_version = 45', 'Migrationsguard Phase 2.46');
requireText(duelResultGraceMigration, 'schema_version = 46', 'Migrationsmarker Phase 2.46');
requireText(botVictoryMigration, 'claim_bot_victory_bonus', 'Serverseitige Bot-Siegpraemie');
requireText(botVictoryMigration, 'bot_victory_claims', 'Doppelbuchungsschutz fuer Bot-Siege');
requireText(botVictoryMigration, 'schema_version = 46', 'Migrationsguard Phase 2.47');
requireText(botVictoryMigration, 'schema_version = 47', 'Migrationsmarker Phase 2.47');
requireText(balanceResyncMigration, 'botVictoryRuns', 'Balance-Sync Phase 2.48');
requireText(balanceResyncMigration, 'begin;', 'Transaktion Phase 2.48');
requireText(botMatchChallengeMigration, 'start_bot_match', 'Serverseitiger Bot-Laufstart');
requireText(botMatchChallengeMigration, 'schema_version = 47', 'Migrationsguard Phase 2.49');
requireText(botMatchChallengeMigration, 'schema_version = 49', 'Migrationsmarker Phase 2.49');
requireText(
  botMatchRetentionMigration,
  'bot_match_retention_count',
  'Anzahl-Grenze fuer offene Bot-Matches',
);
// AUDIT_2026-09-05_REAUDIT, Befund 3: Phase 2.50 raeumt bewusst NACH Anzahl
// auf. Eine wieder eingefuehrte Altersgrenze wuerde einen offline gewonnenen
// Bot-Sieg erneut durch blossen Zeitablauf verfallen lassen.
if (/started_at\s*<\s*now\(\)\s*-\s*interval/.test(botMatchRetentionMigration)) {
  failures.push(
    'Phase 2.50: offene Bot-Matches duerfen nicht nach Alter geloescht werden (nur nach Anzahl)',
  );
}
requireText(botMatchRetentionMigration, 'schema_version = 49', 'Migrationsguard Phase 2.50');
requireText(botMatchRetentionMigration, 'schema_version = 50', 'Migrationsmarker Phase 2.50');

/*
 * Jeder Abschnitt, den eine SQL-Funktion aus `balance_config()` liest, muss in
 * der GELTENDEN Fassung dieser Konfiguration stehen - also in der letzten
 * Migration, die sie definiert.
 *
 * Phase 2.52 lief einmal ohne ihren eigenen `runBonus`-Abschnitt: Der Sync
 * schrieb damals fest nach `phase_2_14`, waehrend `phase_2_51` die geltende
 * Fassung trug. `run_bonus()` fand seinen Abschnitt nicht und lieferte stumm
 * null - der Client zeigte eine Praemie, die kein Konto je erreichte, und die
 * Plausibilitaetsdecke rechnete mit null gegen einen Punktestand, der die
 * Praemie enthaelt. Ein fehlender Abschnitt faellt zur Laufzeit nicht auf,
 * weil `->` auf NULL laeuft statt zu werfen; deshalb prueft es dieses Gate.
 */
const balanceConfigDateien = readdirSync(sqlDir)
  .filter((name) => /^phase_2_\d+_.*\.sql$/.test(name))
  .filter((name) =>
    readFileSync(resolve(sqlDir, name), 'utf8').includes(
      'create or replace function public.balance_config',
    ),
  )
  .sort((a, b) => Number(/^phase_2_(\d+)_/.exec(a)[1]) - Number(/^phase_2_(\d+)_/.exec(b)[1]));
const geltendeBalanceConfig = balanceConfigDateien[balanceConfigDateien.length - 1];
const geltenderConfigText = readFileSync(resolve(sqlDir, geltendeBalanceConfig), 'utf8');

const gelesenePfade = new Set();
for (const file of readdirSync(sqlDir).filter((name) => /^phase_2_\d+_.*\.sql$/.test(name))) {
  const content = readFileSync(resolve(sqlDir, file), 'utf8');
  for (const match of content.matchAll(/cfg->'([a-zA-Z]+)'/g)) gelesenePfade.add(match[1]);
}
/*
 * Abschnitte, deren letzter Leser von einer spaeteren Migration entfernt
 * wurde. `worldStars` las nur `progress_world_star_is_valid` (Phase 2.71);
 * Phase 2.75 loescht die Funktion und ersetzt `progress_achievement_rank`
 * ohne Sternzweig. Die Ausnahme gilt nur, solange 2.75 die Funktion
 * tatsaechlich loescht (Pruefung unten).
 */
const entfalleneAbschnitte = new Set(['worldStars']);
for (const abschnitt of gelesenePfade) {
  if (entfalleneAbschnitte.has(abschnitt)) continue;
  if (!geltenderConfigText.includes(`"${abschnitt}"`)) {
    failures.push(
      `${geltendeBalanceConfig}: geltende balance_config() kennt den Abschnitt ` +
        `"${abschnitt}" nicht, den eine SQL-Funktion liest - npm run balance:sync`,
    );
  }
}

/*
 * AUDIT_2026-09-05, Befund 1: In phase_2_30 hiess eine PL/pgSQL-Variable wie
 * die Ergebnisspalte von `jsonb_array_elements_text`. PostgreSQL bricht das
 * zur Laufzeit mit 42702 ab - die Funktion war fuer JEDES Profil unaufrufbar,
 * und dieses Gate blieb trotzdem gruen, weil es nur Textfragmente sucht.
 *
 * Diese Pruefung ist die kleinstmoegliche Abhilfe ohne Datenbank: Eine
 * `declare`-Variable, die genauso heisst wie eine unqualifizierte
 * Ergebnisspalte im selben Rumpf, ist immer ein Fehler. Sie ersetzt keinen
 * echten Integrationstest gegen PostgreSQL - siehe
 * docs/ARCHITECTURE.md 9.2.
 */
const AMBIGUOUS_COLUMN_NAMES = ['value', 'key', 'id', 'name'];

/*
 * Geprueft wird nur die JEWEILS LETZTE Definition einer Funktion.
 *
 * Migrationen sind ein Verlauf: `sync_profile_cosmetics` trug diesen Fehler
 * von Phase 2.15 bis 2.30 und wird in 2.45 korrigiert. Die alten Dateien
 * bleiben unveraendert - was zaehlt, ist die Definition, die am Ende in der
 * Datenbank steht.
 */
const latestDefinition = new Map();
const migrationOrder = readdirSync(sqlDir)
  .filter((name) => name.endsWith('.sql'))
  .sort((a, b) => {
    const phase = (name) => {
      const match = /^phase_2_(\d+)_/.exec(name);
      return match ? Number(match[1]) : -1;
    };
    return phase(a) - phase(b) || a.localeCompare(b);
  });

for (const file of migrationOrder) {
  const content = readFileSync(resolve(sqlDir, file), 'utf8').toLowerCase();
  // Jeden Funktionsrumpf einzeln fassen: eine Datei definiert oft mehrere.
  const pattern = /create or replace function\s+(public\.[a-z_]+)\s*\(([\s\S]*?)\n\$\$;/g;
  let match;
  while ((match = pattern.exec(content)) !== null) {
    latestDefinition.set(match[1], { file, body: match[2] });
  }
}

for (const [functionName, { file, body }] of latestDefinition) {
  for (const name of AMBIGUOUS_COLUMN_NAMES) {
    const declared = new RegExp(
      String.raw`^\s*${name}\s+(text|jsonb|integer|bigint|numeric)\b`,
      'm',
    );
    const usedAsColumn = new RegExp(String.raw`select\s+${name}\s+from\s+jsonb_`, 'm');
    if (declared.test(body) && usedAsColumn.test(body)) {
      failures.push(
        `${file}: ${functionName} - Variable "${name}" kollidiert mit einer ` +
          'Ergebnisspalte (PostgreSQL 42702)',
      );
    }
  }
}

const migrationFiles = readdirSync(sqlDir).filter((name) =>
  /^phase_2_(2[89]|[3-8][0-9])_.*\.sql$/.test(name),
);
for (const file of migrationFiles) {
  const content = readFileSync(resolve(sqlDir, file), 'utf8').toLowerCase();
  if (!content.includes('begin;') || !content.includes('commit;')) {
    failures.push(`${file}: Migration muss BEGIN/COMMIT enthalten`);
  }
}

requireText(verification, 'daily_key', 'Live-Verifikation Tagesbonus');
requireText(verification, 'upsert_save', 'Live-Verifikation Save-CAS');
requireText(verification, 'duel_rooms', 'Live-Verifikation Duell');
requireText(migrationVerification, 'schema_version', 'Live-Verifikation Migrationsmarker');
requireText(migrationVerification, 'schema_version = 72', 'Live-Verifikation Phase 2.72');
// Der Abgleich mit `BACKEND_SCHEMA_VERSION` des Web-Clients entfiel mit dem
// Web-Code (ADR-0050); die App liest den Marker nicht.
requireText(rewardCodeCoreMigration, 'reward_codes', 'Reward-Code-Katalog');
requireText(rewardCodeCoreMigration, 'reward_redemptions', 'Reward-Einloesbelege');
requireText(rewardCodeCoreMigration, 'reward_code_attempts', 'Reward-Rate-Limits');
requireText(rewardCodeCoreMigration, 'redeem_reward_code_internal', 'Interne Reward-Einloesung');
requireText(
  rewardCodeCoreMigration,
  "auth.role() is distinct from 'service_role'",
  'Reward-Service-Role-Gate',
);
requireText(rewardCodeCoreMigration, 'schema_version = 58', 'Migrationsmarker Phase 2.58');
requireText(
  rewardCodeAdminMigration,
  'admin_create_reward_campaign_internal',
  'Admin-Kampagnenerzeugung',
);
requireText(rewardCodeAdminMigration, 'admin_create_reward_codes_internal', 'Admin-Codepruefwerte');
requireText(rewardCodeAdminMigration, 'schema_version = 59', 'Migrationsmarker Phase 2.59');
requireText(boostedRunsMigration, 'boost_run_attempts', 'Bonuslaufversuche');
requireText(boostedRunsMigration, 'start_boosted_run_internal', 'Bonuslaufstart');
requireText(boostedRunsMigration, 'finish_boosted_run_internal', 'Bonuslauffinish');
requireText(boostedRunsMigration, 'finish_fingerprint', 'Bonuslauf-Replay-Schutz');
requireText(boostedRunsMigration, 'schema_version = 60', 'Migrationsmarker Phase 2.60');
requireText(completionBonusMigration, "bonus_cfg->'completion'", 'Garantierter Abschlussbonus');
requireText(completionBonusMigration, 'total_collected > 0', 'Abschlussbonus nur mit Relikt');
requireText(completionBonusMigration, 'schema_version = 61', 'Migrationsmarker Phase 2.61');
requireText(boostedCompletionBonusMigration, '"maxScoreRuns": 5.2', 'Hoeherer Punktebonus-Deckel');
requireText(boostedCompletionBonusMigration, '"maxXpRuns": 2.3', 'Hoeherer XP-Bonus-Deckel');
requireText(boostedCompletionBonusMigration, 'schema_version = 62', 'Migrationsmarker Phase 2.62');
requireText(
  duelLobbyContractMigration,
  'duel_invitation_participant_token',
  'Idempotenter Duell-Einladungstoken',
);
requireText(
  duelLobbyContractMigration,
  'get_duel_lobby_state',
  'Serverautoritativer Duell-Lobbystatus',
);
requireText(duelLobbyContractMigration, 'schema_version = 65', 'Migrationsmarker Phase 2.65');
const duelLobbySlotStatesMigration = readFileSync(
  resolve(sqlDir, 'phase_2_66_duel_lobby_slot_states.sql'),
  'utf8',
);
requireText(duelLobbySlotStatesMigration, "'invited'", 'Vierfacher Duell-Slotzustand Phase 2.66');
requireText(duelLobbySlotStatesMigration, "'ready'", 'Bereiter Duell-Slot Phase 2.66');
requireText(duelLobbySlotStatesMigration, 'schema_version = 66', 'Migrationsmarker Phase 2.66');
const endlessMigration = readFileSync(resolve(sqlDir, 'phase_2_67_endless_rounds.sql'), 'utf8');
requireText(endlessMigration, 'submit_endless_round', 'Endlos-Runden-RPC');
requireText(endlessMigration, 'safe_duration_ms <> 30000', 'Endlos-Rundendauer');
requireText(endlessMigration, 'total_talent_ranks > p_round - 1', 'Endlos-Talentgrenze');
requireText(endlessMigration, 'schema_version = 67', 'Migrationsmarker Phase 2.67');
const endlessLeaderboardMigration = readFileSync(
  resolve(sqlDir, 'phase_2_68_endless_leaderboard.sql'),
  'utf8',
);
requireText(endlessLeaderboardMigration, 'get_endless_leaderboard', 'Endlos-Ranglisten-RPC');
requireText(endlessLeaderboardMigration, 'sum(score)', 'Kumulierter Endlos-Checkpoint');
requireText(endlessLeaderboardMigration, 'schema_version = 68', 'Migrationsmarker Phase 2.68');
const endlessCooldownMigration = readFileSync(
  resolve(sqlDir, 'phase_2_69_endless_cooldown.sql'),
  'utf8',
);
requireText(
  endlessCooldownMigration,
  'new.endless_session_id is not null',
  'Endlos-Cooldown-Ausnahme',
);
requireText(endlessCooldownMigration, 'schema_version = 69', 'Migrationsmarker Phase 2.69');
const endlessTotalsMigration = readFileSync(
  resolve(sqlDir, 'phase_2_70_endless_total_points.sql'),
  'utf8',
);
requireText(endlessTotalsMigration, 'total_score bigint', 'Endlos-Gesamtpunkte');
requireText(endlessTotalsMigration, 'schema_version = 70', 'Migrationsmarker Phase 2.70');
const worldStarsMigration = readFileSync(resolve(sqlDir, 'phase_2_71_world_stars.sql'), 'utf8');
requireText(worldStarsMigration, 'progress_world_star_is_valid(', 'Sternpruefung Phase 2.71');
requireText(
  worldStarsMigration,
  'or public.progress_world_star_is_valid(',
  'Sterne im Erfolgsblock von submit_progress_event',
);
requireText(worldStarsMigration, 'schema_version = 71', 'Migrationsmarker Phase 2.71');
const endlessMultiplierMigration = readFileSync(
  resolve(sqlDir, 'phase_2_72_endless_round_multiplier.sql'),
  'utf8',
);
requireText(
  endlessMultiplierMigration,
  'max_plausible_endless_score(',
  'Endlos-Plausibilitaet mit mitgenommener Serie Phase 2.72',
);
requireText(
  endlessMultiplierMigration,
  '* greatest(1, p_round)',
  'Endlos-Punktemultiplikator x Runde Phase 2.72',
);
requireText(
  endlessMultiplierMigration,
  'end * gate.round_number',
  'Endlos-Gate x Runde Phase 2.72',
);
requireText(endlessMultiplierMigration, 'schema_version = 72', 'Migrationsmarker Phase 2.72');
/*
 * Phase 2.75: Tagesauftraege statt Sterne. Textpruefung der tragenden Teile;
 * ob die Rechnung mit dem Client uebereinstimmt, prueft die Selbstpruefung
 * am Ende der Migration erst beim Einspielen.
 */
const dailyMissionsMigration = readFileSync(
  resolve(sqlDir, 'phase_2_75_daily_missions.sql'),
  'utf8',
);
requireText(
  dailyMissionsMigration,
  'drop function if exists public.progress_world_star_is_valid(',
  'Sternpruefung entfernt Phase 2.75',
);
if (dailyMissionsMigration.includes('or public.progress_world_star_is_valid(')) {
  failures.push('Phase 2.75: submit_progress_event darf die Sternpruefung nicht mehr rufen');
}
requireText(
  dailyMissionsMigration,
  'public.progress_daily_mission_is_valid(',
  'Tagesauftraege im Erfolgsblock Phase 2.75',
);
requireText(
  dailyMissionsMigration,
  'public.daily_key_is_plausible(day_key)',
  'Tagesauftraege nur fuer plausible Tage Phase 2.75',
);
requireText(dailyMissionsMigration, "'mission:' || p_day_key", 'Auswahlschluessel Phase 2.75');
requireText(dailyMissionsMigration, '& 4294967295', 'FNV-1a auf 32 Bit Phase 2.75');
requireText(dailyMissionsMigration, '"dailyMissions"', 'Auftragspool in balance_config Phase 2.75');
requireText(dailyMissionsMigration, 'schema_version = 72', 'Migrationsguard Phase 2.75');
if (/set\s+schema_version/.test(dailyMissionsMigration)) {
  failures.push('Phase 2.75: der Strukturmarker bleibt bei 72 (keine Tabellenaenderung)');
}
/*
 * Phase 2.76: Tagesbestenliste. Textpruefung der tragenden Teile: Lesen fuer
 * alle wie die anderen Ranglisten, Tageslauf und Endlos ausgeschlossen,
 * Berlin-Tag, keine Tabellenaenderung. Ob PostgreSQL die Tagesgrenzen so
 * rechnet, prueft die Selbstpruefung am Ende der Migration beim Einspielen.
 */
const dailyLeaderboardMigration = readFileSync(
  resolve(sqlDir, 'phase_2_76_daily_leaderboard.sql'),
  'utf8',
);
requireText(
  dailyLeaderboardMigration,
  'grant execute on function public.get_daily_leaderboard(date, integer) to anon, authenticated;',
  'Tagesbestenliste lesbar wie die anderen Listen Phase 2.76',
);
requireText(
  dailyLeaderboardMigration,
  'revoke execute on function public.daily_leaderboard_window(date) from public, anon, authenticated;',
  'Tagesgrenzen intern Phase 2.76',
);
requireText(
  dailyLeaderboardMigration,
  'and e.daily_key is null',
  'Tageslauf zaehlt nicht Phase 2.76',
);
requireText(
  dailyLeaderboardMigration,
  'and e.endless_session_id is null',
  'Endlos zaehlt nicht Phase 2.76',
);
requireText(dailyLeaderboardMigration, "at time zone 'Europe/Berlin'", 'Berlin-Tag Phase 2.76');
requireText(dailyLeaderboardMigration, 'schema_version = 72', 'Migrationsguard Phase 2.76');
if (/set\s+schema_version/.test(dailyLeaderboardMigration)) {
  failures.push('Phase 2.76: der Strukturmarker bleibt bei 72 (keine Tabellenaenderung)');
}
/*
 * Phase 2.73: Konto loeschen (Apple 5.1.1(v)). Geprueft wird, was ein
 * Textvergleich leisten kann: Rechte, Admin-Schutz, die Loeschreihenfolge
 * vor den ON-DELETE-RESTRICT-Bezuegen und dass der Marker bei 72 bleibt.
 * Die Kopplung an das Web ist seit ADR-0050 weg; eine neue Migration darf
 * den Marker wieder hochziehen.
 * Ob PostgreSQL die Kaskade wirklich durchlaeuft, zeigt erst der Probelauf
 * gegen eine Datenbank (supabase/verify_account_deletion.sql).
 */
const accountDeletionMigration = readFileSync(
  resolve(sqlDir, 'phase_2_73_delete_own_account.sql'),
  'utf8',
);
const accountDeletionVerification = readFileSync(
  resolve(sqlDir, 'verify_account_deletion.sql'),
  'utf8',
);
requireText(
  accountDeletionMigration,
  'create or replace function public.delete_own_account()',
  'Konto-Loeschfunktion Phase 2.73',
);
requireText(accountDeletionMigration, 'security definer', 'Konto-Loeschung als SECURITY DEFINER');
requireText(
  accountDeletionMigration,
  'set search_path = public',
  'Konto-Loeschung mit search_path',
);
requireText(
  accountDeletionMigration,
  'revoke execute on function public.delete_own_account() from public, anon;',
  'Konto-Loeschung nicht fuer anon',
);
requireText(
  accountDeletionMigration,
  'grant execute on function public.delete_own_account() to authenticated;',
  'Konto-Loeschung fuer authenticated',
);
requireText(accountDeletionMigration, 'uid uuid := auth.uid();', 'Konto-Loeschung nur fuer sich');
requireText(
  accountDeletionMigration,
  "raise exception 'Admin-Konten werden nicht in der App geloescht'",
  'Admin-Schutz der Konto-Loeschung',
);
requireText(
  accountDeletionMigration,
  'delete from auth.users where id = uid;',
  'Anmeldung wird mitgeloescht',
);
requireText(
  accountDeletionMigration,
  'delete from public.scores where player_id = uid;',
  'Bestenliste ohne Fremdschluessel',
);
requireText(
  accountDeletionMigration,
  "set status = 'disabled', redeemed_by = null",
  'Eingeloeste Codes vor der Check-Verletzung bewahren',
);
requireText(accountDeletionMigration, 'schema_version = 72', 'Migrationsguard Phase 2.73');
if (/set\s+schema_version/.test(accountDeletionMigration)) {
  failures.push('Phase 2.73: der Strukturmarker muss bei 72 bleiben (Web-Schemaerwartung)');
}
// RESTRICT prueft sofort: Versuche vor Boosts, Boosts vor Einloesungen.
const deletionOrder = [
  'delete from public.boost_run_attempts',
  'delete from public.profile_boosts',
  'delete from public.profile_run_effect_boosts',
  'delete from public.reward_redemptions',
  'delete from public.profiles',
  'delete from auth.users',
];
const deletionPositions = deletionOrder.map((fragment) =>
  accountDeletionMigration.indexOf(fragment),
);
if (
  deletionPositions.some((position) => position < 0) ||
  deletionPositions.some((position, index) => index > 0 && position < deletionPositions[index - 1])
) {
  failures.push(
    `Phase 2.73: Loeschreihenfolge muss ${deletionOrder.join(' -> ')} sein (ON DELETE RESTRICT)`,
  );
}
requireText(
  accountDeletionVerification,
  "to_regprocedure('public.delete_own_account()')",
  'Live-Verifikation Konto-Loeschung',
);
/*
 * Phase 2.78: Anmeldung mit Apple und Google. Umbenennen schreibt die
 * Adresse nur noch bei Name+PIN-Konten um; Rechte und Marker wie gehabt.
 * Ob die Bedingung jedes echte Name+PIN-Konto trifft, prueft die
 * Selbstpruefung der Migration beim Einspielen.
 */
const socialLoginMigration = readFileSync(resolve(sqlDir, 'phase_2_78_social_login.sql'), 'utf8');
requireText(
  socialLoginMigration,
  'create or replace function public.update_profile_identity(p_name text)',
  'Umbenennen neu gefasst Phase 2.78',
);
requireText(
  socialLoginMigration,
  "coalesce(u.encrypted_password, '') <> ''",
  'Name+PIN am Passwort erkannt Phase 2.78',
);
requireText(
  socialLoginMigration,
  "i.provider = 'email'",
  'Name+PIN an der email-Identitaet erkannt Phase 2.78',
);
requireText(
  socialLoginMigration,
  'if pin_login and current_email is not null',
  'Adresse nur bei Name+PIN umschreiben Phase 2.78',
);
requireText(
  socialLoginMigration,
  'revoke execute on function public.update_profile_identity(text) from public, anon;',
  'Umbenennen nicht fuer anon Phase 2.78',
);
requireText(
  socialLoginMigration,
  'grant execute on function public.update_profile_identity(text) to authenticated;',
  'Umbenennen fuer authenticated Phase 2.78',
);
requireText(
  socialLoginMigration,
  "u.raw_user_meta_data ? 'alias'",
  'Selbstpruefung gegen echte Konten Phase 2.78',
);
requireText(socialLoginMigration, 'schema_version = 72', 'Migrationsguard Phase 2.78');
if (/set\s+schema_version/.test(socialLoginMigration)) {
  failures.push('Phase 2.78: der Strukturmarker bleibt bei 72 (keine Tabellenaenderung)');
}
const rewardCodePresetMigration = readFileSync(
  resolve(sqlDir, 'phase_2_63_reward_code_preset_grants.sql'),
  'utf8',
);
requireText(rewardCodePresetMigration, 'schema_version = 63', 'Migrationsmarker Phase 2.63');
requireText(rewardCodePresetMigration, 'run_effect_boost', 'Effektcode-Vertrag Phase 2.63');
requireText(rewardCodePresetMigration, 'shop_god_mode', 'Shop-God-Modus Phase 2.63');
const rewardEffectRunMigration = readFileSync(
  resolve(sqlDir, 'phase_2_64_reward_effect_run_start.sql'),
  'utf8',
);
requireText(rewardEffectRunMigration, 'start_reward_effect_run_internal', 'Effektstart Phase 2.64');
requireText(rewardEffectRunMigration, 'schema_version = 64', 'Migrationsmarker Phase 2.64');
const progressEventJsonbMigration = readFileSync(
  resolve(sqlDir, 'phase_2_54_progress_event_jsonb.sql'),
  'utf8',
);
requireText(progressEventJsonbMigration, 'to_jsonb(valid_achievement_ids)', 'Laufbeleg als JSONB');
requireText(progressEventJsonbMigration, 'schema_version = 54', 'Migrationsmarker Phase 2.54');
requireText(
  progressEventJsonbMigration,
  'from public, anon, authenticated',
  'Interner Fortschrittsimport bleibt gesperrt',
);
/*
 * Phase 2.79: Duell-Einladung per Push. Geprueft werden Rechte (anon nichts,
 * Versand nur service_role), die serverseitige Frist, das Stornierverbot und
 * der Gleichlauf der Zahlen mit `DuelPushConfig.swift` - beide Seiten kennen
 * Frist, Limits, Nachtruhe und Ersatz-Zeitzone, und eine Aenderung auf nur
 * einer Seite liesse Countdown und Server auseinanderlaufen. Ob PostgreSQL
 * die Regeln so rechnet, prueft die Selbstpruefung beim Einspielen.
 */
const duelPushMigration = readFileSync(resolve(sqlDir, 'phase_2_79_duel_push.sql'), 'utf8');
const duelPushConfig = readFileSync(
  resolve(root, 'native/IsiHuntCore/Sources/IsiHuntCore/Config/DuelPushConfig.swift'),
  'utf8',
);
const duelPushRules = readFileSync(
  resolve(root, 'native/IsiHuntCore/Sources/IsiHuntCore/Duel/DuelPushRules.swift'),
  'utf8',
);
const duelPushFunction = readFileSync(resolve(sqlDir, 'functions/duel-push/apns.ts'), 'utf8');
requireText(duelPushMigration, 'schema_version = 72', 'Migrationsguard Phase 2.79');
if (/set\s+schema_version/.test(duelPushMigration)) {
  failures.push('Phase 2.79: der Strukturmarker bleibt bei 72');
}
for (const signature of [
  'get_duel_list_membership()',
  'set_duel_list_membership(boolean)',
  'register_duel_push_device(text, text, text, text)',
  'unregister_duel_push_device(text)',
  'invite_random_duel_opponent(text, uuid)',
  'invite_duel_player_by_push(text, text)',
  'get_duel_push_invitation(uuid)',
  'cancel_duel_invitation(uuid)',
]) {
  requireText(
    duelPushMigration,
    `revoke execute on function public.${signature} from public, anon;`,
    `Phase 2.79 ${signature} nicht fuer anon`,
  );
  requireText(
    duelPushMigration,
    `grant execute on function public.${signature} to authenticated;`,
    `Phase 2.79 ${signature} fuer authenticated`,
  );
}
for (const signature of [
  'claim_duel_push_delivery(uuid, uuid)',
  'report_duel_push_delivery(uuid, jsonb)',
]) {
  requireText(
    duelPushMigration,
    `revoke execute on function public.${signature} from public, anon, authenticated;`,
    `Phase 2.79 ${signature} nicht fuer Konten`,
  );
  requireText(
    duelPushMigration,
    `grant execute on function public.${signature} to service_role;`,
    `Phase 2.79 ${signature} fuer service_role`,
  );
}
if (/grant[^;]*\bto\s+anon\b/i.test(duelPushMigration)) {
  failures.push('Phase 2.79: anon bekommt nichts (Phase 2.77)');
}
for (const table of ['duel_list_members', 'duel_push_devices', 'duel_push_invitations']) {
  requireText(
    duelPushMigration,
    `alter table public.${table} enable row level security;`,
    `Phase 2.79 RLS ${table}`,
  );
  requireText(
    duelPushMigration,
    `revoke all on public.${table} from public, anon, authenticated;`,
    `Phase 2.79 kein Tabellenzugriff ${table}`,
  );
}
requireText(
  duelPushMigration,
  "auth.role() is distinct from 'service_role'",
  'Phase 2.79 Versand nur ueber service_role',
);
requireText(
  duelPushMigration,
  'set expires_at = push_expires_at',
  'Phase 2.79 Frist auf der Einladung selbst (accept prueft sie serverseitig)',
);
requireText(
  duelPushMigration,
  "raise exception 'Die Einladung laeuft noch'",
  'Phase 2.79 kein Stornieren waehrend der Frist',
);
requireText(duelPushMigration, 'for update of m skip locked', 'Phase 2.79 Limits unter Sperre');
requireText(
  duelPushMigration,
  'pi.search_id = p_search_id',
  'Phase 2.79 niemand zweimal in derselben Suche',
);

// Gleichlauf der Zahlen: JSON aus `duel_push_settings()` gegen die Swift-Config.
const settingsMatch =
  /create or replace function public\.duel_push_settings\(\)[\s\S]*?'(\{[\s\S]*?\})'::jsonb/.exec(
    duelPushMigration,
  );
let pushSettings = null;
try {
  pushSettings = settingsMatch ? JSON.parse(settingsMatch[1]) : null;
} catch {
  pushSettings = null;
}
if (!pushSettings) {
  failures.push('Phase 2.79: duel_push_settings() ist nicht lesbar');
} else {
  const swiftNumber = (name) => {
    const match = new RegExp(String.raw`static let ${name} = (\d+)\b`).exec(duelPushConfig);
    return match ? Number(match[1]) : null;
  };
  const swiftTime = (name) => {
    const match = new RegExp(
      String.raw`static let ${name} = ReminderTime\(hour: (\d+), minute: (\d+)\)`,
    ).exec(duelPushConfig);
    return match ? { hour: Number(match[1]), minute: Number(match[2]) } : null;
  };
  const pairs = [
    ['answerWindowSeconds', swiftNumber('answerWindowSeconds')],
    ['maxInvitesPerRecipientPerDay', swiftNumber('maxInvitesPerRecipientPerDay')],
    ['maxInvitesPerChallengerPerDay', swiftNumber('maxInvitesPerChallengerPerDay')],
    ['maxDevicesPerAccount', swiftNumber('maxDevicesPerAccount')],
    ['quietStartHour', swiftTime('quietStart')?.hour],
    ['quietEndHour', swiftTime('quietEnd')?.hour],
  ];
  for (const [key, swiftValue] of pairs) {
    if (pushSettings[key] !== swiftValue) {
      failures.push(
        `Phase 2.79: ${key} = ${pushSettings[key]} in SQL, ${swiftValue} in DuelPushConfig.swift`,
      );
    }
  }
  // Der Server rechnet die Nachtruhe in vollen Stunden.
  for (const name of ['quietStart', 'quietEnd']) {
    if (swiftTime(name)?.minute !== 0) {
      failures.push(`Phase 2.79: DuelPushConfig.${name} muss auf volle Stunde fallen`);
    }
  }
  const fallback = /static let fallbackTimeZone = "([^"]+)"/.exec(duelPushConfig)?.[1];
  if (pushSettings.fallbackTimeZone !== fallback) {
    failures.push(
      `Phase 2.79: Ersatz-Zeitzone ${pushSettings.fallbackTimeZone} in SQL, ${fallback} in Swift`,
    );
  }
}
// Meldungen, an denen die App ihre Allowlist festmacht.
for (const message of [
  'Gerade ist niemand aus der Duell-Liste erreichbar',
  'Spieler ist gerade nicht erreichbar',
  'Die Einladung laeuft noch',
]) {
  requireText(duelPushMigration, message, 'Phase 2.79 Servermeldung');
  requireText(duelPushRules, `"${message}"`, 'DuelPushRules.Message');
}
// Kennungen der Mitteilung: App und Edge-Funktion muessen dieselben nennen.
for (const [swiftName, value] of [
  ['categoryIdentifier', /export const categoryIdentifier = '([^']+)'/.exec(duelPushFunction)?.[1]],
  ['payloadKind', /export const payloadKind = '([^']+)'/.exec(duelPushFunction)?.[1]],
]) {
  if (!value || !duelPushConfig.includes(`static let ${swiftName} = "${value}"`)) {
    failures.push(`Phase 2.79: ${swiftName} weicht zwischen App und duel-push ab`);
  }
}

/*
 * Phase 2.80: Abgebrochene Apple-/Google-Anmeldungen. Die Loeschung haengt an
 * einer einzigen strengen Bedingung (kein Profil, kein Passwort, nur
 * apple/google). Faellt eine dieser Klauseln weg, koennte ein echtes Konto
 * verschwinden - deshalb steht jede hier einzeln. Der taegliche Lauf und die
 * Bedingung selbst sind fuer Konten nicht aufrufbar.
 */
const abandonedSignupMigration = readFileSync(
  resolve(sqlDir, 'phase_2_80_abandoned_social_signups.sql'),
  'utf8',
);
requireText(abandonedSignupMigration, 'schema_version = 72', 'Migrationsguard Phase 2.80');
if (/set\s+schema_version/.test(abandonedSignupMigration)) {
  failures.push('Phase 2.80: der Strukturmarker bleibt bei 72');
}
for (const [text, label] of [
  ['not exists (select 1 from public.profiles p where p.id = p_user_id)', 'nur ohne Profil'],
  ["coalesce(u.encrypted_password, '') <> ''", 'nie mit Passwort (Name+PIN)'],
  ["i.provider not in ('apple', 'google')", 'nur Apple/Google-Identitaeten'],
  ["interval '1 day'", 'Aufraeumen erst nach einem Tag'],
  [
    'revoke execute on function public.abandon_social_signup() from public, anon;',
    'Abbruch nicht fuer anon',
  ],
  [
    'grant execute on function public.abandon_social_signup() to authenticated;',
    'Abbruch fuer authenticated',
  ],
  [
    'revoke execute on function public.purge_abandoned_social_signups() from public, anon, authenticated;',
    'Aufraeumen nicht fuer Konten',
  ],
  [
    'revoke execute on function public.is_abandoned_social_signup(uuid) from public, anon, authenticated;',
    'Bedingung nicht fuer Konten',
  ],
]) {
  requireText(abandonedSignupMigration, text, `Phase 2.80 ${label}`);
}
if (/grant[^;]*\bto\s+anon\b/i.test(abandonedSignupMigration)) {
  failures.push('Phase 2.80: anon bekommt nichts (Phase 2.77)');
}
const socialLoginSource = readFileSync(
  resolve(root, 'native/IsiHuntCore/Sources/IsiHuntCore/Account/SocialLogin.swift'),
  'utf8',
);
requireText(
  socialLoginSource,
  'abandonFunction = "abandon_social_signup"',
  'Phase 2.80 App ruft abandon_social_signup',
);

if (failures.length > 0) {
  console.error('SQL-Vertragspruefung fehlgeschlagen:');
  for (const failure of failures) console.error(`- ${failure}`);
  process.exitCode = 1;
} else {
  console.log(
    `SQL-Vertrag OK: ${migrationFiles.length} transaktionale Integrity-Migration geprueft.`,
  );
}
