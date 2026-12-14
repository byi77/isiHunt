import Foundation

/// Netzwerk-Duell - Port von `src/config/onlineDuel.ts` samt der Werte, die im
/// Web oben in `NetworkDuelSystem.ts` und in `config/backend.ts` stehen.
///
/// Jede Zahl hier ist Teil des Vertrags mit dem eingefrorenen Web (ADR-0043):
/// Wer sie aendert, spielt nicht mehr im selben Raum wie ein Browser. Die
/// ausfuehrlichen Begruendungen stehen an den TS-Konstanten; hier nur, warum
/// der Wert fuer die App genauso gilt.
public enum OnlineDuelConfig {
    // MARK: Raum und Code

    /// TS `DUEL_ROOM_CODE_LENGTH`.
    public static let roomCodeLength = 6
    /// TS `SYNC_CODE_ALPHABET`: ohne I, L, O - die Ablese-Fehler am Handy
    /// sind dieselben wie beim Sync-Code. Der Server prueft genau dieses
    /// Muster (`^[0-9A-HJKMNP-Z]{6}$`, phase_2_38).
    public static let codeAlphabet: [Character] = Array("0123456789ABCDEFGHJKMNPQRSTUVWXYZ")
    /// TS `DUEL_ROOM_CODE_TTL_MINUTES`.
    public static let roomCodeTtlMinutes = 10
    /// TS `createRoom`: so oft wird bei einer Code-Kollision neu gewuerfelt.
    public static let createRoomAttempts = 3
    /// Postgres `unique_violation` - nur dieser Fehler loest einen neuen Code aus.
    public static let uniqueViolationCode = "23505"
    /// PostgREST "Funktion nicht gefunden": alter Server ohne Lobbyvertrag.
    public static let missingFunctionCode = "PGRST202"
    /// Kennzeichen eines alten Servers in der Fehlermeldung (TS `getDuelLobbyState`).
    public static let missingLobbyContractMarkers = ["get_duel_lobby_state", "does not exist"]
    /// Bytes fuer den Kompatibilitaets-Seed und den Presence-Schluessel der
    /// globalen Lobby (je 32 Hex-Zeichen wie im Web).
    public static let seedByteCount = 16
    public static let presenceKeyByteCount = 16
    /// Teilnehmer-Token: 64 Hex-Zeichen (`/^[a-f0-9]{64}$/i`).
    public static let participantTokenLength = 64
    /// Obergrenze eines Tokens in der Outbox (TS `readPendingDuelResults`).
    public static let outboxTokenMaxLength = 128

    // MARK: Spieler

    /// TS `CHALLENGE_DEFAULT_PLAYER_COUNT` / `CHALLENGE_MAX_PLAYER_COUNT`.
    public static let defaultPlayerCount = ChallengeConfig.defaultPlayerCount
    public static let maxPlayerCount = ChallengeConfig.maxPlayerCount
    /// Mindestgroesse einer Lobby laut `get_duel_lobby_state` (TS-Pruefung).
    public static let minLobbyCapacity = 2
    /// Ab so vielen Spielern darf der Host die Talentphase starten.
    public static let minPlayersToStart = 2
    /// Rematch gibt es nur zu zweit (`request_duel_rematch`, phase_2_38).
    public static let rematchPlayerCount = 2
    /// Slot des Hosts; Gaeste bekommen die naechsten freien.
    public static let hostPlayerIndex = 0
    /// Ersatz-Slot eines Gasts, wenn der Server keinen nennt (TS `joinRoom`).
    public static let fallbackGuestIndex = 1
    /// Ersatz fuer eine fehlende Duell-Generation.
    public static let firstMatchNumber = 1
    /// Ersatz fuer einen unlesbaren Presence-Schluessel bei einer Trennung.
    public static let unknownPlayerIndex = -1

    // MARK: Takte und Fristen

    /// TS `ONLINE_DUEL_INVITATION_TTL_SECONDS`.
    public static let invitationTtlSeconds = 90
    /// TS `ONLINE_DUEL_INVITATION_POLL_INTERVAL_MS`.
    public static let invitationPollIntervalMs: Double = 2_000
    /// TS `ONLINE_DUEL_START_LEAD_MS` - der Server setzt ihn, die App liest nur.
    public static let startLeadMs: Double = 5_000
    /// TS `ONLINE_DUEL_SCORE_BROADCAST_INTERVAL_MS`.
    public static let scoreBroadcastIntervalMs: Double = 400
    /// TS `ONLINE_DUEL_LIVE_STALE_MS`.
    public static let liveStaleMs: Double = 3_000
    /// TS `ONLINE_DUEL_PRESENCE_GRACE_MS`.
    public static let presenceGraceMs: Double = 1_000
    /// TS `ONLINE_DUEL_CLOCK_SYNC_SAMPLES`.
    public static let clockSyncSamples = 3
    /// TS `ONLINE_DUEL_READY_TIMEOUT_MS`.
    public static let readyTimeoutMs: Double = 120_000
    /// TS `ONLINE_DUEL_START_POLL_INTERVAL_MS`.
    public static let startPollIntervalMs: Double = 1_500
    /// TS `ONLINE_DUEL_RESULT_POLL_INTERVAL_MS`.
    public static let resultPollIntervalMs: Double = 3_000
    /// TS `ONLINE_DUEL_RESULT_TIMEOUT_MS`.
    public static let resultTimeoutMs: Double = 120_000
    /// Takt, in dem die Talentphase ihre Restzeit prueft (TS-Timer 250 ms).
    public static let talentDraftTickMs: Double = 250

    // MARK: Ergebnis und Outbox

    /// TS `DUEL_RESULT_RETRY_DELAYS_MS`: Erstversuch plus diese Wiederholungen.
    public static let resultRetryDelaysMs: [Double] = [800, 2_000, 5_000]
    /// TS `DUEL_RESULT_OUTBOX_PREFIX` - derselbe Schluessel wie im Web, damit
    /// die Bedeutung eindeutig bleibt; geteilt wird der Speicher nicht.
    public static let resultOutboxPrefix = "isihunt.duel-results.v1."
    /// Konto-Ersatz im Schluessel ohne Anmeldung.
    public static let resultOutboxAnonymous = "anonymous"
    /// TS `DUEL_RESULT_OUTBOX_MAX`.
    public static let resultOutboxMax = 8

    /// Wertebereich eines Ergebnisses in der Outbox (TS `validDuelResult`) -
    /// dieselben Grenzen prueft `submit_duel_result` (phase_2_46).
    public static let maxResultScore: Double = 10_000_000
    public static let maxResultCombo: Double = 10_000
    public static let maxResultCollected: Double = 632
    public static let minResultDurationMs: Double = 60_000
    public static let maxResultDurationMs: Double = 120_000

    /// TS `PERMANENT_DUEL_RESULT_REJECTIONS` (phase_2_46, Zeilen 124-171):
    /// Nur diese Meldungen nehmen ein Ergebnis aus der Outbox. Alles andere
    /// gilt als wiederholbar (AUDIT_2026-09-05_REAUDIT, Befund 1).
    public static let permanentResultRejections = [
        "Ungueltiges Ergebnisformat",
        "Ergebnis zu gross",
        "Ergebnis unvollstaendig",
        "Ergebnis ausserhalb des Wertebereichs",
        "Ungueltige Rundendauer",
        "Ergebnis nicht plausibel",
        "Ungueltige Reliktstatistik",
        "Reliktstatistik passt nicht zum Ergebnis",
    ]

    // MARK: Anzeige

    /// So viele bereite Spieler zeigt die Lobby (TS `slice(0, 5)`).
    public static let visibleLobbyPlayers = 5
    /// ... und die Einladeliste des Hosts im Raum (TS `slice(0, 4)`).
    public static let visibleRoomInvitePlayers = 4
    /// Live-Zeile im HUD: laengere Namen werden auf ein Zeichen weniger plus
    /// Auslassung gekuerzt (TS `renderOpponentLive`, `> 14`).
    public static let hudNameMaxLength = 14

    // MARK: Realtime

    /// Oeffentlicher Kanal der globalen Bereitschaftslobby.
    public static let lobbyTopic = "duel-lobby"
    /// Trenner im Raumkanal `CODE:SEED` (phase_2_37 `duel_channel_is_authorized`).
    public static let topicSeparator = ":"
}

/// Ereignisnamen auf den Realtime-Kanaelen - exakt die des Web.
public enum DuelEventName {
    public static let ready = "ready"
    public static let talentDraftStart = "talent-draft-start"
    public static let start = "start"
    public static let roundResult = "round-result"
    public static let live = "live"
    public static let playerInfo = "player-info"
    public static let invitation = "duel-invitation"
}
