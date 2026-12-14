import Foundation
import Testing
@testable import IsiHuntCore

/// Profil und Namensaenderung gegen Referenzdaten aus dem echten TS-Code
/// (`fixtures/profile.fixtures.ts`).
@Suite("Profil gegen TypeScript-Referenz")
struct ProfileFixtureTests {
    private static let fixture = Fixtures.load("profile")

    private static func rendered(_ call: JSONValue) -> String {
        let params = call["params"].object
        let parts = params.keys.sorted().map { "\($0)=\"\(params[$0]!.string)\"" }
        return (["rpc", call["fn"].string] + parts).joined(separator: " ")
    }

    @Test("Bereinigung, Funktionen und Parameter wie CloudSystem.ts")
    func renameCalls() async {
        let account = Self.fixture["account"].string
        let session = AccountSession(userId: account, metadataAlias: "nina", email: nil, expiresAt: .greatestFiniteMagnitude)
        for entry in Self.fixture["rename"].array {
            let input = entry["input"].string
            #expect(PlayerName.sanitize(input) == entry["sanitized"].string, "\(input)")

            let server = FakeServer()
            await server.setRpcResult("is_player_name_available", .bool(true))
            await server.setRpcResult("update_profile_identity", .bool(true))
            let save = SaveSystem(storage: InMemorySaveStorage())
            let flow = AccountFlow(backend: server, saveSystem: save, backendURL: "https://x.supabase.co")
            _ = await flow.renamePlayer(session: session, name: input, online: true)
            let sent = await server.log.filter { $0.hasPrefix("rpc ") }

            let expected = entry["calls"].array.map(Self.rendered)
            if ProfileRules.renameTarget(input) != nil {
                #expect(sent == expected, "\(input)")
            } else {
                // Bewusste Abweichung: Zu kurze Namen prueft die App vorher,
                // das Web laesst sie vom Server ablehnen.
                #expect(sent.isEmpty, "\(input)")
            }
        }
    }

    @Test("Antworten lesen wie CloudSystem.ts: nur true ist frei, Meldungen bleiben Fehler")
    func answerReading() async {
        let session = AccountSession(userId: "account-1", metadataAlias: "nina", email: nil, expiresAt: .greatestFiniteMagnitude)
        let answers: [String: RawJSON] = ["true": .bool(true), "false": .bool(false), "null": .null, "text": .string("true")]
        for entry in Self.fixture["answers"].array {
            let name = entry["name"].string
            let available = entry["available"]
            guard let raw = answers[name] else {
                // Meldungen des Servers: das Web gibt sie als Fehler weiter.
                #expect(available["ok"].bool == false, "\(name)")
                continue
            }
            let server = FakeServer()
            await server.setRpcResult("is_player_name_available", raw)
            await server.setRpcResult("update_profile_identity", .bool(true))
            let flow = AccountFlow(backend: server, saveSystem: SaveSystem(storage: InMemorySaveStorage()),
                                   backendURL: "https://x.supabase.co")
            let result = await flow.renamePlayer(session: session, name: "Luna", online: true)
            let webFree = available["value"].bool
            if webFree {
                #expect((try? result.get()) != nil, "\(name)")
            } else {
                #expect(result == .failure(AccountFailure(.rejected, AccountText.renameTaken)), "\(name)")
            }
        }
    }

    @Test("Die Absagen des Servers stehen in der Allowlist der App")
    func knownRejectionsAreFinal() {
        for entry in Self.fixture["answers"].array where ["taken", "format"].contains(entry["name"].string) {
            let message = entry["updated"]["error"].string
            #expect(AccountFlow.renameFailure(for: BackendFailure.rejected(message)).kind == .rejected, "\(message)")
        }
        let network = Self.fixture["answers"].array.first { $0["name"].string == "network" }!
        #expect(AccountFlow.renameFailure(for: BackendFailure.rejected(network["updated"]["error"].string)).kind != .rejected)
    }

    @Test("Offline gewaehlter Name ueberlebt den Profilabgleich wie im Web")
    func offlineNameSurvivesPull() {
        let reference = Self.fixture["offlineName"]
        let save = SaveSystem(storage: InMemorySaveStorage())
        save.setPlayerName("Nina")
        save.setOfflinePlayerName(" luna 7")
        #expect(save.load().playerName == reference["afterOffline"]["playerName"].string)
        #expect(save.load().pendingPlayerName == reference["afterOffline"]["pendingPlayerName"].optionalString)

        var remote = SaveData()
        remote.playerName = reference["remote"]["playerName"].string
        remote.level = reference["remote"]["level"].int
        remote.coins = reference["remote"]["coins"].int
        let pulled = save.adoptRemote(saveRawForTest(remote), cloudId: "account-1")
        #expect(pulled.playerName == reference["afterPull"]["playerName"].string)
        #expect(pulled.pendingPlayerName == reference["afterPull"]["pendingPlayerName"].optionalString)
        #expect(pulled.level == reference["afterPull"]["level"].int)
        #expect(pulled.coins == reference["afterPull"]["coins"].int)

        save.setPlayerName(pulled.pendingPlayerName ?? "")
        #expect(save.load().playerName == reference["afterConfirm"]["playerName"].string)
        #expect(save.load().pendingPlayerName == reference["afterConfirm"]["pendingPlayerName"].optionalString)
    }

    @Test("Spielzeit wie formatPlayTime")
    func playTime() {
        for entry in Self.fixture["playTime"].array {
            #expect(ProfileRules.formatPlayTime(entry["ms"].double) == entry["text"].string, "\(entry["ms"].double)")
        }
    }
}
