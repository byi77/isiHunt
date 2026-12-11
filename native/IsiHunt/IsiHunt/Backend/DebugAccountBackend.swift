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
        case .signUp, .signIn, .signedIn: nil
        }
    }

    var startsInSignUp: Bool { self == .signUp || self == .nameTaken }
}

actor DebugAccountBackend: AccountBackend {
    private let demo: AccountDemo
    private var stored: AccountSession?

    init(demo: AccountDemo) {
        self.demo = demo
        stored = demo == .signedIn
            ? AccountSession(userId: "00000000-0000-4000-8000-000000000001", metadataAlias: "nina",
                             email: "nina@demo.invalid", expiresAt: Date().timeIntervalSince1970 + 3_600)
            : nil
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

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        guard function == "get_profile_progress" else { throw BackendFailure.rejected("Demo kennt \(function) nicht") }
        var data = try JSONDecoder().decode(RawJSON.self, from: JSONEncoder().encode(SaveData()))
        if case .object(var fields) = data {
            fields["playerName"] = "Nina"
            fields["level"] = 12
            fields["coins"] = 640
            fields["totalRuns"] = 48
            fields["bestScore"] = 18_400
            data = .object(fields)
        }
        return .array([["data": data, "total_xp": 0, "updated_at": "2026-12-11T10:00:00.000Z"]])
    }
}
#endif
