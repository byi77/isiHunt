#if DEBUG
import Foundation
import IsiHuntCore

/// Schein-Blaetter fuer Apple und Google - nur mit `-IsiHuntAccountDemo`.
///
/// Die UI-Tests fahren damit Anmelden, Namensschritt, Verbinden und Loeschen,
/// ohne dass ein echtes Anbieterblatt erscheint (im Simulator unzuverlaessig)
/// oder ein Token den echten Server erreicht: Der Demo-Server nimmt sie an,
/// ohne sie zu pruefen.
@MainActor
final class DebugSocialSignIn: SocialCredentialProvider {
    private let demo: AccountDemo

    init(demo: AccountDemo) {
        self.demo = demo
    }

    func isAvailable(_ provider: SocialProvider) -> Bool { true }

    func credential(for provider: SocialProvider) async throws -> SocialCredential {
        // Kurz wie ein Blatt, das auf- und zugeht.
        try? await Task.sleep(nanoseconds: 300_000_000)
        if demo == .googleCancel, provider == .google { throw SocialAuthFailure.canceled }
        return SocialCredential(provider: provider, idToken: "demo-\(provider.rawValue)-token",
                                rawNonce: SocialNonce.random(),
                                authorizationCode: provider == .apple ? "demo-apple-code" : nil)
    }
}
#endif
