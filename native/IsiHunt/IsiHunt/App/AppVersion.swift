import Foundation

/// Die Versionsnummer, wie sie ein Fehlerbericht braucht (CLAUDE.md Regel 9):
/// `v<CFBundleShortVersionString> (<CFBundleVersion>)`.
///
/// Die Build-Nummer ist die Repo-Version aus `package.json`. Die Build-Phase
/// "Build-Nummer aus package.json" (`scripts/stamp-build-version.sh`) traegt
/// sie bei jedem Build in die Info.plist des Produkts ein - so zeigt auch ein
/// Entwickler-Build auf dem iPhone, welcher Stand darauf laeuft.
enum AppVersion {
    static let label: String = {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "v\(short) (\(build))"
    }()
}
