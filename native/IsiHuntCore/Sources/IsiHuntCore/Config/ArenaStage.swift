import Foundation

/// Stufen der Arena (N-16, Schritt 1 des Arena-Umbaus).
///
/// Duenne Schicht ueber `Worlds`: Stufe n ist die n-te Welt aus `Worlds.all`.
/// Die Welt-IDs bleiben, weil der Server sie prueft und mit ihren Faktoren
/// rechnet (Punkte-Obergrenze, Endlos, Duellraeume, Bonusrunden) - so braucht
/// die Umbenennung keine Migration, und aeltere Builds schicken weiter
/// dieselben IDs. Nur was der Spieler liest, spricht von Stufen.
public enum ArenaStage {
    /// Anzahl der Stufen - eine je Welt.
    public static var count: Int { Worlds.all.count }

    /// Stufen zaehlen ab 1, weil der Spieler sie so liest.
    public static var all: ClosedRange<Int> { 1...count }

    /// Stufen ausserhalb des Bereichs werden auf den Rand gezogen statt
    /// abzustuerzen - eine Anzeige darf nie die Runde verhindern.
    public static func clamp(_ stage: Int) -> Int {
        Swift.min(Swift.max(stage, 1), count)
    }

    public static func world(_ stage: Int) -> WorldDef {
        Worlds.all[clamp(stage) - 1]
    }

    public static func worldId(_ stage: Int) -> String {
        world(stage).id
    }

    /// Unbekannte IDs zaehlen als Stufe 1 - wie `Worlds.get`, das auf die
    /// Startwelt faellt. Sonst zeigte die Anzeige eine andere Stufe als die
    /// Runde, die tatsaechlich gespielt wird.
    public static func stage(of worldId: String) -> Int {
        (Worlds.all.firstIndex { $0.id == worldId } ?? 0) + 1
    }

    public static func unlockLevel(_ stage: Int) -> Int {
        world(stage).unlockLevel
    }

    public static func isUnlocked(_ stage: Int, level: Int) -> Bool {
        all.contains(stage) && unlockLevel(stage) <= level
    }

    /// Hoechste waehlbare Stufe. Mindestens 1, auch fuer Level 0 eines
    /// unfertigen Spielstands - die Startstufe ist immer spielbar.
    public static func highestUnlocked(level: Int) -> Int {
        Swift.max(1, Worlds.unlocked(level: level).count)
    }

    /// Erste Stufe, die beim gegebenen Level noch gesperrt ist; `nil`, wenn
    /// alle offen sind.
    public static func nextLocked(level: Int) -> Int? {
        let next = highestUnlocked(level: level) + 1
        return all.contains(next) && !isUnlocked(next, level: level) ? next : nil
    }

    // MARK: Texte

    /// "Stufe 3" - Fliesstext, Erfolge, Ziele.
    public static func name(_ stage: Int) -> String {
        "Stufe \(clamp(stage))"
    }

    public static func name(worldId: String) -> String {
        name(stage(of: worldId))
    }

    /// "STUFE 3" - Ueberschriften und Kopfzeilen in Versalien.
    public static func label(_ stage: Int) -> String {
        name(stage).uppercased()
    }

    public static func label(worldId: String) -> String {
        label(stage(of: worldId))
    }

    /// "S3" - fuer schmale Reiter wie in der Bestenliste.
    public static func shortName(_ stage: Int) -> String {
        "S\(clamp(stage))"
    }
}
