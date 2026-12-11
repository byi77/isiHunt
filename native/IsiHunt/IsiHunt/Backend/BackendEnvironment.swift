import Foundation

/// Supabase-Zugang der App - derselbe wie im Web (`src/config/backend.ts`).
///
/// Die Werte stehen nicht im Quelltext: Die Build-Phase "Backend-Zugang aus
/// .env.production" (`native/IsiHunt/scripts/generate-backend-config.sh`)
/// traegt sie aus der `.env.production` des Web-Spiels in die Info.plist des
/// Produkts ein. Fehlen sie, laeuft die App wie das Web ohne Online-Dienst -
/// und bleibt dann am Konto-Bildschirm stehen (ADR-0026).
///
/// Der Schluessel ist der oeffentliche `publishable`-Schluessel. Er gewaehrt
/// fuer sich keine Rechte; was mit ihm geht, legen die Zugriffsregeln der
/// Datenbank fest. Der `service_role`-Schluessel darf hier nie landen.
enum BackendEnvironment {
    static let url = value(for: "IsiHuntBackendURL")
    static let publishableKey = value(for: "IsiHuntBackendKey")

    private static func value(for key: String) -> String {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}
