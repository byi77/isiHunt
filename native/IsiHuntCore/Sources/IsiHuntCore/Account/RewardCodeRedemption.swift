import Foundation

/// Ergebnis einer gelungenen Einloesung.
public struct RewardRedemptionSuccess: Sendable, Equatable {
    public let receipt: RewardRedemptionReceipt
    /// Der Spielstand nach dem Neuladen vom Server - `nil`, wenn das Laden
    /// danach scheiterte. Gutgeschrieben ist trotzdem: Der Server hat
    /// gebucht, der naechste Abgleich holt den Stand.
    public let save: SaveData?
}

/// Belohnungscode einloesen - Port von `RewardCodeScene.redeem`,
/// `RewardCodeSystem.prepareRewardRedemption` und
/// `CloudSystem.redeemRewardCode` mit demselben Aufruf:
///
/// 1. Versuch samt Request-ID ablegen, **bevor** etwas gesendet wird.
/// 2. Outbox hochladen; wartet danach noch etwas, abbrechen.
/// 3. Edge-Funktion `redeem-reward-code` mit `{ code, requestId }`.
/// 4. Erfolg: Ablage raeumen, `get_profile_progress` lesen und wie
///    `SaveSystem.adoptProfileProgress` uebernehmen.
///
/// Warum die Ablage: Geht die Antwort verloren, schickt der naechste Versuch
/// mit demselben Code dieselbe Request-ID. Der Server erkennt sie und
/// liefert den alten Beleg, statt "bereits eingeloest" zu melden
/// (`redeem_reward_code_internal`, Phase 2.58). Ohne sie waere eine
/// Belohnung nach einem Funkloch im falschen Moment weg.
///
/// Alle Gutschriften bucht der Server selbst - Coins, Level, Schiffsteile
/// sofort im Profilstand, Bonusrunden und Laufeffekte als Rechte in
/// `profile_boosts`/`profile_run_effect_boosts`. Die App liest nur nach.
///
/// Abweichungen vom Web:
///
/// - Das Web liest die Absage aus `result.value.data`; supabase-js liefert
///   dort bei einem 4xx-Status aber `null`, die Texte zu `rate_limited` und
///   `already_redeemed` erscheinen also nie. Die App liest den Inhalt der
///   Absage (wie `startRewardEffectRun` im Web es tut) und zeigt sie.
/// - Eine endgueltige Absage raeumt die Ablage; das Web liess sie liegen,
///   und die App wuerde den toten Code sonst bei jedem Oeffnen vorschlagen.
/// - Ohne Netz wird nicht gesendet, der Versuch bleibt aber abgelegt.
public final class RewardCodeRedemption: @unchecked Sendable {
    private let flow: AccountFlow
    private let storage: SaveStorage
    private let makeUuid: @Sendable () -> String
    private let lock = NSLock()

    public init(flow: AccountFlow, storage: SaveStorage,
                makeUuid: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() })
    {
        self.flow = flow
        self.storage = storage
        self.makeUuid = makeUuid
    }

    // MARK: Ablage (RewardCodeSystem.ts)

    /// `encodeURIComponent` laesst diese Zeichen stehen - gleiche Schluessel
    /// wie im Web, auch wenn eine Kennung einmal keine UUID sein sollte.
    private static let uriUnreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")

    static func pendingKey(account: String) -> String {
        RewardCodeConfig.pendingKeyPrefix + (account.addingPercentEncoding(withAllowedCharacters: uriUnreserved) ?? account)
    }

    /// Der abgelegte Versuch dieses Kontos.
    public func pending(account: String) -> PendingRewardRedemption? {
        lock.withLock { readPending(account: account) }
    }

    private func readPending(account: String) -> PendingRewardRedemption? {
        guard let raw = try? storage.read(Self.pendingKey(account: account)),
            let pending = try? JSONDecoder().decode(PendingRewardRedemption.self, from: Data(raw.utf8))
        else { return nil }
        return pending
    }

    /// TS `prepareRewardRedemption`: derselbe Code behaelt seine Request-ID,
    /// ein anderer bekommt eine neue. `nil`, wenn nicht gespeichert werden
    /// konnte - dann wird nicht gesendet, denn ein Versuch ohne gesicherte
    /// ID liesse sich nach verlorener Antwort nicht gefahrlos wiederholen.
    public func prepare(account: String, code: String) -> PendingRewardRedemption? {
        guard !account.isEmpty, let normalized = RewardCodeRules.normalize(code) else { return nil }
        return lock.withLock {
            if let existing = readPending(account: account), existing.code == normalized,
                RewardCodeRules.isRequestId(existing.requestId)
            {
                return PendingRewardRedemption(code: normalized, requestId: existing.requestId)
            }
            let pending = PendingRewardRedemption(code: normalized, requestId: makeUuid())
            guard let data = try? JSONEncoder().encode(pending),
                (try? storage.write(String(decoding: data, as: UTF8.self), for: Self.pendingKey(account: account))) != nil
            else { return nil }
            return pending
        }
    }

    /// TS `clearPendingRewardRedemption`: nur, wenn die ID noch passt - ein
    /// inzwischen anderer Versuch bleibt.
    public func clear(account: String, requestId: String) {
        lock.withLock {
            guard readPending(account: account)?.requestId == requestId else { return }
            try? storage.remove(Self.pendingKey(account: account))
        }
    }

    /// Konto geloescht: Ein abgelegter Code gehoert zu niemandem mehr.
    public func clearAll(account: String) {
        lock.withLock { _ = try? storage.remove(Self.pendingKey(account: account)) }
    }

    // MARK: Einloesen (RewardCodeScene.redeem)

    public func redeem(session: AccountSession, code: String,
                       online: Bool) async -> Result<RewardRedemptionSuccess, AccountFailure>
    {
        let account = session.userId
        guard RewardCodeRules.normalize(code) != nil else {
            return .failure(AccountFailure(.validation, RewardCodeText.codeMissing))
        }
        // Wie `validateRewardRedemptionRequest`: Eine beschaedigte Ablage
        // schickt keine ID, die die Edge-Funktion ohnehin abweist.
        guard let pending = prepare(account: account, code: code), RewardCodeRules.isRequestId(pending.requestId) else {
            return .failure(AccountFailure(.server, RewardCodeText.storageFailed))
        }
        guard online else { return .failure(AccountFailure(.offline, RewardCodeText.offline)) }

        // Wie das Web: Der Server bucht die Belohnung in den Profilstand.
        // Laeufe, die noch warten, sollen vorher dort sein - sonst rechnete
        // der Levelaufstieg aus `minimum_level` mit einem veralteten Stand.
        await flow.sync.flush()
        if flow.outbox.hasPendingData(account: account) {
            return .failure(AccountFailure(.pendingUpload, RewardCodeText.pendingUpload))
        }

        let backend = flow.backend
        let response: FunctionResponse
        do {
            response = try await flow.call {
                try await backend.invokeFunction(RewardCodeConfig.redeemFunction, body: [
                    "code": .string(pending.code),
                    "requestId": .string(pending.requestId),
                ])
            }
        } catch {
            return .failure(Self.transportFailure(for: error))
        }

        switch RewardCodeRules.classify(response) {
        case .redeemed(let receipt):
            clear(account: account, requestId: pending.requestId)
            return .success(RewardRedemptionSuccess(receipt: receipt, save: await reloadProfile()))
        case .finalRejection(let reason):
            clear(account: account, requestId: pending.requestId)
            let text = reason == "already_redeemed" ? RewardCodeText.alreadyRedeemed
                : reason == "unavailable" ? RewardCodeText.unavailable : RewardCodeText.failed
            return .failure(AccountFailure(.rejected, text))
        case .rateLimited:
            return .failure(AccountFailure(.throttled, RewardCodeText.rateLimited))
        case .unauthorized:
            return .failure(AccountFailure(.session, AccountText.sessionLost))
        case .retryable:
            return .failure(AccountFailure(.server, RewardCodeText.retryLater))
        }
    }

    /// Keine Antwort: Der Versuch bleibt abgelegt.
    static func transportFailure(for error: Error) -> AccountFailure {
        switch error as? BackendFailure {
        case .unreachable?: AccountFailure(.offline, RewardCodeText.offline)
        case .timeout?: AccountFailure(.server, RewardCodeText.timeout)
        case .missingSession?: AccountFailure(.session, AccountText.sessionLost)
        case .notConfigured?: AccountFailure(.server, AccountText.notConfigured)
        case .rejected?, .invalidResponse?, nil: AccountFailure(.server, RewardCodeText.retryLater)
        }
    }

    /// Wie das Web nach dem Erfolg: Profil lesen und uebernehmen. Ein Fehler
    /// hier macht die Einloesung nicht ungeschehen.
    private func reloadProfile() async -> SaveData? {
        let backend = flow.backend
        guard let raw = try? await flow.call({ try await backend.rpc("get_profile_progress", params: [:]) }),
            let remote = ProfileSync.normalize(raw)
        else { return nil }
        // Im lokalen Teststand nichts ueberschreiben: Er steht fuer sich und
        // wird nie mit dem Server abgeglichen (`ProgressOutbox.uploadAccount`).
        if flow.saveSystem.isTestProfileActive() { return nil }
        return flow.saveSystem.adoptProfileProgress(remote.data)
    }
}
