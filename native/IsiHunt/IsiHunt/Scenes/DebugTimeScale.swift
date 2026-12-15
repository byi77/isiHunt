import Foundation

/// Zeitraffer fuer die UI-Tests im Simulator - die native Entsprechung zu
/// `npm run playtest -- --sim`.
///
/// Wofuer: Eine Runde dauert 90 Sekunden. Die UI-Tests (`IsiHuntUITests`)
/// spielen Solo, Bot, Tageslauf, Endlos und Online-Duell nacheinander; in
/// Echtzeit waere das eine halbe Stunde Warten. Eingeschaltet ueber die
/// Umgebungsvariable `ISIHUNT_TIMESCALE=<n>` beim Start. Die Spielszene
/// rechnet dann je Frame `n` Regelschritte mit dem normalen Delta, die
/// Demo-Bots im Online-Duell kuerzen ihre Wanduhr-Runde um denselben Faktor.
///
/// Was das nicht prueft: Bildrate, Tweens und das Spielgefuehl in Echtzeit -
/// dafuer bleibt der Lauf ohne Zeitraffer auf dem Geraet.
///
/// Der Release-Build kennt den Schalter nicht: dort ist der Faktor immer 1
/// (CLAUDE.md "Debug-Tasten").
enum DebugTimeScale {
    #if DEBUG
    static let substeps: Int = {
        let requested = Int(ProcessInfo.processInfo.environment["ISIHUNT_TIMESCALE"] ?? "") ?? 1
        return Swift.min(Swift.max(1, requested), DebugTuning.maxTimeScale)
    }()
    #else
    static let substeps = 1
    #endif

    /// Fuer Wanduhr-Zeiten der Demo-Server: so viel kuerzer laeuft eine Runde.
    static var factor: Double { Double(substeps) }
}
