import Foundation

/// Die Serveraufrufe des Wartungsbereichs - Port von `fetchAdminDashboard`,
/// `adminBoostUser`, `adminResetUser` und `createAdminRewardCodes` aus
/// `CloudSystem.ts` mit denselben Funktionen und Parametern.
///
/// Berechtigt ist allein der Server: Jede Funktion prueft `profiles.is_admin`
/// und wirft sonst "Wartungsrechte erforderlich". Die App kann das Feld nicht
/// selbst lesen (Phase 2.27 entzog `authenticated` den Lesezugriff auf
/// `profiles`); sie erfaehrt es erst aus dieser Absage.
public final class AdminService: Sendable {
    private let backend: AccountBackend
    private let timeoutMs: Double
    private let nowMs: @Sendable () -> Double

    public init(backend: AccountBackend, timeoutMs: Double = AccountConfig.backendTimeoutMs,
                nowMs: @escaping @Sendable () -> Double = { Date().timeIntervalSince1970 * 1_000 })
    {
        self.backend = backend
        self.timeoutMs = timeoutMs
        self.nowMs = nowMs
    }

    private func call<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withDeadline(ms: timeoutMs, operation)
    }

    // MARK: Statistik

    /// `.success(nil)`, wenn der Server antwortet, die Antwort aber nicht
    /// lesbar ist ("Die Statistikantwort ist unvollstaendig").
    public func dashboard() async -> Result<AdminDashboard?, AdminFailure> {
        let backend = backend
        do {
            let raw = try await call {
                try await backend.rpc(AdminConfig.dashboardFunction,
                                      params: ["p_limit": .number(Double(AdminConfig.dashboardLimit))])
            }
            return .success(AdminRules.normalizeDashboard(raw))
        } catch {
            return .failure(AdminRules.failure(for: error))
        }
    }

    // MARK: Profil-Werkzeuge

    /// Level 50 und 50000 Coins - wie `adminBoostUser(alias)` mit den
    /// Standardwerten. Gibt den normalisierten Alias zurueck.
    public func boost(alias: String) async -> Result<String, AdminFailure> {
        guard let safeAlias = AdminRules.normalizeAlias(alias) else {
            return .failure(AdminFailure(.validation, AdminText.aliasMissing))
        }
        return await profileCall(AdminConfig.boostFunction, alias: safeAlias, params: [
            "p_alias": .string(safeAlias),
            "p_level": .number(Double(AdminConfig.boostLevel)),
            "p_coins": .number(Double(AdminConfig.boostCoins)),
        ])
    }

    /// Profil auf den Anfangszustand - `adminResetUser`.
    public func reset(alias: String) async -> Result<String, AdminFailure> {
        guard let safeAlias = AdminRules.normalizeAlias(alias) else {
            return .failure(AdminFailure(.validation, AdminText.aliasMissing))
        }
        return await profileCall(AdminConfig.resetFunction, alias: safeAlias, params: ["p_alias": .string(safeAlias)])
    }

    private func profileCall(_ function: String, alias: String,
                             params: [String: RawJSON]) async -> Result<String, AdminFailure>
    {
        let backend = backend
        do {
            // Wie das Web: Erfolg ist jede Antwort ohne Fehler - beide
            // Funktionen liefern `true` oder werfen.
            _ = try await call { try await backend.rpc(function, params: params) }
            return .success(alias)
        } catch {
            return .failure(AdminRules.failure(for: error))
        }
    }

    // MARK: Codekampagnen

    /// Anlegen, aktivieren, Codes erzeugen - drei Aufrufe der Edge-Funktion
    /// wie `createAdminRewardCodes`. Die Klartextcodes gibt es nur in dieser
    /// einen Antwort; der Server speichert lediglich ihre HMACs.
    ///
    /// Bricht ein spaeterer Schritt ab, bleibt die Kampagne wie im Web
    /// angelegt bzw. aktiv - die Meldung sagt, wie weit es kam.
    public func createRewardCodes(preset: AdminRewardPreset, count: Int) async -> Result<[String], AdminFailure> {
        guard (AdminConfig.minCodeCount...AdminConfig.maxCodeCount).contains(count),
            let package = AdminRules.packageJSON(preset.package)
        else { return .failure(AdminFailure(.validation, AdminText.invalidPreset)) }
        let now = nowMs()
        guard let startsAt = JSDate.isoString(ms: now),
            let endsAt = JSDate.isoString(ms: now + AdminConfig.campaignDurationMs)
        else { return .failure(AdminFailure(.validation, AdminText.invalidPreset)) }

        let created: FunctionResponse
        do {
            created = try await invoke([
                "action": "createCampaign",
                "name": .string(preset.label),
                "description": .string(preset.description),
                "package": package,
                "startsAt": .string(startsAt),
                "endsAt": .string(endsAt),
                "globalLimit": .number(Double(count)),
                "accountLimit": .number(Double(AdminConfig.campaignAccountLimit)),
            ])
        } catch {
            return .failure(AdminRules.failure(for: error))
        }
        if let failure = Self.sessionFailure(created) { return .failure(failure) }
        guard let campaignId = AdminRules.campaignId(created) else {
            return .failure(AdminFailure(.rejected, AdminText.campaignFailed))
        }

        // Ab hier gibt es die Kampagne schon. Ein Funkloch meldet deshalb den
        // erreichten Stand, nicht nur "kein Internet".
        guard let activated = try? await invoke([
            "action": "setStatus", "campaignId": .string(campaignId),
            "status": .string(AdminConfig.campaignActiveStatus),
        ]), activated.isSuccess else {
            return .failure(AdminFailure(.server, AdminText.activationFailed))
        }

        guard let generated = try? await invoke([
            "action": "generateCodes", "campaignId": .string(campaignId), "count": .number(Double(count)),
        ]), generated.isSuccess else {
            return .failure(AdminFailure(.server, AdminText.generationFailed))
        }
        guard let codes = AdminRules.codes(generated) else {
            return .failure(AdminFailure(.server, AdminText.invalidCodes))
        }
        return .success(codes)
    }

    private func invoke(_ body: [String: RawJSON]) async throws -> FunctionResponse {
        let backend = backend
        return try await call { try await backend.invokeFunction(AdminConfig.campaignFunction, body: body) }
    }

    /// `401 unauthorized` aus der Edge-Funktion: Die Sitzung fehlt - das ist
    /// kein Grund in der Vorlage.
    static func sessionFailure(_ response: FunctionResponse) -> AdminFailure? {
        guard response.status == AdminConfig.unauthorizedStatus else { return nil }
        return AdminFailure(.session, AccountText.sessionLost)
    }
}
