import Foundation

/// Erfolge mit sichtbaren Raengen - Port von `src/config/achievements.ts`.
public struct AchievementDef: Sendable {
    public let id: String
    public let name: String
    public let description: String
    /// 1 = Einstieg, hoehere Werte markieren schwierigere Raenge.
    public let rank: Int
    /// Steigende Einmalbelohnung aus `Balance.achievementCoinReward`.
    public let coinReward: Int
    /// Wird nach jedem Run geprueft; `run` ist der soeben beendete Run.
    public let check: @Sendable (SaveData, RunStats) -> Bool
}

public enum Achievements {
    // Spielzeit-Schwellen werden wie in TS aus Stunden gerechnet.
    private static let msPerHour: Double = 60 * 60 * 1000
    private static let thousandsSeparator = "."
    private static let groupSize = 3

    private static func make(
        _ id: String, _ name: String, _ description: String, _ rank: Int,
        _ check: @escaping @Sendable (SaveData, RunStats) -> Bool
    ) -> AchievementDef {
        AchievementDef(
            id: id, name: name, description: description, rank: rank,
            coinReward: Balance.shared.achievementCoinReward(rank), check: check
        )
    }

    private static func totalRelics(_ save: SaveData) -> Int {
        save.collected.total
    }

    private static func totalTalentRanks(_ save: SaveData) -> Double {
        save.talents.raw.values.reduce(0, +)
    }

    /// `toLocaleString('de-DE')` fuer ganze Zahlen - von Hand, damit das
    /// Ergebnis nicht an der Locale-Datenbank des Geraets haengt.
    static func formatGerman(_ value: Double) -> String {
        let negative = value < 0
        let digits = Array(String(Int(abs(value).rounded())))
        var out = ""
        for (offset, digit) in digits.enumerated() {
            if offset > 0 && (digits.count - offset) % groupSize == 0 { out += thousandsSeparator }
            out.append(digit)
        }
        return negative ? "-" + out : out
    }

    /// Die drei Sterne einer Welt als Erfolge. Der Rang steigt mit Stern und
    /// Welt (`rankOffset`), damit spaete Welten mehr zahlen.
    private static func worldStarAchievements(_ def: WorldStarDef) -> [AchievementDef] {
        // Die Sterne haengen weiter an der Welt-ID, der Spieler kennt sie
        // aber nur als Stufe (Arena, N-16).
        let worldName = ArenaStage.name(worldId: def.worldId)
        let descriptions = [
            "\(worldName): Erreiche \(formatGerman(def.scores.0)) Punkte in einer Jagd.",
            "\(worldName): Erreiche \(formatGerman(def.scores.1)) Punkte in einer Jagd.",
            "\(worldName): \(WorldStars.describeGoal(def.goalMetric, formatGerman(def.goalTarget)))",
        ]
        return descriptions.enumerated().map { index, description in
            let star = index + 1
            return make(
                WorldStars.achievementId(def, star: star),
                "\(worldName) \(String(repeating: "\u{2605}", count: star))",
                description,
                star + def.rankOffset
            ) { _, run in WorldStars.earns(def, star: star, run) }
        }
    }

    public static let all: [AchievementDef] = [
        make("first_hunt", "Die erste Jagd", "Beende deinen ersten Run.", 1) { save, _ in save.totalRuns >= 1 },
        make("combo_10", "Im Flow", "Erreiche eine Combo von 10.", 1) { save, _ in save.bestCombo >= 10 },
        make("combo_25", "Unaufhaltsam", "Erreiche eine Combo von 25.", 2) { save, _ in save.bestCombo >= 25 },
        make("combo_50", "Trance", "Erreiche eine Combo von 50.", 3) { save, _ in save.bestCombo >= 50 },
        make("combo_75", "Lichtkette", "Erreiche eine Combo von 75.", 4) { save, _ in save.bestCombo >= 75 },
        make("combo_100", "Sternensturm", "Erreiche eine Combo von 100.", 5) { save, _ in save.bestCombo >= 100 },
        make("combo_125", "Tagesj\u{00E4}ger", "Schlie\u{00DF}e insgesamt 7 Tagesl\u{00E4}ufe ab.", 6) { save, _ in save.totalDailyRuns >= 7 },
        make("combo_150", "Tagesh\u{00FC}ter", "Schlie\u{00DF}e insgesamt 30 Tagesl\u{00E4}ufe ab.", 7) { save, _ in save.totalDailyRuns >= 30 },
        make("first_rare", "Etwas Blaues", "Sammle dein erstes seltenes Relikt.", 1) { save, _ in save.collected.rare >= 1 },
        make("rare_10", "Blaue Spur", "Sammle 10 seltene Relikte.", 2) { save, _ in save.collected.rare >= 10 },
        make("rare_50", "Blauer Stern", "Sammle 50 seltene Relikte.", 3) { save, _ in save.collected.rare >= 50 },
        make("rare_100", "Blaues Feuer", "Sammle 100 seltene Relikte.", 4) { save, _ in save.collected.rare >= 100 },
        make("rare_250", "Azurw\u{00E4}chter", "Sammle 250 seltene Relikte.", 5) { save, _ in save.collected.rare >= 250 },
        make("first_epic", "Episch!", "Sammle dein erstes episches Relikt.", 1) { save, _ in save.collected.epic >= 1 },
        make("epic_10", "Epischer Funke", "Sammle 10 epische Relikte.", 2) { save, _ in save.collected.epic >= 10 },
        make("epic_25", "Epische Macht", "Sammle 25 epische Relikte.", 3) { save, _ in save.collected.epic >= 25 },
        make("epic_50", "Epischer Orbit", "Sammle 50 epische Relikte.", 4) { save, _ in save.collected.epic >= 50 },
        make("epic_100", "Kosmische Macht", "Sammle 100 epische Relikte.", 5) { save, _ in save.collected.epic >= 100 },
        make("first_legendary", "Legend\u{00E4}r", "Sammle dein erstes legend\u{00E4}res Relikt.", 1) { save, _ in save.collected.legendary >= 1 },
        make("legendary_3_run", "Gl\u{00FC}cksstr\u{00E4}hne", "Sammle drei legend\u{00E4}re Relikte in einem Run.", 2) { _, run in run.collected.legendary >= 3 },
        make("legendary_10", "Legend\u{00E4}rer J\u{00E4}ger", "Sammle 10 legend\u{00E4}re Relikte.", 3) { save, _ in save.collected.legendary >= 10 },
        make("legendary_25", "Meister des Lichts", "Sammle 25 legend\u{00E4}re Relikte.", 4) { save, _ in save.collected.legendary >= 25 },
        make("legendary_50", "Mythischer Sammler", "Sammle 50 legend\u{00E4}re Relikte.", 5) { save, _ in save.collected.legendary >= 50 },
        make("score_1000", "Vierstellig", "Erreiche 1.000 Punkte in einem Run.", 1) { save, _ in save.bestScore >= 1000 },
        make("score_5000", "Reliktj\u{00E4}ger", "Erreiche 3.000 Punkte in einem Run.", 2) { save, _ in save.bestScore >= 3000 },
        make("score_15000", "Punktemeister", "Erreiche 6.000 Punkte in einem Run.", 3) { save, _ in save.bestScore >= 6000 },
        make("score_30000", "Lichtrekord", "Erreiche 10.000 Punkte in einem Run.", 4) { save, _ in save.bestScore >= 10000 },
        make("score_60000", "Unfassbarer Lauf", "Erreiche 16.000 Punkte in einem Run.", 5) { save, _ in save.bestScore >= 16000 },
        make("score_100000", "Sechsstellig", "Erreiche 24.000 Punkte in einem Run.", 6) { save, _ in save.bestScore >= 24000 },
        make("score_150000", "Lichtblitz", "Erreiche 35.000 Punkte in einem Run.", 7) { save, _ in save.bestScore >= 35000 },
        make("level_5", "Aufstieg", "Erreiche Charakterlevel 5.", 1) { save, _ in save.level >= 5 },
        make("level_10", "Veteran", "Erreiche Charakterlevel 10.", 2) { save, _ in save.level >= 10 },
        make("level_20", "Weltenkenner", "Erreiche Charakterlevel 20.", 3) { save, _ in save.level >= 20 },
        make("level_35", "Sternenprofi", "Erreiche Charakterlevel 35.", 4) { save, _ in save.level >= 35 },
        make("level_50", "Galaxienh\u{00FC}ter", "Erreiche Charakterlevel 50.", 5) { save, _ in save.level >= 50 },
        make("level_75", "Lichtelite", "Erreiche Charakterlevel 75.", 6) { save, _ in save.level >= 75 },
        make("level_100", "Horizontmeister", "Erreiche das maximale Level 100.", 7) { save, _ in save.level >= 100 },
        make("collector_500", "Sammler", "Sammle insgesamt 500 Relikte.", 1) { save, _ in totalRelics(save) >= 500 },
        make("collector_2000", "Gro\u{00DF}er Sammler", "Sammle insgesamt 2.000 Relikte.", 2) { save, _ in totalRelics(save) >= 2000 },
        make("collector_5000", "Reliktarchiv", "Sammle insgesamt 5.000 Relikte.", 3) { save, _ in totalRelics(save) >= 5000 },
        make("collector_10000", "H\u{00FC}ter aller Relikte", "Sammle insgesamt 10.000 Relikte.", 4) { save, _ in totalRelics(save) >= 10000 },
        make("collector_25000", "Sternenarchiv", "Sammle insgesamt 25.000 Relikte.", 5) { save, _ in totalRelics(save) >= 25000 },
        make("collector_50000", "Archiv des Lichts", "Sammle insgesamt 50.000 Relikte.", 6) { save, _ in totalRelics(save) >= 50000 },
        make("clean_run_50", "Aufger\u{00E4}umt", "Sammle 50 Relikte in einem Run.", 1) { _, run in run.totalCollected >= 50 },
        make("clean_run_75", "Perfekter Fang", "Sammle 75 Relikte in einem Run.", 2) { _, run in run.totalCollected >= 75 },
        make("clean_run_100", "Makellose Jagd", "Sammle 100 Relikte in einem Run.", 3) { _, run in run.totalCollected >= 100 },
        make("clean_run_125", "Sternenregen", "Sammle 125 Relikte in einem Run.", 4) { _, run in run.totalCollected >= 125 },
        make("clean_run_150", "Himmelssturz", "Sammle 150 Relikte in einem Run.", 5) { _, run in run.totalCollected >= 150 },
        make("runs_10", "Stammj\u{00E4}ger", "Beende 10 Runs.", 1) { save, _ in save.totalRuns >= 10 },
        make("runs_50", "Ausdauernd", "Beende 50 Runs.", 2) { save, _ in save.totalRuns >= 50 },
        make("runs_150", "Routiniert", "Beende 150 Runs.", 3) { save, _ in save.totalRuns >= 150 },
        make("runs_500", "Unerm\u{00FC}dlich", "Beende 500 Runs.", 4) { save, _ in save.totalRuns >= 500 },
        make("playtime_hour", "Eine Stunde Licht", "Spiele insgesamt eine Stunde.", 1) { save, _ in save.totalPlayTimeMs >= msPerHour },
        make("playtime_five_hours", "Langstreckenflug", "Spiele insgesamt f\u{00FC}nf Stunden.", 2) { save, _ in save.totalPlayTimeMs >= 5 * msPerHour },
        make("playtime_ten_hours", "Nachtwache", "Spiele insgesamt zehn Stunden.", 3) { save, _ in save.totalPlayTimeMs >= 10 * msPerHour },
        make("talents_5", "Erste Spezialisierung", "Kaufe insgesamt 5 Talentr\u{00E4}nge.", 1) { save, _ in totalTalentRanks(save) >= 5 },
        make("talents_15", "Lichtformung", "Kaufe insgesamt 15 Talentr\u{00E4}nge.", 2) { save, _ in totalTalentRanks(save) >= 15 },
        make("talents_30", "Voll entfaltet", "Kaufe insgesamt 30 Talentr\u{00E4}nge.", 3) { save, _ in totalTalentRanks(save) >= 30 },
        make("world_traveller", "Weltenwanderer", "Schalte Stufe 3 frei.", 1) { save, _ in save.level >= 6 },
        make("world_traveller_5", "Sternenreisender", "Schalte Stufe 5 frei.", 2) { save, _ in save.level >= 15 },
        make("world_traveller_8", "Raumbezwinger", "Schalte Stufe 8 frei.", 3) { save, _ in save.level >= 40 },
        make("world_traveller_10", "Jenseits des Horizonts", "Schalte Stufe 10 frei.", 4) { save, _ in save.level >= 75 },
    ] + WorldStars.all.flatMap { worldStarAchievements($0) }

    public static let byId: [String: AchievementDef] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.id, $0) }
    )
}
