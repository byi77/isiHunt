import Foundation

/// Regel einer Runde (N-16, Schritt 2 des Arena-Umbaus).
///
/// Die Eigenheit (`WorldModifier`) haengt nicht mehr an der Stufe, sondern
/// gilt fuer alle Spieler gleich: in Jagd, Tageslauf und Bonusrunde die Regel
/// des Tages, in Endlos die Regel des Starttags, im Duell die Regel des
/// gemeinsamen Seeds. Hindernis, Schwierigkeit, Faktoren und Weltbeute
/// bleiben an der Stufe - sie sind Teil der Schwierigkeit, die der Spieler
/// waehlt.
///
/// Der Server kennt keine Eigenheiten; er prueft Punkte ueber die gemeldeten
/// Relikte und den Punktefaktor der Welt (`max_plausible_score`). Die Regel
/// ist deshalb reine Client-Sache und braucht keine Migration.
public enum ArenaRule {
    /// Moegliche Regeln in fester Reihenfolge. Die Ableitung waehlt per Index
    /// (`Hash mod Anzahl`) - wer umsortiert, einfuegt oder entfernt, gibt
    /// jedem Tag und jedem Seed eine andere Regel. Geraete mit altem und neuem
    /// Build saehen dann am selben Tag verschiedene Regeln. Neue Regeln nur
    /// zusammen mit einer bewussten Umstellung (Testwerte in
    /// `ArenaRuleTests` schlagen dann an).
    public static let order: [WorldModifier] = [.none, .inertia, .shortLived, .blink, .rareBonus]

    /// FNV-1a 32 Bit. Bewusst nicht Swift `Hasher`/`hashValue`: Die sind pro
    /// Prozess zufaellig gesalzen, die Regel muss aber auf allen Geraeten und
    /// ueber App-Starts hinweg gleich ausfallen.
    static let fnvOffsetBasis: UInt32 = 2_166_136_261
    static let fnvPrime: UInt32 = 16_777_619

    /// Ueber die UTF-8-Bytes, damit die Rechnung nicht von der internen
    /// String-Darstellung abhaengt.
    public static func fnv1a32(_ text: String) -> UInt32 {
        var hash = fnvOffsetBasis
        for byte in text.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* fnvPrime
        }
        return hash
    }

    /// Regel zu einem beliebigen gemeinsamen Schluessel.
    public static func rule(forKey key: String) -> WorldModifier {
        order[Int(fnv1a32(key) % UInt32(order.count))]
    }

    /// Regel des Tages - Schluessel wie `ChallengeSystem.dailyKey`
    /// ("2026-12-16"), also derselbe Kalendertag wie der Tageslauf.
    public static func daily(dayKey: String) -> WorldModifier {
        rule(forKey: dayKey)
    }

    public static func today(_ date: Date = Date(), calendar: Calendar = .current) -> WorldModifier {
        daily(dayKey: ChallengeSystem.dailyKey(for: date, calendar: calendar))
    }

    /// Duelle leiten die Regel aus dem Seed der Runde ab, nicht aus dem
    /// Datum: Alle Teilnehmer haben denselben Seed (der Server legt ihn im
    /// Raum ab), aber nicht zwingend denselben Kalendertag - ueber Mitternacht
    /// oder Zeitzonen hinweg saehen sie sonst verschiedene Regeln.
    public static func duel(seed: String) -> WorldModifier {
        rule(forKey: seed)
    }

    /// Endlos haelt die Regel des Starttags fuer die ganze Sitzung, damit
    /// eine Serie ueber Mitternacht nicht mitten im Lauf die Regel wechselt.
    /// Ohne festgehaltene Regel (alter Zustand) gilt der aktuelle Tag.
    public static func endless(
        _ state: EndlessState, now: Date = Date(), calendar: Calendar = .current
    ) -> WorldModifier {
        state.rule ?? today(now, calendar: calendar)
    }
}
