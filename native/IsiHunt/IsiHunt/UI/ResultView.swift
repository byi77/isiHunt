import IsiHuntCore
import SwiftUI

/// Schlichtes Rundenergebnis (ResultScene.ts, Kernzahlen). Die volle
/// Ergebnisseite mit Zielen und Animationen kommt mit den Menues (Phase 3).
struct ResultView: View {
    let summary: RunSummary
    @EnvironmentObject private var model: AppModel

    private var stats: RunStats { summary.stats }
    private var progression: ProgressionResult { summary.progression }

    var body: some View {
        VStack(spacing: 16) {
            Text("RUN BEENDET")
                .font(.title2.weight(.heavy))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .padding(.top, 32)
            Text(summary.worldName)
                .font(.subheadline)
                .foregroundStyle(Color(hex: PaletteHex.inkDim))
            Text(GermanNumber.int(stats.score))
                .font(.system(size: 56, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.gold))
            Text(progression.isNewBestScore ? "NEUER BESTWERT" : "Bestwert \(GermanNumber.int(summary.bestScore))")
                .font(.headline)
                .foregroundStyle(Color(hex: progression.isNewBestScore ? PaletteHex.success : PaletteHex.inkDim))

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    row("Relikte", "\(stats.totalCollected) \u{00B7} verpasst \(stats.missed)")
                    row("Beste Serie", "\(stats.bestCombo) \u{00B7} \u{00D7}\(GermanNumber.upToTwo(stats.bestMultiplier))")
                    row("XP", "+\(GermanNumber.int(stats.xpGained))")
                    row("Coins", "+\(GermanNumber.int(progression.coinsGained))")
                    levelRow
                    if let bonus = stats.bonus, !bonus.entries.isEmpty {
                        sectionTitle("ABSCHLUSSPR\u{00C4}MIEN")
                        ForEach(bonus.entries, id: \.id) { entry in
                            row("\(entry.label) (\(entry.detail))", "+\(GermanNumber.int(entry.score)) \u{00B7} +\(GermanNumber.int(entry.xp)) XP")
                        }
                        if bonus.capped {
                            Text("Gedeckelt auf +\(GermanNumber.int(bonus.score)) Punkte \u{00B7} +\(GermanNumber.int(bonus.xp)) XP")
                                .font(.caption)
                                .foregroundStyle(Color(hex: PaletteHex.inkDim))
                        }
                    }
                    if !progression.unlockedAchievementIds.isEmpty {
                        sectionTitle("ERFOLGE")
                        ForEach(progression.unlockedAchievementIds, id: \.self) { id in
                            row(Achievements.byId[id]?.name ?? id, "")
                        }
                    }
                    if !progression.unlockedWorldIds.isEmpty {
                        sectionTitle("NEUE WELT")
                        ForEach(progression.unlockedWorldIds, id: \.self) { id in
                            row(Worlds.get(id).name, "")
                        }
                    }
                    if !summary.saved {
                        Text("Spielstand konnte nicht gespeichert werden.")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color(hex: PaletteHex.danger))
                    }
                    Text(summary.frameStats)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(0.7))
                        .padding(.top, 8)
                }
                .padding(.horizontal, 28)
            }

            HStack(spacing: 12) {
                Button {
                    model.backToLauncher()
                } label: {
                    Text("Zur\u{00FC}ck").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.bordered)
                .tint(Color(hex: PaletteHex.ink))
                Button {
                    model.startRun(worldId: stats.worldId)
                } label: {
                    Text("Nochmal").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: PaletteHex.gold))
                .foregroundStyle(Color.black)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private var levelRow: some View {
        let progress = summary.levelProgress
        let label = progression.levelsGained > 0
            ? "Level \(progression.newLevel) \u{2014} AUFSTIEG +\(progression.levelsGained)"
            : "Level \(progress.level)"
        return VStack(alignment: .leading, spacing: 4) {
            row(label, progress.xpNeeded > 0 ? "\(GermanNumber.int(progress.xpInLevel)) / \(GermanNumber.int(progress.xpNeeded)) XP" : "MAX")
            ProgressView(value: progress.ratio)
                .tint(Color(hex: PaletteHex.gold))
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(Color(hex: PaletteHex.gold))
            .padding(.top, 8)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.subheadline)
        .foregroundStyle(Color(hex: PaletteHex.ink))
    }
}
