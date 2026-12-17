import AuthenticationServices
import GoogleSignIn
import IsiHuntCore
import UIKit

/// Oeffnet das Blatt von Apple oder Google und liefert das Identitaetstoken
/// (SOCIAL_LOGIN_PLAN.md Schritt 3/4).
///
/// Ein Protokoll, damit der Debug-Demo-Server die echten Blaetter gegen
/// Schein-Tokens tauschen kann (`DebugSocialSignIn`): Sign in with Apple ist
/// im Simulator unzuverlaessig, und am Produktionsserver wird nicht
/// automatisiert getestet (ADR-0046).
@MainActor
protocol SocialCredentialProvider: AnyObject {
    /// Ob der Knopf erscheint. Google braucht eine Client-ID im Build.
    func isAvailable(_ provider: SocialProvider) -> Bool
    /// Wirft `SocialAuthFailure`.
    func credential(for provider: SocialProvider) async throws -> SocialCredential
}

/// Die echten Blaetter.
@MainActor
final class SystemSocialSignIn: NSObject, SocialCredentialProvider {
    private var appleContinuation: CheckedContinuation<ASAuthorization, Error>?
    private var appleController: ASAuthorizationController?

    override init() {
        super.init()
        if let clientID = BackendEnvironment.googleClientID {
            // Ausdruecklich statt nur ueber `GIDClientID`: Ohne Konfiguration
            // wirft das SDK eine Objective-C-Ausnahme statt eines Fehlers.
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        }
    }

    func isAvailable(_ provider: SocialProvider) -> Bool {
        switch provider {
        case .apple: true
        case .google: BackendEnvironment.googleClientID != nil
        }
    }

    func credential(for provider: SocialProvider) async throws -> SocialCredential {
        switch provider {
        case .apple: try await appleCredential()
        case .google: try await googleCredential()
        }
    }

    // MARK: Apple

    private func appleCredential() async throws -> SocialCredential {
        let rawNonce = SocialNonce.random()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        // Nur die Adresse (E8): Der Spielername kommt aus der App. Ganz ohne
        // Bereich anzulegen ist bei Supabase ungeprueft.
        request.requestedScopes = [.email]
        request.nonce = SocialNonce.sha256Hex(rawNonce)

        let authorization: ASAuthorization
        do {
            authorization = try await withCheckedThrowingContinuation { continuation in
                appleContinuation = continuation
                let controller = ASAuthorizationController(authorizationRequests: [request])
                controller.delegate = self
                controller.presentationContextProvider = self
                appleController = controller
                controller.performRequests()
            }
        } catch let error as ASAuthorizationError where error.code == .canceled {
            throw SocialAuthFailure.canceled
        } catch {
            throw SocialAuthFailure.failed(error.localizedDescription)
        }
        guard let apple = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = apple.identityToken, let token = String(data: tokenData, encoding: .utf8)
        else { throw SocialAuthFailure.failed("Apple lieferte kein Identitaetstoken") }
        let code = apple.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        return SocialCredential(provider: .apple, idToken: token, rawNonce: rawNonce, authorizationCode: code)
    }

    // MARK: Google

    private func googleCredential() async throws -> SocialCredential {
        guard BackendEnvironment.googleClientID != nil else { throw SocialAuthFailure.notConfigured }
        guard let presenter = Self.topViewController() else {
            throw SocialAuthFailure.failed("Kein Fenster fuer das Google-Blatt")
        }
        let rawNonce = SocialNonce.random()
        let result: GIDSignInResult
        do {
            // Eigener Nonce (GoogleSignIn >= 9): Google bekommt den Hash,
            // Supabase den Rohwert - wie bei Apple, ohne "Skip nonce check".
            result = try await GIDSignIn.sharedInstance.signIn(
                withPresenting: presenter, hint: nil, additionalScopes: nil, nonce: SocialNonce.sha256Hex(rawNonce))
        } catch let error as GIDSignInError where error.code == .canceled {
            throw SocialAuthFailure.canceled
        } catch {
            throw SocialAuthFailure.failed(error.localizedDescription)
        }
        guard let token = result.user.idToken?.tokenString else {
            throw SocialAuthFailure.failed("Google lieferte kein Identitaetstoken")
        }
        return SocialCredential(provider: .google, idToken: token, rawNonce: rawNonce,
                                accessToken: result.user.accessToken.tokenString)
    }

    private static func topViewController() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

extension SystemSocialSignIn: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    nonisolated func authorizationController(controller: ASAuthorizationController,
                                             didCompleteWithAuthorization authorization: ASAuthorization)
    {
        MainActor.assumeIsolated {
            appleContinuation?.resume(returning: authorization)
            appleContinuation = nil
            appleController = nil
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated {
            appleContinuation?.resume(throwing: error)
            appleContinuation = nil
            appleController = nil
        }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}

/// Beobachtet, ob der Spieler Sign in with Apple in den Einstellungen
/// entfernt hat (TN3194) - dann endet die Sitzung in der App.
@MainActor
enum AppleCredentialWatch {
    /// `true`, wenn Apple die Verbindung ausdruecklich als widerrufen meldet.
    /// `notFound` gilt bewusst nicht: Das meldet der Simulator auch fuer
    /// gueltige Konten.
    static func isRevoked(appleUserId: String) async -> Bool {
        await withCheckedContinuation { continuation in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: appleUserId) { state, _ in
                continuation.resume(returning: state == .revoked)
            }
        }
    }

    static var revokedNotification: Notification.Name {
        ASAuthorizationAppleIDProvider.credentialRevokedNotification
    }
}
