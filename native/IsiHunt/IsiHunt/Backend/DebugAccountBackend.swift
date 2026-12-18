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
    /// Wie `signedIn`, aber der Server kennt "nina" als Wartungsadmin
    /// (E4): Statistik mit drei Profilen, Boost und Reset fuer den Alias
    /// "nina" (sonst "Profil nicht gefunden"), Codekampagnen mit
    /// erfundenen Codes. Alle anderen Vorfuehrungen lehnen die
    /// Admin-Funktionen ab wie der Server ("Wartungsrechte erforderlich").
    case admin
    /// Wie `signedIn`, dazu Bonusrechte auf dem Server (Phase 2.60/2.64):
    /// zwei XP-Bonusrunden mit Faktor 1,5 und drei Laufeffekte "Tempo".
    /// Start, Abschluss und Abbruch verhalten sich wie `boosted-run` -
    /// dieselbe Request-ID liefert dieselbe Runde, derselbe Abschluss bucht
    /// nur einmal. Nur die Mindestdauer seit dem Start (60 s Wanduhr) prueft
    /// die Vorfuehrung nicht: Der Zeitraffer der UI-Tests waere sonst zu schnell.
    case boost
    /// Abgemeldet, Anmeldeseite mit Apple und Google. Apple liefert ein
    /// Schein-Token fuer ein neues Konto ohne Profil - es folgt der
    /// Namensschritt. "Alex" ist dort schon vergeben.
    case appleNew
    /// Wie `appleNew`, aber das Konto hat schon ein Profil ("Nina") - nach
    /// Apple geht es direkt ins Menue.
    case appleExisting
    /// Abgemeldet; das Google-Blatt wird geschlossen, ohne anzumelden.
    case googleCancel
    /// Angemeldet als "nina" mit Name und PIN; Optionen -> Konto verbindet
    /// Apple (Schein-Token) mit demselben Konto.
    case linkApple
    /// Angemeldet ueber Apple (Profil "Nina"); "Konto loeschen" holt einen
    /// Schein-Code und loescht ueber `delete-account` samt Widerruf.
    case appleDelete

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
             .codeOk, .codeInvalid, .codeUsed, .codeOffline, .admin, .boost,
             .appleNew, .appleExisting, .googleCancel, .linkApple, .appleDelete: nil
        }
    }

    var startsInSignUp: Bool { self == .signUp || self == .nameTaken }

    /// Die Name+PIN-Vorfuehrungen zeigen gleich das Formular - sie stammen
    /// aus der Zeit, als es die einzige Anmeldung war.
    var startsInPinForm: Bool {
        [.signUp, .signIn, .wrongPin, .nameTaken, .offline].contains(self)
    }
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
    /// `profile_boosts`: Faktor und Restanzahl, aeltestes zuerst.
    private var boosts: [(factor: Double, remaining: Int)] = []
    /// `profile_run_effect_boosts`: Restanzahl je Effekt.
    private var effectBoosts: [String: Int] = [:]
    /// `reward_effect_run_attempts`: Effekte je Request-ID.
    private var effectAttempts: [String: RawJSON] = [:]
    /// `boost_run_attempts`, je Request-ID und je Runde.
    private var boostRequests: [String: String] = [:]
    private var boostRuns: [String: DemoBoostRun] = [:]
    /// Jagd- und Bonuslaeufe mit Berlin-Tag der Buchung - daraus liest
    /// `DebugLeaderboardBackend` den eigenen Eintrag unter "Heute", wie
    /// `get_daily_leaderboard` aus `profile_progress_events` (Phase 2.76).
    private var dailyBoardRuns: [(day: String, worldId: String, score: Int, combo: Int, at: String)] = []
    /// Liegt "auf dem Server" ein Profil? Nur `appleNew` beginnt ohne.
    private var hasProfile: Bool

    private static let demoUserId = "00000000-0000-4000-8000-000000000001"
    private static let appleUserId = "00000000-0000-4000-8000-0000000000a1"

    private struct DemoBoostRun {
        let worldId: String
        let startedAt: String
        let expiresAt: String
        let factor: Double
        var status: String
        var fingerprint: String?
        var baseXp = 0
        var bonusXp = 0
    }

    init(demo: AccountDemo) {
        self.demo = demo
        let signedIn: Set<AccountDemo> = [.signedIn, .upload, .adminDelete, .rename, .renameTaken, .renameOffline,
                                          .codeOk, .codeInvalid, .codeUsed, .codeOffline, .admin, .boost, .linkApple]
        let expires = Date().timeIntervalSince1970 + 3_600
        if signedIn.contains(demo) {
            stored = AccountSession(userId: Self.demoUserId, metadataAlias: "nina", email: "nina@demo.invalid",
                                    expiresAt: expires, providers: [SocialLoginConfig.pinProviderName])
        } else if demo == .appleDelete {
            stored = Self.socialSession(.apple)
        } else {
            stored = nil
        }
        hasProfile = demo != .appleNew
        var profile = SaveData()
        profile.playerName = "Nina"
        profile.level = 12
        profile.coins = 640
        profile.totalRuns = 48
        profile.bestScore = 18_400
        server = profile
        if demo == .boost {
            boosts = [(factor: 1.5, remaining: 2)]
            effectBoosts = ["speed": 3]
        }
    }

    /// Wie ein Apple/Google-Konto nach `signInWithIdToken`: kein Alias, die
    /// Adresse des Anbieters (bei Apple eine Weiterleitungsadresse).
    private static func socialSession(_ provider: SocialProvider) -> AccountSession {
        AccountSession(userId: appleUserId, metadataAlias: nil,
                       email: provider == .apple ? "x7k2p9q4@privaterelay.appleid.com" : "nina@gmail.invalid",
                       expiresAt: Date().timeIntervalSince1970 + 3_600, providers: [provider.supabaseName],
                       appleUserId: provider == .apple ? "001234.demo.0001" : nil)
    }

    func signInWithIdToken(_ credential: SocialCredential) async throws -> AccountSession {
        await pause()
        log("idToken \(credential.provider.rawValue) nonce=\(credential.rawNonce == nil ? "-" : "gesetzt")")
        let session = Self.socialSession(credential.provider)
        stored = session
        return session
    }

    func linkIdentity(_ credential: SocialCredential) async throws -> AccountSession {
        await pause()
        log("link \(credential.provider.rawValue)")
        guard let current = stored else { throw BackendFailure.missingSession }
        let linked = AccountSession(
            userId: current.userId, metadataAlias: current.metadataAlias, email: current.email,
            expiresAt: current.expiresAt, providers: current.providers + [credential.provider.supabaseName],
            appleUserId: credential.provider == .apple ? "001234.demo.0001" : current.appleUserId)
        stored = linked
        return linked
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
        case "get_profile_progress":
            return hasProfile ? try profileRow() : .array([])
        case "initialize_profile_progress":
            // Wie Phase 2.34: ein frisches Profil mit dem gewaehlten Namen.
            if !hasProfile {
                var fresh = SaveData()
                fresh.playerName = Self.text(params["p_data"]?["playerName"]) ?? ""
                server = fresh
                hasProfile = true
            }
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
                // Endlos nimmt wie `submit_endless_round` keine Auftraege an.
                if function == "submit_progress_event" {
                    bookDailyMissions(Self.strings(params["p_achievement_ids"]), run: stats)
                    // Ein Tageslauf traegt seinen Schluessel und zaehlt wie
                    // auf dem Server nicht zur Tagesbestenliste.
                    if (Self.text(params["p_daily_key"]) ?? "").isEmpty { recordDailyBoardRun(stats) }
                }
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
            resetServer()
            return .bool(true)
        case "is_player_name_available":
            // Wie Phase 2.34: der eigene Name ist frei, fremde je nach Vorfuehrung.
            await pause()
            let name = Self.text(params["p_player_name"]) ?? ""
            if demo == .appleNew { return .bool(name.lowercased() != "alex") }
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
        case AdminConfig.dashboardFunction, AdminConfig.boostFunction, AdminConfig.resetFunction:
            await pause()
            guard demo == .admin else { throw BackendFailure.rejected(AdminText.serverNotAdmin) }
            return try adminAnswer(function, params: params)
        case SocialLoginConfig.abandonFunction:
            // Wie Phase 2.80: nur ein Nutzer ohne Profil verschwindet.
            return .bool(!hasProfile)
        case "reset_talents":
            guard ProgressionSystem.resetTalents(in: &server) else {
                throw BackendFailure.rejected("Keine investierten Talentpunkte")
            }
            return try profileRow()
        default:
            throw BackendFailure.rejected("Demo kennt \(function) nicht")
        }
    }

    private func resetServer() {
        server = SaveData()
        hasProfile = false
        bookedEvents = [:]
        bookedMatches = []
        loginBonusDay = nil
    }

    private func recordDailyBoardRun(_ run: RunStats) {
        let now = Date()
        dailyBoardRuns.append((day: DailyLeaderboardDay.key(at: now), worldId: run.worldId, score: run.score,
                               combo: run.bestCombo,
                               at: JSDate.isoString(ms: now.timeIntervalSince1970 * 1_000) ?? ""))
    }

    /// Bester eigener Lauf des Tages als Zeile von `get_daily_leaderboard`
    /// (ohne Rang - den vergibt die Liste), `nil` ohne Lauf mit Punkten.
    func dailyBoardRow(day: String) -> [String: RawJSON]? {
        let best = dailyBoardRuns.filter { $0.day == day && $0.score > 0 }
            .max { $0.score < $1.score }
        guard let best else { return nil }
        return ["player_name": .string(server.playerName), "player_level": .number(Double(server.level)),
                "world_id": .string(best.worldId), "score": .number(Double(best.score)),
                "best_combo": .number(Double(best.combo)), "created_at": .string(best.at), "is_own": true]
    }

    /// Wie `submit_progress_event` ab Phase 2.75: Tagesauftraege aus den
    /// gemeldeten IDs pruefen und nach eigener Rechnung buchen. Die
    /// Erfolge rechnet `applyRun` oben selbst nach; Auftraege brauchen den
    /// Tag aus der ID, den nur die Meldung kennt.
    private func bookDailyMissions(_ requested: [String], run: RunStats) {
        let grant = DailyMissionSystem.accept(
            requested: requested, run: run, unlocked: server.unlockedAchievements,
            // Ein Testtag (`DebugMissionDay`) gilt als Servertag.
            isPlausibleDay: { $0 == DebugMissionDay.override || ChallengeSystem.isDailyKeyWithinClientWindow($0) })
        server.unlockedAchievements.append(contentsOf: grant.ids)
        server.coins += grant.coins
        server.totalCoinsEarned += grant.coins
    }

    // MARK: Wartung (E4)

    private func adminAnswer(_ function: String, params: [String: RawJSON]) throws -> RawJSON {
        if function == AdminConfig.dashboardFunction {
            let users: [RawJSON] = [
                Self.demoUser(name: server.playerName, level: server.level, runs: server.totalRuns,
                              coins: server.coins, best: server.bestScore),
                Self.demoUser(name: "Alex", level: 31, runs: 210, coins: 12_800, best: 42_150),
                Self.demoUser(name: "Mo", level: 1, runs: 0, coins: 0, best: 0),
            ]
            return [
                "profileCount": 3, "playedProfileCount": 2, "totalRuns": .number(Double(server.totalRuns + 210)),
                "totalPlayTimeMs": 52_340_000, "totalCoinsEarned": 31_200, "totalCoinsHeld": 13_440,
                "totalDailyRuns": 17, "totalXp": 412_000, "totalAchievements": 23,
                "highestScore": 42_150, "users": .array(users),
            ]
        }
        // Wie `admin_boost_user`/`admin_reset_user`: nur der Alias der
        // Vorfuehrung ist bekannt.
        guard let alias = Self.text(params["p_alias"]), alias == server.playerName.lowercased() else {
            throw BackendFailure.rejected(AdminText.serverProfileMissing)
        }
        if function == AdminConfig.boostFunction {
            server.level = AdminConfig.boostLevel
            server.coins = AdminConfig.boostCoins
        } else {
            let name = server.playerName
            server = SaveData()
            server.playerName = name
        }
        return .bool(true)
    }

    private static func demoUser(name: String, level: Int, runs: Int, coins: Int, best: Int) -> RawJSON {
        [
            "playerName": .string(name), "level": .number(Double(level)), "totalRuns": .number(Double(runs)),
            "totalPlayTimeMs": .number(Double(runs) * 95_000), "totalCoinsEarned": .number(Double(coins)),
            "currentCoins": .number(Double(coins)), "totalDailyRuns": .number(Double(runs / 12)),
            "totalXp": .number(Double(level) * 900), "bestScore": .number(Double(best)), "bestCombo": 12,
            "achievementCount": .number(Double(level / 4)), "updatedAt": "2026-12-15T18:30:00.000Z",
        ]
    }

    /// Wie die Edge-Funktion `admin-reward-campaign`: Ohne Admin-Rechte
    /// scheitert schon das Anlegen (`invalid_campaign`).
    private func campaignAnswer(_ body: [String: RawJSON]) -> FunctionResponse {
        log("fn \(AdminConfig.campaignFunction) action=\(Self.text(body["action"]) ?? "?")")
        guard demo == .admin else { return FunctionResponse(status: 400, body: ["error": "invalid_campaign"]) }
        switch Self.text(body["action"]) {
        case "createCampaign":
            return FunctionResponse(status: 200, body: ["campaignId": .string(UUID().uuidString.lowercased())])
        case "setStatus":
            return FunctionResponse(status: 200, body: ["ok": true])
        case "generateCodes":
            let count = Self.int(body["count"])
            let codes = (0..<count).map { _ in
                RawJSON.string(String((0..<RewardCodeConfig.codeLength).map { _ in "0123456789".randomElement()! }))
            }
            return FunctionResponse(status: 200, body: ["codes": .array(codes)])
        default:
            return FunctionResponse(status: 400, body: ["error": "invalid_request"])
        }
    }

    // MARK: Edge-Funktion redeem-reward-code

    private static func rejection(_ code: String, retryable: Bool, status: Int) -> FunctionResponse {
        FunctionResponse(status: status, body: ["ok": false, "code": .string(code), "retryable": .bool(retryable)])
    }

    func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse {
        await pause()
        if name == AdminConfig.campaignFunction { return campaignAnswer(body) }
        if name == SocialLoginConfig.deleteFunction {
            // Wie `delete-account`: loeschen, dann Apple-Token widerrufen.
            log("fn \(name) code=\(Self.text(body["appleAuthorizationCode"]) == nil ? "fehlt" : "gesetzt")")
            guard Self.text(body["appleAuthorizationCode"]) != nil else {
                return Self.rejection("invalid_request", retryable: false, status: 400)
            }
            resetServer()
            return FunctionResponse(status: 200, body: ["ok": true, "revoked": true])
        }
        if name == BoostedRunConfig.function { return try boostedAnswer(body) }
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
        // Wie `redeem_reward_code_internal`: Rechte, die erst ein Start verbraucht.
        boosts.append((factor: 1.5, remaining: 3))
        effectBoosts["speed", default: 0] += 5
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

    // MARK: Bonusrechte und Edge-Funktion boosted-run

    func select(_ query: RowQuery) async throws -> RawJSON {
        if demo == .upload, Self.isOffline { throw BackendFailure.unreachable }
        log("select \(query.table)")
        guard query.table == BoostedRunConfig.boostsTable else { return .array([]) }
        return .array(boosts.filter { $0.remaining > 0 }.map {
            ["factor": .number($0.factor), "remaining_applications": .number(Double($0.remaining)),
             "created_at": "2026-12-16T10:00:00+00:00"]
        })
    }

    private static func isoNow(offsetMs: Double = 0) -> String {
        JSDate.isoString(ms: Date().timeIntervalSince1970 * 1_000 + offsetMs) ?? ""
    }

    /// Frist einer Runde wie `start_boosted_run_internal` (`interval '4 minutes'`).
    private static let runLifetimeMs = 4 * 60 * 1_000.0

    private func runAnswer(_ runId: String, _ run: DemoBoostRun) -> RawJSON {
        let remaining = boosts.reduce(0) { $0 + $1.remaining }
        return ["ok": true, "runId": .string(runId), "status": .string(run.status), "startedAt": .string(run.startedAt),
                "expiresAt": .string(run.expiresAt), "factor": .number(run.factor),
                "remainingApplications": .number(Double(remaining))]
    }

    private func boostedAnswer(_ body: [String: RawJSON]) throws -> FunctionResponse {
        if demo == .upload, Self.isOffline { throw BackendFailure.unreachable }
        let action = Self.text(body["action"]) ?? "?"
        log("fn \(BoostedRunConfig.function) action=\(action) requestId=\(Self.text(body["requestId"]) ?? "-") runId=\(Self.text(body["runId"]) ?? "-")")
        switch action {
        case "startEffects":
            guard let requestId = Self.text(body["requestId"]) else { return Self.rejection("invalid_request", retryable: false, status: 400) }
            if let known = effectAttempts[requestId] { return FunctionResponse(status: 200, body: ["ok": true, "effects": known]) }
            var effects: [String: RawJSON] = [:]
            for (effect, remaining) in effectBoosts where remaining > 0 {
                effectBoosts[effect] = remaining - 1
                effects[effect] = .number(RewardCodes.runEffectFactor)
            }
            guard !effects.isEmpty else { return Self.rejection("unavailable", retryable: false, status: 400) }
            effectAttempts[requestId] = .object(effects)
            return FunctionResponse(status: 200, body: ["ok": true, "effects": .object(effects)])
        case "start":
            guard let requestId = Self.text(body["requestId"]), Self.text(body["mode"]) == BoostedRunConfig.mode else {
                return Self.rejection("invalid_request", retryable: false, status: 400)
            }
            if let runId = boostRequests[requestId], let run = boostRuns[runId] {
                return FunctionResponse(status: 200, body: runAnswer(runId, run))
            }
            if boostRuns.values.contains(where: { $0.status == "active" }) {
                return Self.rejection("conflict", retryable: false, status: 400)
            }
            guard let index = boosts.firstIndex(where: { $0.remaining > 0 }) else {
                return Self.rejection("unavailable", retryable: false, status: 400)
            }
            boosts[index].remaining -= 1
            let runId = UUID().uuidString.lowercased()
            let run = DemoBoostRun(worldId: Self.text(body["worldId"]) ?? Worlds.defaultWorldId, startedAt: Self.isoNow(), expiresAt: Self.isoNow(offsetMs: Self.runLifetimeMs),
                                   factor: boosts[index].factor, status: "active")
            boostRequests[requestId] = runId
            boostRuns[runId] = run
            return FunctionResponse(status: 200, body: runAnswer(runId, run))
        case "abandon":
            guard let runId = Self.text(body["runId"]), var run = boostRuns[runId] else {
                return Self.rejection("unavailable", retryable: false, status: 400)
            }
            if run.status == "active" { run.status = "abandoned" }
            boostRuns[runId] = run
            return FunctionResponse(status: 200, body: ["ok": true, "runId": .string(runId), "status": .string(run.status)])
        case "finish":
            return finishAnswer(body)
        default:
            return Self.rejection("invalid_request", retryable: false, status: 400)
        }
    }

    /// Wie `finish_boosted_run_internal`: erst der normale Lauf
    /// (`submit_progress_event`), dann der Aufschlag (`reward_apply_bonus_xp`).
    /// Die Grund-XP rechnet die Vorfuehrung schlicht aus den Relikten.
    private func finishAnswer(_ body: [String: RawJSON]) -> FunctionResponse {
        guard let runId = Self.text(body["runId"]), var run = boostRuns[runId] else {
            return Self.rejection("unavailable", retryable: false, status: 400)
        }
        var fingerprintFields = body
        fingerprintFields["action"] = nil
        let fingerprint = (try? RawJSON.object(fingerprintFields).stringified()) ?? ""
        if run.status == "settled" {
            guard run.fingerprint == fingerprint else { return Self.rejection("conflict", retryable: false, status: 400) }
            return FunctionResponse(status: 200, body: ["ok": true, "runId": .string(runId), "status": "settled",
                                                        "baseXp": .number(Double(run.baseXp)),
                                                        "bonusXp": .number(Double(run.bonusXp))])
        }
        guard run.status == "active" else { return Self.rejection("unavailable", retryable: false, status: 400) }
        var collected = RarityCounts()
        if case .object(let counts)? = body["collected"] {
            for rarity in RarityId.allCases { collected[rarity] = Self.int(counts[rarity.rawValue]) }
        }
        let baseXp = Int(Rarities.all.reduce(0.0) { $0 + $1.xp * Double(collected[$1.id]) }.rounded())
        let bonusXp = Swift.max(0, Int((Double(baseXp) * run.factor).rounded()) - baseXp)
        let stats = RunStats(
            worldId: run.worldId, score: Self.int(body["score"]), bestCombo: Self.int(body["bestCombo"]),
            bestMultiplier: 1, collected: collected, totalCollected: RarityId.allCases.reduce(0) { $0 + collected[$1] },
            missed: 0, xpGained: baseXp, durationMs: Double(Self.int(body["durationMs"])))
        _ = ProgressionSystem.applyRun(stats, to: &server)
        bookDailyMissions(Self.strings(body["achievementIds"]), run: stats)
        recordDailyBoardRun(stats)
        _ = ProgressionSystem.applyDailyBonus(coins: 0, xp: Double(bonusXp), to: &server)
        run.status = "settled"
        run.fingerprint = fingerprint
        run.baseXp = baseXp
        run.bonusXp = bonusXp
        boostRuns[runId] = run
        return FunctionResponse(status: 200, body: ["ok": true, "runId": .string(runId), "status": "settled",
                                                    "baseXp": .number(Double(baseXp)), "bonusXp": .number(Double(bonusXp))])
    }
}
#endif
