import Foundation

/// Oeffentliche Rechtstexte. Apple verlangt den Link zur Datenschutzerklaerung
/// auch in der App selbst (Guideline 5.1.1(i)), nicht nur in App Store Connect.
/// Die Seite liegt in `public/` und kommt mit jedem Web-Deploy auf GitHub Pages.
enum LegalLinks {
    static let privacyPolicy = URL(string: "https://byi77.github.io/isiHunt/datenschutz.html")!
}

/// Lizenztexte der Swift-Pakete im App-Paket (`scripts/collect-licenses.sh`).
enum LicenseNotice {
    static let resourceName = "Licenses"
    static let resourceExtension = "txt"

    static func text(in bundle: Bundle = .main) -> String {
        guard let url = bundle.url(forResource: resourceName, withExtension: resourceExtension),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            // Fehlt die Datei, ist der Build kaputt - lieber sichtbar als leer.
            return "Lizenztexte fehlen in diesem Build."
        }
        return text
    }
}
