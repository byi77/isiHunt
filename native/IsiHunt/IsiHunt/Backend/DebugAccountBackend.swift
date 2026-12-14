#if DEBUG
import Foundation
import IsiHuntCore

/// Nachgebauter Server fuer den Simulator - nur im Debug-Build.
///
/// Warum es den braucht: Der Supabase-Server ist Produktion. Anmeldung,
/// Fehlertexte und Optionen lassen sich damit vorfuehren, ohne ein Konto
/// anzulegen oder eine PIN an den echten Server zu schicken.
///
/// Eingeschaltet per Startargument, z. B.
/// `xcrun simctl launch <Geraet> io.github.byi77.isihunt.native -IsiHuntAccountDemo nameTaken`.
/// Ohne das Argument laeuft auch der Debug-Build gegen den echten Server.
enum AccountDemo: String, CaseIterable {
    /// Abgemeldet, Registrieren-Ansicht (wie beim ersten Start).
    case signUp
    /// Abgemeldet, Anmelden-Ansicht.
    case signIn
    /// Anmelden mit falscher PIN - zeigt den Fehlertext.
    case wrongPin
    /// Registrieren mit vergebenem Namen.
    case nameTaken
    /// Anmelden, aber der Server ist nicht erreichbar.
    case offline
    /// Angemeldet als "nina" mit einem Profil auf dem Server.
    case signedIn
    /// Wie `signedIn`, dazu ein nachgebauter Server, der Laeufe, Boni,
    /// Kosmetik und Talente bucht (Phase 4b). Ein Funkloch entsteht, solange
    /// die Datei `DebugAccountBackend.offlineFlag` im tmp-Ordner der App liegt.
    /// Jeder Aufruf steht in `DebugAccountBackend.rpcLog`.
    case upload
    /// Wie `signedIn`, aber als Admin-Konto: Der Server lehnt
    /// `delete_own_account` ab (Phase 2.73) - zeigt die Fehlermeldung im
    /// Loeschdialog. Die Loeschung selbst fuehren `signedIn` und `upload` vor;
    /// in `upload` gilt dafuer auch das Funkloch.
    case adminDelete
    /// Wie `signedIn`; der Server nimmt jeden neuen Namen an (Profilseite,
    /// Phase 4c) und fuehrt ihn wie `update_profile_identity` nach.
    case rename
    /// Wie `rename`, aber jeder fremde Name ist schon vergeben.
    case renameTaken
    /// Wie `rename`, aber das Geraet gilt beim Umbenennen als offline - der
    /// Name wird vorgemerkt. Beim naechsten Abgleich (Rueckkehr ins Menue
    /// nach der Drossel) bestaetigt ihn der Server.
    case renameOffline
    /// Wie `signedIn`; der Server loest jeden zwoelfstelligen Code ein
    /// (Phase 4c): 500 Coins, Farbe Gold, drei XP-Bonusrunden und fuenf
    /// Laufeffekte - Coins und Farbe stehen danach im Profil. Dieselbe
    /// Request-ID liefert wie `redeem_reward_code_internal` denselben Beleg.
    case codeOk
    /// Jeder Code ist unbekannt (`unavailable`, endgueltig).
    case codeInvalid
    /// Jeder Code wurde schon eingeloest (`already_redeemed`, endgueltig).
    case codeUsed
    /// Der erste Versuch geht im Funkloch verloren, danach wie `codeOk` -
    /// der Code bleibt dazwischen gespeichert, der zweite Versuch traegt
    /// dieselbe Request-ID.
    case codeOffline

    static let argument = "-IsiHuntAccountDemo"

    static var current: AccountDemo? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return nil }
        return AccountDemo(rawValue: arguments[index + 1])
    }

    /// Eingaben, die die Vorfuehrung selbst absendet - so muss niemand eine
    /// PIN in die App tippen.
    var autoSubmit: (alias: String, pin: String)? {
        switch self {
        case .wrongPin, .offline, .nameTaken: (alias: "Nina", pin: "000000")
        case .signUp, .signIn, .signedIn, .upload, .adminDelete, .rename, .renameTaken, .renameOffline,
             .codeOk, .codeInvalid, .codeUsed, .codeOffline: nil
        }
    }

    var startsInSignUp: Bool { self == .signUp || self == .nameTaken }
}

actor DebugAccountBackend: AccountBackend {
    /// Liegt diese Datei im tmp-Ordner der App, ist der Server "nicht
    /// erreichbar" - so laesst sich das Funkloch im Simulator von aussen
    /// schalten (`touch`/`rm` im Datencontainer der App).
    static let offlineFlag = "isihunt-demo-offline"
    /// Protokoll aller Aufrufe, eine Zeile je RPC.
    static let rpcLog = "isihunt-demo-rpc.log"

    private let demo: AccountDemo
    private var stored: AccountSession?
    /// Der Profilstand "auf dem Server".
    private var server: SaveData
    /// Gebuchte Laeufe mit ihrer Punktzahl - der Tagesbonus richtet sich danach.
    private var bookedEvents: [String: Int] = [:]
    private var bookedMatches = Set<String>()
    private var loginBonusDay: String?
    private var nextMatch = 0
    /// Eingeloeste Codes je Request-ID - wie `reward_redemptions`.
    private var redemptions: [String: RawJSON] = [:]
    private var redeemAttempts = 0

    init(demo: AccountDemo) {
        self.demo = demo
        let signedIn: Set<AccountDemo> = [.signedIn, .upload, .adminDelete, .rename, .renameTaken, .renameOffline,
                                          .codeOk, .codeInvalid, .codeUsed, .codeOffline]
        stored = signedIn.contains(demo)
            ? AccountSession(userId: "00000000-0000-4000-8000-000000000001", metadataAlias: "nina",
                             email: "nina@demo.invalid", expiresAt: Date().timeIntervalSince1970 + 3_600)
            : nil
        var profile = SaveData()
        profile.playerName = "Nina"
        profile.level = 12
        profile.coins = 640
        profile.totalRuns = 48
        profile.bestScore = 18_400
        server = profile
    }

    private func pause() async {
        // Kurz warten, damit der Ladezustand sichtbar wird.
        try? await Task.sleep(nanoseconds: 600_000_000)
    }

    func storedSession() async -> AccountSession? { stored }

    func validSession() async throws -> AccountSession {
        guard let stored else { throw BackendFailure.missingSession }
        return stored
    }

    func refreshSession() async throws -> AccountSession {
        try await validSession()
    }

    func signIn(email: String, password: String) async throws -> AccountSession {
        await pause()
        if demo == .offline { throw BackendFailure.unreachable }
        throw BackendFailure.rejected("Invalid login credentials")
    }

    func signUp(email: String, password: String, metadataAlias: String) async throws -> AccountSession? {
        await pause()
        throw BackendFailure.rejected("User already registered")
    }

    func signOut() async throws {
        await pause()
        stored = nil
    }

    // MARK: Nachgebauter Server

    private static var tmp: URL { URL(fileURLWithPath: NSTemporaryDirectory()) }

    private static var isOffline: Bool {
        FileManager.default.fileExists(atPath: tmp.appendingPathComponent(offlineFlag).path)
    }

    private func log(_ line: String) {
        print("[DemoServer] \(line)")
        let url = Self.tmp.appendingPathComponent(Self.rpcLog)
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }

    private func profileRow() throws -> RawJSON {
        let data = try JSONDecoder().decode(RawJSON.self, from: JSONEncoder().encode(server))
        let updatedAt = JSDate.isoString(ms: Date().timeIntervalSince1970 * 1_000) ?? ""
        return .array([["data": data, "total_xp": 0, "updated_at": .string(updatedAt)]])
    }

    private static func int(_ value: RawJSON?) -> Int {
        if case .number(let number)? = value { return Int(number) }
        return 0
    }

    private static func text(_ value: RawJSON?) -> String? {
        if case .string(let text)? = value { return text }
        return nil
    }

    private static func strings(_ value: RawJSON?) -> [String] {
        guard case .array(let items)? = value else { return [] }
        return items.compactMap { text($0) }
    }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        let rendered = params.keys.sorted().map { "\($0)=\((try? params[$0]!.stringified()) ?? "?")" }
        if demo == .upload, Self.isOffline {
            log("OFFLINE \(function) " + rendered.joined(separator: " "))
            throw BackendFailure.unreachable
        }
        log("\(function) " + rendered.joined(separator: " "))
        switch function {
        case "get_profile_progress", "initialize_profile_progress":
            return try profileRow()
        case "submit_progress_event", "submit_endless_round":
            // Wie der Server: dieselbe Ereignis-ID bucht nur einmal.
            if let id = Self.text(params["p_event_id"]), bookedEvents[id] == nil {
                bookedEvents[id] = Self.int(params["p_score"])
                var collected = RarityCounts()
                if case .object(let counts)? = params["p_collected"] {
                    for rarity in RarityId.allCases { collected[rarity] = Self.int(counts[rarity.rawValue]) }
                }
                let stats = RunStats(
                    worldId: Self.text(params["p_world_id"]) ?? "", score: Self.int(params["p_score"]),
                    bestCombo: Self.int(params["p_best_combo"]), bestMultiplier: 1, collected: collected,
                    totalCollected: RarityId.allCases.reduce(0) { $0 + collected[$1] }, missed: 0,
                    xpGained: Self.int(params["p_xp_gained"]), durationMs: Double(Self.int(params["p_duration_ms"])))
                _ = ProgressionSystem.applyRun(stats, to: &server)
            }
            return try profileRow()
        case "claim_daily_bonus":
            guard let key = Self.text(params["p_daily_key"]), let eventId = Self.text(params["p_event_id"]),
                let score = bookedEvents[eventId]
            else { throw BackendFailure.rejected("Tageslauf noch nicht synchronisiert") }
            _ = ChallengeSystem.applyDailyCompletion(score: score, key: key, to: &server)
            return try profileRow()
        case "start_bot_match":
            nextMatch += 1
            return .string("bbbbbbbb-0000-4000-8000-" + String(format: "%012d", nextMatch))
        case "claim_bot_victory_bonus":
            if let id = Self.text(params["p_match_id"]), bookedMatches.insert(id).inserted {
                _ = ProgressionSystem.applyBotVictoryBonus(
                    coins: Double(Balance.shared.botVictoryBonusCoins), xp: Double(Balance.shared.botVictoryBonusXp),
                    to: &server)
            }
            return try profileRow()
        case "sync_profile_cosmetics":
            server.ownedShipShapes = Array(Set(server.ownedShipShapes + Self.strings(params["p_owned_ship_shapes"]))).sorted()
            server.ownedShipColors = Array(Set(server.ownedShipColors + Self.strings(params["p_owned_ship_colors"]))).sorted()
            server.ownedShipAuras = Array(Set(server.ownedShipAuras + Self.strings(params["p_owned_ship_auras"]))).sorted()
            server.shipShape = Self.text(params["p_ship_shape"]) ?? server.shipShape
            server.shipColor = Self.text(params["p_ship_color"]) ?? server.shipColor
            server.shipAura = Self.text(params["p_ship_aura"]) ?? server.shipAura
            return try profileRow()
        case "submit_best_score":
            return .null
        case "claim_daily_login_bonus":
            let today = ChallengeSystem.dailyKey(for: Date(), calendar: .current)
            let claimed = loginBonusDay != today
            if claimed {
                loginBonusDay = today
                server.coins += Balance.shared.dailyLoginBonusCoins
            }
            return ["claimed": .bool(claimed), "profile": try profileRow()]
        case "purchase_talent":
            guard let id = Self.text(params["p_talent_id"]).flatMap(TalentId.init(rawValue:)),
                ProgressionSystem.purchaseTalent(id, in: &server)
            else { throw BackendFailure.rejected("Nicht genug Talentpunkte") }
            return try profileRow()
        case "delete_own_account":
            // Wie Phase 2.73: Admin-Konten lehnt der Server ab; sonst ist das
            // Profil weg, die Sitzung endet erst mit `signOut` des Clients.
            await pause()
            if demo == .adminDelete { throw BackendFailure.rejected("Admin-Konten werden nicht in der App geloescht") }
            server = SaveData()
            bookedEvents = [:]
            bookedMatches = []
            loginBonusDay = nil
            return .bool(true)
        case "is_player_name_available":
            // Wie Phase 2.34: der eigene Name ist frei, fremde je nach Vorfuehrung.
            await pause()
            let name = Self.text(params["p_player_name"]) ?? ""
            return .bool(demo != .renameTaken || name.lowercased() == server.playerName.lowercased())
        case "update_profile_identity":
            // Wie Phase 2.34: Anzeigename, Profilstand und Login-Alias in einem.
            await pause()
            guard let name = Self.text(params["p_name"]).map(PlayerName.sanitize), !name.isEmpty else {
                throw BackendFailure.rejected("Name: 3-16 Zeichen, nur Buchstaben/Zahlen und hoechstens 4 Zahlen")
            }
            if demo == .renameTaken, name.lowercased() != server.playerName.lowercased() {
                throw BackendFailure.rejected("Dieser Name ist bereits vergeben")
            }
            server.playerName = name
            if let current = stored { stored = ProfileRules.renamedSession(current, name: name) }
            return .bool(true)
        case "reset_talents":
            guard ProgressionSystem.resetTalents(in: &server) else {
                throw BackendFailure.rejected("Keine investierten Talentpunkte")
            }
            return try profileRow()
        default:
            throw BackendFailure.rejected("Demo kennt \(function) nicht")
        }
    }

    // MARK: Edge-Funktion redeem-reward-code

    private static func rejection(_ code: String, retryable: Bool, status: Int) -> FunctionResponse {
        FunctionResponse(status: status, body: ["ok": false, "code": .string(code), "retryable": .bool(retryable)])
    }

    func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse {
        await pause()
        let code = Self.text(body["code"]) ?? ""
        let requestId = Self.text(body["requestId"]) ?? ""
        // Nie den vollen Code ins Protokoll (`redactRewardCode`).
        log("fn \(name) code=\(RewardCodeRules.redact(code)) requestId=\(requestId)")
        guard name == RewardCodeConfig.redeemFunction else { return Self.rejection("invalid_request", retryable: false, status: 400) }
        guard RewardCodeRules.normalize(code) != nil, RewardCodeRules.isRequestId(requestId) else {
            return Self.rejection("invalid_request", retryable: false, status: 400)
        }
        redeemAttempts += 1
        if demo == .codeOffline, redeemAttempts == 1 { throw BackendFailure.unreachable }
        if let known = redemptions[requestId] { return FunctionResponse(status: 200, body: known) }
        switch demo {
        case .codeInvalid: return Self.rejection("unavailable", retryable: false, status: 400)
        case .codeUsed: return Self.rejection("already_redeemed", retryable: false, status: 400)
        case .codeOk, .codeOffline: break
        default: return Self.rejection("unavailable", retryable: true, status: 503)
        }
        let coins = 500
        let color = "gold"
        server.coins += coins
        server.totalCoinsEarned += coins
        if !server.ownedShipColors.contains(color) { server.ownedShipColors.append(color) }
        let receipt: RawJSON = [
            "ok": true, "redemptionId": .string(UUID().uuidString.lowercased()), "requestId": .string(requestId),
            "packageVersion": 1,
            "profileRevision": .string(JSDate.isoString(ms: Date().timeIntervalSince1970 * 1_000) ?? ""),
            "grants": [
                ["type": "coins", "amount": .number(Double(coins))],
                ["type": "cosmetic_grant", "cosmeticType": "ship_color", "cosmeticId": .string(color)],
                ["type": "xp_run_boost", "factor": 1.5, "applications": 3],
                ["type": "run_effect_boost", "effect": "speed", "factor": 1.3, "applications": 5],
            ],
        ]
        redemptions[requestId] = receipt
        return FunctionResponse(status: 200, body: receipt)
    }
}
#endif
