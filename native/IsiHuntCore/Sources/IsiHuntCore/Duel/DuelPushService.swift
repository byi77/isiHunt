import Foundation

/// Netz der Push-Einladung: RPCs aus Phase 2.79 und die Edge-Funktion
/// `duel-push`, die die Mitteilung an APNs schickt.
///
/// Eigenes Protokoll statt `DuelBackend`: Die Edge-Funktion laeuft ueber den
/// Funktions-Zugang des Kontos, die RPCs ueber die Duell-Verbindung. Die App
/// steckt beides zusammen, der Demo-Server und die Tests bauen beides nach.
public protocol DuelPushBackend: Sendable {
    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON
    func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse
}

/// Ergebnis des Versand-Anstosses.
public enum DuelPushDelivery: Sendable, Equatable {
    /// So viele Geraete hat APNs angenommen (zugestellt ist damit nichts).
    case sent(devices: Int)
    /// Der Server hat nicht verschickt und sagt warum (schon verschickt,
    /// nicht mehr offen, nicht eingerichtet) - kein Fehler des Herausforderers.
    case skipped(reason: String)
    case failed(DuelFailure)
}

/// Aufrufe rund um Duell-Liste, Geraete-Token und Push-Einladung. Wie
/// `DuelService`: nie werfen, Frist je Aufruf, Ergebnisobjekt.
public actor DuelPushService {
    private let backend: DuelPushBackend
    private let timeoutMs: Double
    private let pause: @Sendable (Double) async -> Void

    public init(
        backend: DuelPushBackend, timeoutMs: Double = AccountConfig.backendTimeoutMs,
        pause: @escaping @Sendable (Double) async -> Void = { ms in
            try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, ms) * 1_000_000))
        }
    ) {
        self.backend = backend
        self.timeoutMs = timeoutMs
        self.pause = pause
    }

    private func perform<T: Sendable>(
        _ request: DuelRules.Call, _ parse: (RawJSON) -> Result<T, DuelFailure>
    ) async -> Result<T, DuelFailure> {
        let backend = self.backend
        do {
            let data = try await withDeadline(ms: timeoutMs) {
                try await backend.rpc(request.function, params: request.params)
            }
            return parse(data)
        } catch {
            return .failure(DuelService.failure(error))
        }
    }

    // MARK: - Duell-Liste

    public func membership() async -> Result<DuelListMembership, DuelFailure> {
        await perform(DuelPushRules.membership, DuelPushRules.parseMembership)
    }

    public func setMembership(_ optedIn: Bool) async -> Result<DuelListMembership, DuelFailure> {
        await perform(DuelPushRules.setMembership(optedIn), DuelPushRules.parseMembership)
    }

    // MARK: - Geraete-Token

    public func registerDevice(token: String, environment: String, appVersion: String, timeZone: String) async
        -> Result<Void, DuelFailure>
    {
        guard DuelPushRules.isDeviceToken(token) else { return .failure(DuelFailure(.invalidInput)) }
        return await perform(DuelPushRules.registerDevice(
            token: token, environment: environment, appVersion: appVersion, timeZone: timeZone)) { _ in .success(()) }
    }

    /// Vor dem Abmelden: Das Token soll nicht beim alten Konto bleiben,
    /// sonst kaemen dessen Einladungen auf ein Geraet, auf dem jemand
    /// anderes spielt. Deshalb mit Wiederholung nach Funkloch. Eine Absage
    /// des Servers wird nicht wiederholt - sie faellt beim naechsten Versuch
    /// gleich aus.
    public func unregisterDevice(token: String) async -> Result<Void, DuelFailure> {
        guard DuelPushRules.isDeviceToken(token) else { return .success(()) }
        var last = DuelFailure(.offline)
        let delays = DuelPushConfig.unregisterRetryDelaysMs
        for attempt in 0...delays.count {
            if attempt > 0 { await pause(delays[attempt - 1]) }
            switch await perform(DuelPushRules.unregisterDevice(token: token), { _ in .success(()) }) {
            case .success: return .success(())
            case .failure(let failure):
                if failure.kind == .rejected { return .failure(failure) }
                last = failure
            }
        }
        return .failure(last)
    }

    // MARK: - Einladen und warten

    public func inviteRandom(worldId: String, searchId: String) async -> Result<CreatedDuelPushInvitation, DuelFailure> {
        await perform(DuelPushRules.inviteRandom(worldId: worldId, searchId: searchId), DuelPushRules.parseCreated)
    }

    public func invite(worldId: String, playerName: String) async -> Result<CreatedDuelPushInvitation, DuelFailure> {
        let target = PlayerName.sanitize(playerName)
        guard !target.isEmpty else { return .failure(DuelFailure(.invalidInput, DuelRules.Message.invalidPlayerName)) }
        return await perform(DuelPushRules.invite(worldId: worldId, playerName: target), DuelPushRules.parseCreated)
    }

    /// Stand der Einladung. Der Server schliesst sie dabei ab, sobald die
    /// Frist um ist - mit derselben Sperre wie das Annehmen, damit eine
    /// Annahme in letzter Sekunde nicht verloren geht.
    public func state(invitationId: String) async -> Result<DuelPushInvitationState, DuelFailure> {
        await perform(DuelPushRules.invitationState(id: invitationId), DuelPushRules.parseState)
    }

    /// Stoesst den Versand an. Der Server prueft selbst, ob die Einladung
    /// dem Aufrufer gehoert und noch offen ist, und verschickt hoechstens
    /// einmal - ein Wiederholversuch kann also nicht doppelt klingeln.
    public func deliver(invitationId: String) async -> DuelPushDelivery {
        let backend = self.backend
        var last = DuelFailure(.offline)
        let delays = DuelPushConfig.deliveryRetryDelaysMs
        for attempt in 0...delays.count {
            if attempt > 0 { await pause(delays[attempt - 1]) }
            do {
                let response = try await withDeadline(ms: timeoutMs) {
                    try await backend.invokeFunction(DuelPushConfig.deliveryFunction,
                                                     body: [DuelPushConfig.payloadInvitationKey: .string(invitationId)])
                }
                if response.isSuccess, let fields = response.body?.fields, case .bool(true)? = fields["ok"] {
                    return .sent(devices: Int(RawJSON.toNumber(fields["devices"])))
                }
                if DuelPushRules.deliveryIsRetryable(response) {
                    last = DuelFailure(.offline, "HTTP \(response.status)")
                    continue
                }
                return .skipped(reason: response.body?.fields["reason"]?.stringValue ?? "HTTP \(response.status)")
            } catch {
                let failure = DuelService.failure(error)
                if failure.kind == .notConfigured { return .failed(failure) }
                last = failure
            }
        }
        return .failed(last)
    }
}
