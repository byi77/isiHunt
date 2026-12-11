import Foundation
import Testing
@testable import IsiHuntCore

/// Konto loeschen (Apple 5.1.1(v), `delete_own_account`) gegen den
/// nachgebauten Server. Der Kern: Lokal wird erst geloescht, wenn der Server
/// die Loeschung bestaetigt hat - jeder Fehler laesst Spielstand, Outbox und
/// Sitzung unberuehrt.
@Suite("Konto loeschen mit nachgebautem Server")
struct AccountDeletionTests {
    private static let url = "https://abcdefghijklmnop.supabase.co"
    private static let now: Double = 1_800_000_000_000
    private static let account = "user-nina"
    private static let session = AccountSession(userId: account, metadataAlias: "nina", email: nil, expiresAt: 0)
    private static let otherAccount = "user-max"

    /// Ein Geraet mit Spielstand und vollen Warteschlangen fuer Nina - und
    /// einem wartenden Lauf eines anderen Kontos.
    private struct Device {
        let storage = InMemorySaveStorage()
        let save: SaveSystem
        let outbox: ProgressOutbox

        init() {
            save = SaveSystem(storage: storage)
            outbox = ProgressOutbox(storage: storage, saveSystem: save)
            save.update {
                $0.level = 9
                $0.coins = 300
                $0.cloudId = AccountDeletionTests.account
                $0.hapticsEnabled = false
            }
            outbox.activeAccountId = AccountDeletionTests.otherAccount
            _ = outbox.enqueueRun(stats: AccountDeletionTests.stats, progression: AccountDeletionTests.progression)
            outbox.activeAccountId = AccountDeletionTests.account
            _ = outbox.enqueueRun(stats: AccountDeletionTests.stats, progression: AccountDeletionTests.progression)
            _ = outbox.enqueueBotVictory(matchId: "aaaaaaaa-0000-4000-8000-000000000001")
            outbox.queueCosmeticSync(save.load())
            outbox.savePendingBestScore(account: AccountDeletionTests.account, PendingBestScore(
                playerId: AccountDeletionTests.account, playerName: "Nina", worldId: "nebelwald", level: 9,
                score: 500, bestCombo: 4, durationMs: 90_000, collected: RarityCounts(common: 5),
                recordedAt: "2026-12-11T10:00:00.000Z"))
        }

        /// Steht alles von Nina noch da - Spielstand UND Warteschlangen?
        var intact: Bool {
            outbox.hasAnythingPending(account: AccountDeletionTests.account) && save.load().level == 9
                && save.load().cloudId == AccountDeletionTests.account
        }

        /// Ist nichts von Nina mehr da - weder Spielstand noch Warteschlange?
        var wiped: Bool {
            !outbox.hasAnythingPending(account: AccountDeletionTests.account) && save.load().level != 9
        }
    }

    private static let stats = RunStats(
        worldId: "nebelwald", score: 500, bestCombo: 4, bestMultiplier: 1,
        collected: RarityCounts(common: 5), totalCollected: 5, missed: 0, xpGained: 60, durationMs: 90_000)

    private static let progression = ProgressionResult(
        levelsGained: 0, newLevel: 1, talentPointsGained: 0, coinsGained: 10, unlockedWorldIds: [],
        unlockedAchievementIds: [], isNewBestScore: false)

    private func makeFlow(_ server: FakeServer, _ device: Device, deleteTimeoutMs: Double = 1_000) -> AccountFlow {
        AccountFlow(backend: server, saveSystem: device.save, backendURL: Self.url, outbox: device.outbox,
                    deleteTimeoutMs: deleteTimeoutMs, nowMs: { Self.now })
    }

    private func signedInServer() async -> FakeServer {
        let server = FakeServer()
        await server.setStored(Self.session)
        await server.setRpcResult("delete_own_account", .bool(true))
        return server
    }

    @Test("Erfolg: erst der Server, dann Spielstand, Outbox und Sitzung auf dem Geraet")
    func deletesServerThenDevice() async {
        let device = Device()
        #expect(device.intact)
        let server = await signedInServer()

        let result = await makeFlow(server, device).deleteAccount(session: Self.session, confirmation: " Nina ",
                                                                  online: true)

        #expect(outcome(result) == nil)
        #expect(await server.log == ["rpc delete_own_account", "signOut"])
        #expect(await server.storedSession() == nil)
        #expect(device.outbox.activeAccountId == nil)
        #expect(device.wiped)
        #expect(device.outbox.pendingEvents(account: Self.account).isEmpty)
        #expect(device.outbox.botVictories(account: Self.account).isEmpty)
        #expect(device.outbox.pendingCosmetics(account: Self.account) == nil)
        #expect(device.outbox.pendingBestScore(account: Self.account) == nil)
        #expect(device.save.load().cloudId == nil)
        #expect(device.save.load().coins == SaveData().coins)
        // Geraeteeinstellungen gehoeren niemandem und bleiben.
        #expect(device.save.load().hapticsEnabled == false)
    }

    @Test("Erfolg raeumt nur das geloeschte Konto, nicht die Warteschlange eines anderen")
    func keepsOtherAccountsQueue() async {
        let device = Device()
        let server = await signedInServer()
        _ = await makeFlow(server, device).deleteAccount(session: Self.session, confirmation: "nina", online: true)
        #expect(device.outbox.pendingCount(account: Self.otherAccount) == 1)
    }

    @Test("Ohne Netz: nichts gesendet, nichts lokal geloescht")
    func offlineKeepsEverything() async {
        let device = Device()
        let server = await signedInServer()
        let result = await makeFlow(server, device).deleteAccount(session: Self.session, confirmation: "nina",
                                                                  online: false)
        #expect(outcome(result) == AccountFailure(.offline, AccountText.deleteOffline))
        #expect(await server.log.isEmpty)
        #expect(device.intact)
        #expect(await server.storedSession() == Self.session)
    }

    @Test("Funkloch waehrend des Aufrufs: verstaendliche Meldung, lokal bleibt alles")
    func unreachableKeepsEverything() async {
        let device = Device()
        let server = await signedInServer()
        await server.failRpc(with: .unreachable)
        let result = await makeFlow(server, device).deleteAccount(session: Self.session, confirmation: "nina",
                                                                  online: true)
        #expect(outcome(result) == AccountFailure(.offline, AccountText.deleteUnreachable))
        #expect(await server.log == ["rpc delete_own_account"])
        #expect(device.intact)
        #expect(device.outbox.activeAccountId == Self.account)
        #expect(await server.storedSession() == Self.session)
    }

    @Test("Zeitueberschreitung: ehrlich 'unklar', lokal bleibt alles fuer den zweiten Versuch")
    func timeoutKeepsEverything() async {
        let device = Device()
        let server = await signedInServer()
        await server.setRpcDelay(milliseconds: 500)
        let result = await makeFlow(server, device, deleteTimeoutMs: 20)
            .deleteAccount(session: Self.session, confirmation: "nina", online: true)
        #expect(outcome(result) == AccountFailure(.server, AccountText.deleteTimeout))
        #expect(device.intact)
        #expect(await server.storedSession() == Self.session)
    }

    @Test("Admin-Konto: der Server lehnt ab, die App sagt warum")
    func adminRejected() async {
        let device = Device()
        let server = await signedInServer()
        await server.failRpc(with: .rejected("Admin-Konten werden nicht in der App geloescht"))
        let result = await makeFlow(server, device).deleteAccount(session: Self.session, confirmation: "nina",
                                                                  online: true)
        #expect(outcome(result) == AccountFailure(.rejected, AccountText.deleteAdminBlocked))
        #expect(device.intact)
    }

    @Test("Sitzung abgelaufen: Hinweis zur Neuanmeldung, nichts geloescht")
    func sessionMissing() async {
        let device = Device()
        let server = await signedInServer()
        await server.failRpc(with: .missingSession)
        let result = await makeFlow(server, device).deleteAccount(session: Self.session, confirmation: "nina",
                                                                  online: true)
        #expect(outcome(result) == AccountFailure(.session, AccountText.sessionLost))
        #expect(device.intact)
    }

    @Test("Unerwartete Antwort statt true: nichts lokal loeschen")
    func unexpectedAnswerKeepsEverything() async {
        let device = Device()
        let server = await signedInServer()
        await server.setRpcResult("delete_own_account", .null)
        let result = await makeFlow(server, device).deleteAccount(session: Self.session, confirmation: "nina",
                                                                  online: true)
        #expect(outcome(result) == AccountFailure(.server, AccountText.invalidResponse))
        #expect(device.intact)
        #expect(await server.log == ["rpc delete_own_account"])
    }

    @Test("Falscher Name zur Bestaetigung: nichts gesendet")
    func nameMismatch() async {
        let device = Device()
        let server = await signedInServer()
        let result = await makeFlow(server, device).deleteAccount(session: Self.session, confirmation: "nin",
                                                                  online: true)
        #expect(outcome(result) == AccountFailure(.validation, AccountText.deleteNameMismatch))
        #expect(await server.log.isEmpty)
        #expect(device.intact)
    }

    @Test("Abmelden scheitert nach der Loeschung am Netz: trotzdem Erfolg, Geraet ist leer")
    func signOutFailureAfterDeletion() async {
        let device = Device()
        let server = await signedInServer()
        await server.failSignOut(with: .unreachable, keepsSession: false)
        let result = await makeFlow(server, device).deleteAccount(session: Self.session, confirmation: "nina",
                                                                  online: true)
        #expect(outcome(result) == nil)
        #expect(device.wiped)
    }

    @Test("Namensvergleich: Gross/klein und Rand egal; ohne bekannten Namen genuegt die Rueckfrage")
    func confirmationRule() {
        #expect(AccountRules.deletionConfirmed("  NINA ", alias: "nina"))
        #expect(!AccountRules.deletionConfirmed("nina2", alias: "nina"))
        #expect(!AccountRules.deletionConfirmed("", alias: "nina"))
        #expect(AccountRules.deletionConfirmed("", alias: nil))
        #expect(AccountRules.deletionConfirmed("", alias: ""))
    }
}
