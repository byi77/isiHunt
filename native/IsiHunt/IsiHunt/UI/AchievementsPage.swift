import IsiHuntCore
import SwiftUI

/// Erfolge nach dem Vorbild `AchievementsScene.ts`: Zaehler, Filter (Alle,
/// Bald, Offen, Erreicht), je Erfolg Rang, Belohnung, Beschreibung, Stand
/// und Fortschritt. Alles aus dem lokalen Spielstand ueber
/// `AchievementProgressSystem` - nichts davon fragt einen Server.
///
/// Abweichung vom Web: eine durchgehende Liste statt Seiten zu je acht.
/// Die Seiten waren eine Grenze des Canvas-Scrollens, kein Inhalt.
struct AchievementsPage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var model: AppModel
    @State private var choice = FilterChoice.all

    /// Die vier Reiter des Webs. Eigener Typ, weil `AchievementFilter` auch
    /// Kategorien kennt, die hier nicht als Reiter erscheinen.
    private enum FilterChoice: String, Hashable {
        case all, near, open, unlocked

        var filter: AchievementFilter {
            switch self {
            case .all: .all
            case .near: .near
            case .open: .open
            case .unlocked: .unlocked
            }
        }
    }

    private var save: SaveData { model.save }

    var body: some View {
        let entries = AchievementProgressSystem.filterAchievements(Achievements.all, save, choice.filter)
        let next = AchievementProgressSystem.getNextAchievement(Achievements.all, save)
        let unlocked = save.unlockedAchievements.filter { Achievements.byId[$0] != nil }.count
        return PageScaffold(title: "ERFOLGE", tint: tint, accent: accent, onBack: onBack) {
            EmptyView()
        } content: {
            VStack(spacing: PageStyle.listSpacing) {
                VStack(spacing: MenuStyle.chipStackSpacing) {
                    Text("\(unlocked) von \(Achievements.all.count) freigeschaltet")
                        .font(.system(size: MenuStyle.goalTitleSize, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                    GlowBar(ratio: Double(unlocked) / Double(max(1, Achievements.all.count)), accent: accent,
                            height: PageStyle.progressHeight)
                }
                .glassCard(tint: tint)
                .accessibilityElement(children: .combine)
                GlassSegments(options: [(FilterChoice.all, "Alle"), (.near, "Bald"), (.open, "Offen"), (.unlocked, "Erreicht")],
                              selection: $choice, accent: accent, tint: tint)
                ScrollView {
                    LazyVStack(spacing: PageStyle.listSpacing) {
                        if entries.isEmpty {
                            Text(choice == .near
                                ? "Noch kein Erfolg kurz vor dem Ziel. Spiele weiter und schau sp\u{00E4}ter wieder vorbei."
                                : "Hier gibt es derzeit keine Erfolge.")
                                .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                                .foregroundStyle(Color(hex: PaletteHex.inkDim))
                                .glassCard(tint: tint)
                        }
                        ForEach(entries, id: \.id) { achievement in
                            AchievementCard(achievement: achievement, save: save,
                                            isNext: achievement.id == next?.id, accent: accent, tint: tint)
                        }
                    }
                    .padding(.bottom, PageStyle.listBottomInset)
                }
                .scrollIndicators(.hidden)
                // Ein Filterwechsel beginnt die Liste oben - wie das Web mit `page: 0`.
                .id(choice)
            }
        }
    }
}

private struct AchievementCard: View {
    let achievement: AchievementDef
    let save: SaveData
    let isNext: Bool
    let accent: Color
    let tint: UInt32

    var body: some View {
        let done = save.unlockedAchievements.contains(achievement.id)
        let progress = AchievementProgressSystem.getAchievementProgress(achievement, save)
        let state = isNext ? "N\u{00C4}CHSTES ZIEL" : done ? "ERREICHT"
            : AchievementProgressSystem.achievementCategoryLabel(progress.category)
        let stateColor = done ? Color(hex: PaletteHex.success) : isNext ? accent : Color(hex: PaletteHex.inkDim)
        return VStack(alignment: .leading, spacing: MenuStyle.innerSpacing) {
            HStack(alignment: .top, spacing: MenuStyle.goalSpacing) {
                AchievementBadge(category: progress.category, rank: achievement.rank, done: done, accent: accent)
                VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
                    Text("RANG \(achievement.rank) \u{00B7} +\(GermanNumber.int(achievement.coinReward)) Coins")
                        .font(.system(size: PageStyle.cardMetaSize, weight: .bold, design: .rounded).monospacedDigit())
                        .kerning(PageStyle.cardMetaKern)
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    Text(achievement.name)
                        .font(.system(size: PageStyle.cardTitleSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                    Text(achievement.description)
                        .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: MenuStyle.chipStackSpacing) {
                Text(state)
                    .font(.system(size: PageStyle.cardMetaSize, weight: .heavy, design: .rounded))
                    .kerning(PageStyle.cardMetaKern)
                    .foregroundStyle(stateColor)
                Text(progress.trackable ? "FORTSCHRITT \(progress.label)" : progress.label)
                    .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .fixedSize(horizontal: false, vertical: true)
                // Nur, wo ein Stand messbar ist: Run-Erfolge ("in einem Run")
                // haben ausserhalb des Runs keinen ehrlichen Zwischenwert.
                if progress.trackable && !done {
                    GlowBar(ratio: Double(progress.current) / Double(max(1, progress.target)), accent: accent,
                            height: PageStyle.progressHeight)
                }
            }
        }
        .glassCard(tint: tint)
        .overlay {
            if done || isNext {
                RoundedRectangle(cornerRadius: PageStyle.cardCornerRadius, style: .continuous)
                    .strokeBorder((done ? Color(hex: MenuPalette.star) : accent).opacity(MenuStyle.accentStrokeAlpha),
                                  lineWidth: MenuStyle.edgeWidth)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Rundes Abzeichen mit Kategoriesymbol und Rang - golden, wenn erreicht.
private struct AchievementBadge: View {
    let category: AchievementCategory
    let rank: Int
    let done: Bool
    let accent: Color

    private var color: Color { done ? Color(hex: MenuPalette.star) : Color(hex: MenuPalette.starEmpty) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Image(systemName: Self.symbol(category))
                .font(.system(size: PageStyle.badgeGlyphSize, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: PageStyle.badgeSize, height: PageStyle.badgeSize)
                .background(Circle().fill(color.opacity(MenuStyle.accentFillAlpha)))
                .overlay(Circle().strokeBorder(color.opacity(done ? MenuStyle.accentGlowAlpha : MenuStyle.accentStrokeAlpha),
                                               lineWidth: MenuStyle.edgeWidth))
                .shadow(color: done ? color.opacity(MenuStyle.accentGlowAlpha) : .clear, radius: MenuStyle.smallGlowRadius)
            Text("\(rank)")
                .font(.system(size: PageStyle.badgeRankSize, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: MenuPalette.huntInk))
                .padding(.horizontal, MenuStyle.lineSpacing)
                .background(Capsule().fill(color))
                .offset(y: PageStyle.badgeRankSize / 2)
        }
        .opacity(done ? 1 : PageStyle.disabledActionAlpha)
        .accessibilityHidden(true)
    }

    /// SF Symbols statt der Unicode-Zeichen aus `achievementCategoryIcon`:
    /// gleiche Bedeutung, aber in derselben Strichstaerke wie der Rest des
    /// Menues.
    static func symbol(_ category: AchievementCategory) -> String {
        switch category {
        case .combo: "flame.fill"
        case .collection: "diamond.fill"
        case .score: "star.fill"
        case .worlds: "globe.europe.africa.fill"
        case .playtime: "clock.fill"
        case .talents: "hexagon.fill"
        case .daily: "sun.max.fill"
        case .special: "sparkle"
        }
    }
}
