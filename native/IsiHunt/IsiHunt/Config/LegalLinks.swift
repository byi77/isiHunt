import Foundation

/// Oeffentliche Rechtstexte. Apple verlangt den Link zur Datenschutzerklaerung
/// auch in der App selbst (Guideline 5.1.1(i)), nicht nur in App Store Connect.
/// Die Seite liegt in `public/` und kommt mit jedem Web-Deploy auf GitHub Pages.
enum LegalLinks {
    static let privacyPolicy = URL(string: "https://byi77.github.io/isiHunt/datenschutz.html")!
}
