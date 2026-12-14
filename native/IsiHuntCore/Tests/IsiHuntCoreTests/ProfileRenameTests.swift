import Foundation
import Testing
@testable import IsiHuntCore

/// Namensaenderung auf der Profilseite gegen den nachgebauten Server -
/// `ProfileScene.saveProfile` und `MenuScene.synchronizePendingIdentity`.
/// Der Kern: Lokal gilt ein neuer Name erst, wenn der Server ihn bestaetigt
/// hat; ein offline gewaehlter Name verschwindet nur bei einer bekannten,
/// endgueltigen Absage - nie wegen eines Funklochs.
@Suite("Namensaenderung mit nachgebautem Server")
struct ProfileRenameTests {
    private static let url = "https://abcdefghijklmnop.supabase.co"
    private static let account = "user-nina"
    private static let session = AccountSession(
        userId: account, metadataAlias: "nina", email: "nina@abcdefghijklmnop.supabase.co",
        expiresAt: .greatestFiniteMagnitude)
    private static let available = "rpc is_player_name_available p_player_id=\"user-nina\" p_player_name=\"Luna\""
    private static let update = "rpc update_profile_identity p_name=\"Luna\""

    private struct Device {
        let storage = InMemorySaveStorage()
        let save: SaveSystem
        let outbox: ProgressOutbox

        init(name: String = "Nina") {
            save = SaveSystem(storage: storage)
            outbox = ProgressOutbox(storage: storage, saveSystem: save)
            save.update {
                $0.playerName = name
                $0.cloudId = ProfileRenameTests.account
            }
            outbox.activeAccountId = ProfileRenameTests.account
        }
    }

    private func makeFlow(_ server: FakeServer, _ device: Device, timeoutMs: Double = 1_000) -> AccountFlow {
        AccountFlow(backend: server, saveSystem: device.save, backendURL: Self.url, outbox: device.outbox,
                    timeoutMs: timeoutMs, nowMs: { 1_800_000_000_000 })
    }

    private func acceptingServer() async -> FakeServer {
        let server = FakeServer()
        await server.setStored(Self.session)
        await server.setRpcResult("is_player_name_available", .bool(true))
        await server.setRpcResult("update_profile_identity", .bool(true))
        return server
    }

    private static func profile(name: String) -> RawJSON {
        var data = SaveData()
        data.playerName = name
        return .array([["data": saveRawForTest(data), "total_xp": 0, "updated_at": "2026-12-11T10:00:00.000Z"]])
    }

    // MARK: Profilseite

    @Test("Umbenennen: erst pruefen, dann aendern, dann lokal uebernehmen - Sitzung traegt den neuen Namen")
    func renameSucceeds() async throws {
        let server = await acceptingServer()
        let device = Device()
        let outcome = try await makeFlow(server, device).renamePlayer(
            session: Self.session, name: " luna ", online: true).get()

        #expect(await server.log == [Self.available, Self.update, "refreshSession"])
        #expect(device.save.load().playerName == "Luna")
        #expect(device.save.load().pendingPlayerName == nil)
        guard case .renamed(let session, let save) = outcome else {
            Issue.record("kein Erfolg: \(outcome)")
            return
        }
        #expect(save.playerName == "Luna")
        // Erneuerung scheitert im Fake (Funkloch) - dann traegt die App nach,
        // was `update_profile_identity` geschrieben hat.
        #expect(session.alias == "luna")
        #expect(session.email == "luna@abcdefghijklmnop.supabase.co")
        #expect(session.userId == Self.account)
    }

    @Test("Umbenennen: eine erneuerte Sitzung mit dem neuen Namen wird uebernommen")
    func renameUsesRefreshedSession() async throws {
        let server = await acceptingServer()
        let refreshed = AccountSession(userId: Self.account, metadataAlias: "luna",
                                       email: "luna@abcdefghijklmnop.supabase.co", expiresAt: 42)
        await server.setRefreshed(refreshed)
        let outcome = try await makeFlow(server, Device()).renamePlayer(
            session: Self.session, name: "Luna", online: true).get()
        guard case .renamed(let session, _) = outcome else {
            Issue.record("kein Erfolg: \(outcome)")
            return
        }
        #expect(session == refreshed)
    }

    @Test("Umbenennen: eine erneuerte Sitzung mit altem Namen wird nicht geglaubt")
    func renameIgnoresStaleRefresh() async throws {
        let server = await acceptingServer()
        await server.setRefreshed(Self.session)
        let outcome = try await makeFlow(server, Device()).renamePlayer(
            session: Self.session, name: "Luna", online: true).get()
        guard case .renamed(let session, _) = outcome else {
            Issue.record("kein Erfolg: \(outcome)")
            return
        }
        #expect(session.alias == "luna")
    }

    @Test("Name vergeben (Pruefung sagt nein): keine Aenderung gesendet, lokal alles beim Alten")
    func renameTakenByAvailability() async {
        let server = await acceptingServer()
        await server.setRpcResult("is_player_name_available", .bool(false))
        let device = Device()
        let result = await makeFlow(server, device).renamePlayer(session: Self.session, name: "Luna", online: true)

        #expect(result == .failure(AccountFailure(.rejected, AccountText.renameTaken)))
        #expect(await server.log == [Self.available])
        #expect(device.save.load().playerName == "Nina")
    }

    @Test("Wie im Web zaehlt nur ein echtes true als frei - null und Text gelten als belegt")
    func availabilityNeedsLiteralTrue() async {
        for answer: RawJSON in [.null, .string("true"), .number(1)] {
            let server = await acceptingServer()
            await server.setRpcResult("is_player_name_available", answer)
            let result = await makeFlow(server, Device()).renamePlayer(session: Self.session, name: "Luna", online: true)
            #expect(result == .failure(AccountFailure(.rejected, AccountText.renameTaken)))
        }
    }

    @Test("Name zwischen Pruefung und Aenderung vergeben: Absage des Servers, lokal unveraendert")
    func renameTakenByUpdate() async {
        let server = await acceptingServer()
        await server.failRpcOnce(function: "update_profile_identity",
                                 with: .rejected("Dieser Name ist bereits vergeben"))
        let device = Device()
        let result = await makeFlow(server, device).renamePlayer(session: Self.session, name: "Luna", online: true)

        #expect(result == .failure(AccountFailure(.rejected, AccountText.renameTaken)))
        #expect(await server.log == [Self.available, Self.update])
        #expect(device.save.load().playerName == "Nina")
    }

    @Test("Unbekannte Servermeldung: sichtbar, aber nicht als endgueltig gewertet")
    func renameUnknownRejection() async {
        let server = await acceptingServer()
        await server.failRpcOnce(function: "update_profile_identity", with: .rejected("permission denied for table x"))
        let device = Device()
        let result = await makeFlow(server, device).renamePlayer(session: Self.session, name: "Luna", online: true)

        #expect(result == .failure(AccountFailure(.server, "permission denied for table x")))
        #expect(device.save.load().playerName == "Nina")
    }

    @Test("Funkloch und Zeitueberschreitung: eigene Saetze, Name bleibt")
    func renameNetworkFailures() async {
        let server = await acceptingServer()
        await server.failRpcOnce(function: "is_player_name_available", with: .unreachable)
        let device = Device()
        let flow = makeFlow(server, device)
        let unreachable = await flow.renamePlayer(session: Self.session, name: "Luna", online: true)
        #expect(unreachable == .failure(AccountFailure(.offline, AccountText.renameUnreachable)))

        let slow = await acceptingServer()
        await slow.setRpcDelay(milliseconds: 500)
        let timeout = await makeFlow(slow, device, timeoutMs: 20).renamePlayer(
            session: Self.session, name: "Luna", online: true)
        #expect(timeout == .failure(AccountFailure(.server, AccountText.renameTimeout)))
        #expect(device.save.load().playerName == "Nina")
        #expect(device.save.load().pendingPlayerName == nil)
    }

    @Test("Ohne Netz: nichts gesendet, Name lokal uebernommen und vorgemerkt")
    func renameOffline() async throws {
        let server = await acceptingServer()
        let device = Device()
        let outcome = try await makeFlow(server, device).renamePlayer(
            session: Self.session, name: "luna", online: false).get()

        #expect(await server.log.isEmpty)
        guard case .savedOffline(let save) = outcome else {
            Issue.record("nicht vorgemerkt: \(outcome)")
            return
        }
        #expect(save.playerName == "Luna")
        #expect(save.pendingPlayerName == "Luna")
    }

    @Test("Leer oder zu kurz: nichts gesendet, nichts vorgemerkt - auch offline")
    func renameValidation() async {
        let server = await acceptingServer()
        let device = Device()
        let flow = makeFlow(server, device)
        #expect(await flow.renamePlayer(session: Self.session, name: " !! ", online: true)
            == .failure(AccountFailure(.validation, AccountText.nameMissing)))
        #expect(await flow.renamePlayer(session: Self.session, name: "ab", online: true)
            == .failure(AccountFailure(.validation, AccountText.renameInvalid)))
        #expect(await flow.renamePlayer(session: Self.session, name: "ab", online: false)
            == .failure(AccountFailure(.validation, AccountText.renameInvalid)))
        #expect(await server.log.isEmpty)
        #expect(device.save.load().pendingPlayerName == nil)
    }

    @Test("Testprofil mit Netz: nur lokal, kein Aufruf - wie im Web")
    func renameTestProfile() async throws {
        let server = await acceptingServer()
        let device = Device()
        #expect(device.save.enableTestProfile() != nil)
        let outcome = try await makeFlow(server, device).renamePlayer(
            session: Self.session, name: "Luna", online: true).get()
        #expect(await server.log.isEmpty)
        guard case .savedLocally(let save) = outcome else {
            Issue.record("nicht lokal: \(outcome)")
            return
        }
        #expect(save.playerName == "Luna")
    }

    @Test("Regression: ein wartender Bestwert bekommt den neuen Namen")
    func renameUpdatesPendingBestScore() async throws {
        let server = await acceptingServer()
        let device = Device()
        device.outbox.savePendingBestScore(account: Self.account, PendingBestScore(
            playerId: Self.account, playerName: "Nina", worldId: "nebelwald", level: 3, score: 900,
            bestCombo: 4, durationMs: 90_000, collected: RarityCounts(common: 5),
            recordedAt: "2026-12-11T10:00:00.000Z"))
        _ = try await makeFlow(server, device).renamePlayer(session: Self.session, name: "Luna", online: true).get()
        let pending = try #require(device.outbox.pendingBestScore(account: Self.account))
        #expect(pending.playerName == "Luna")
        #expect(pending.score == 900)
    }

    // MARK: Abgleich mit offline gewaehltem Namen

    @Test("Abgleich: vorgemerkter Name geht vor dem Upload und vor dem Profilabruf raus")
    func pendingNameConfirmed() async throws {
        let server = await acceptingServer()
        // So steht der Profilstand nach `update_profile_identity` auf dem
        // Server: Die Funktion schreibt `profile_progress.data.playerName` mit.
        await server.setProfile(Self.profile(name: "Luna"))
        let device = Device()
        device.save.setOfflinePlayerName("Luna")
        let report = try await makeFlow(server, device).synchronize(session: Self.session).get()

        let log = await server.log
        #expect(Array(log.prefix(4)) == [Self.available, Self.update, "refreshSession", "rpc get_profile_progress"])
        guard case .confirmed(let session) = report.pendingName else {
            Issue.record("nicht bestaetigt: \(report.pendingName)")
            return
        }
        #expect(session.alias == "luna")
        #expect(device.save.load().playerName == "Luna")
        #expect(device.save.load().pendingPlayerName == nil)
    }

    @Test("Regression: Funkloch beim vorgemerkten Namen verwirft ihn nicht")
    func pendingNameSurvivesNetworkFailure() async throws {
        let server = await acceptingServer()
        await server.setProfile(Self.profile(name: "Nina"))
        await server.failRpcOnce(function: "is_player_name_available", with: .unreachable)
        let device = Device()
        device.save.setOfflinePlayerName("Luna")
        let report = try await makeFlow(server, device).synchronize(session: Self.session).get()

        #expect(report.pendingName == .deferred)
        #expect(device.save.load().playerName == "Luna")
        #expect(device.save.load().pendingPlayerName == "Luna")
    }

    @Test("Regression: unbekannte Servermeldung verwirft den vorgemerkten Namen nicht")
    func pendingNameSurvivesUnknownRejection() async throws {
        let server = await acceptingServer()
        await server.setProfile(Self.profile(name: "Nina"))
        await server.failRpcOnce(function: "update_profile_identity", with: .rejected("canceling statement due to lock timeout"))
        let device = Device()
        device.save.setOfflinePlayerName("Luna")
        let report = try await makeFlow(server, device).synchronize(session: Self.session).get()

        #expect(report.pendingName == .deferred)
        #expect(device.save.load().pendingPlayerName == "Luna")
    }

    @Test("Regression: vergebener Name faellt weg, lokal gilt wieder der Name vom Server")
    func pendingNameRejectedRestoresServerName() async throws {
        let server = await acceptingServer()
        await server.setProfile(Self.profile(name: "Nina"))
        await server.setRpcResult("is_player_name_available", .bool(false))
        let device = Device()
        device.save.setOfflinePlayerName("Luna")
        let report = try await makeFlow(server, device).synchronize(session: Self.session).get()

        #expect(report.pendingName == .rejected(name: "Luna"))
        #expect(await server.log.contains(Self.update) == false)
        #expect(device.save.load().playerName == "Nina")
        #expect(device.save.load().pendingPlayerName == nil)
    }

    @Test("Abgelehnter Name bleibt vorgemerkt, solange der Profilabruf scheitert")
    func pendingNameRejectedKeptWithoutServerName() async throws {
        let server = await acceptingServer()
        await server.failRpcOnce(function: "update_profile_identity", with: .rejected("Dieser Name ist bereits vergeben"))
        await server.failRpcOnce(function: "get_profile_progress", with: .unreachable)
        let device = Device()
        device.save.setOfflinePlayerName("Luna")
        let result = await makeFlow(server, device).synchronize(session: Self.session)

        #expect(result == .failure(AccountFailure(.offline, AccountText.unreachable)))
        #expect(device.save.load().pendingPlayerName == "Luna")
    }

    @Test("Ohne vorgemerkten Namen kein Namensaufruf")
    func noPendingName() async throws {
        let server = await acceptingServer()
        await server.setProfile(Self.profile(name: "Nina"))
        let report = try await makeFlow(server, Device()).synchronize(session: Self.session).get()
        #expect(report.pendingName == PendingNameOutcome.none)
        #expect(await server.log.first == "rpc get_profile_progress")
    }

    // MARK: Fehlerklassen

    @Test("Allowlist: nur bekannte Meldungen sind endgueltig")
    func renameFailureClasses() {
        func kind(_ error: BackendFailure) -> AccountFailure.Kind { AccountFlow.renameFailure(for: error).kind }
        #expect(kind(.rejected("Dieser Name ist bereits vergeben")) == .rejected)
        #expect(kind(.rejected("Name: 3-16 Zeichen, nur Buchstaben/Zahlen und hoechstens 4 Zahlen")) == .rejected)
        #expect(kind(.rejected("Anmeldung erforderlich")) == .session)
        #expect(kind(.rejected("TypeError: Failed to fetch")) == .server)
        #expect(kind(.rejected("")) == .server)
        #expect(kind(.unreachable) == .offline)
        #expect(kind(.timeout) == .server)
        #expect(kind(.missingSession) == .session)
        #expect(kind(.invalidResponse) == .server)
    }

    // MARK: Reine Regeln

    @Test("Sitzung nach dem Umbenennen: Alias klein, Domain bleibt, Adresse ohne @ bleibt")
    func renamedSession() {
        let renamed = ProfileRules.renamedSession(Self.session, name: "Luna2000")
        #expect(renamed.metadataAlias == "luna2000")
        #expect(renamed.email == "luna2000@abcdefghijklmnop.supabase.co")
        let odd = AccountSession(userId: "u", metadataAlias: nil, email: "kein-at", expiresAt: 1)
        #expect(ProfileRules.renamedSession(odd, name: "Luna").email == "kein-at")
        let none = AccountSession(userId: "u", metadataAlias: nil, email: nil, expiresAt: 1)
        #expect(ProfileRules.renamedSession(none, name: "Luna").email == nil)
    }

    @Test("Statistik wie ProfileScene: Schnitt mit Math.round, Relikte als Summe")
    func statistics() {
        var save = SaveData()
        save.totalRuns = 4
        save.totalScore = 10
        save.collected = RarityCounts(poor: 1, common: 2, uncommon: 3, rare: 4, epic: 5, legendary: 6)
        save.bestCombo = 7
        save.totalCoinsEarned = 300
        save.coinsSpent = 120
        save.totalPlayTimeMs = 3_661_000
        let stats = ProfileStatistics(save)
        // 10 / 4 = 2,5 -> Math.round rundet halbe Werte auf: 3.
        #expect(stats.averageScore == 3)
        // 1 + 2 + 3 + 4 + 5 + 6 = 21
        #expect(stats.totalRelics == 21)
        #expect(stats.playTime == "1 Std. 1 Min.")
        #expect(stats.bestCombo == 7 && stats.totalCoinsEarned == 300 && stats.coinsSpent == 120)
        #expect(ProfileStatistics(SaveData()).averageScore == 0)
        // JS rundet -2,5 auf -2, Swifts `rounded()` auf -3.
        #expect(ProfileRules.jsRound(-2.5) == -2)
        #expect(ProfileRules.jsRound(2.4999) == 2)
    }
}
