import IsiHuntCore
import SpriteKit
import SwiftUI

/// Rundenergebnis Solo und Endlos im Stil D (ResultScene.ts, Kernzahlen):
/// Tiefsee-Kulisse mit dem Planeten der gespielten Welt, die Punkte als
/// Hero-Zahl, darunter Glaskarten mit Ertrag, Abschlusspraemien und
/// Freischaltungen.
struct ResultView: View {
    let summary: RunSummary
    @EnvironmentObject private var model: AppModel

    private var stats: RunStats { summary.stats }
    private var progression: ProgressionResult { summary.progression }
    /// ResultScene.ts: Endlos zeigt die Summen der Sitzung statt der letzten Runde.
    private var endless: EndlessState? { summary.endless }
    private var style: WorldStyle { WorldStyle.of(stats.worldId) }
    private var accent: Color { Color(hex: style.deep.auroraA) }
    private var tint: UInt32 { style.deep.bottom }

    var body: some View {
        ResultLayout(worldId: stats.worldId) { compact in
            ResultHeader(eyebrow: endless.map { "ENDLOS \u{00B7} RUNDE \($0.round)" }
                             ?? (summary.boost != nil ? BoostedRunText.eyebrow : "RUN BEENDET"),
                         worldName: summary.worldName, accent: accent)
        } hero: { compact in
            VStack(spacing: ResultStyle.headerSpacing) {
                HeroScore(value: endless?.totalScore ?? stats.score, caption: endless == nil ? "PUNKTE" : "PUNKTE GESAMT",
                          compact: compact)
                if let endless {
                    ResultPill(text: "Letzte Runde: \(GermanNumber.int(stats.score))", color: Color(hex: PaletteHex.inkDim))
                        .accessibilityLabel("Gesamt \(GermanNumber.int(endless.totalScore)) Punkte, letzte Runde \(GermanNumber.int(stats.score))")
                } else if progression.isNewBestScore {
                    ResultPill(text: "NEUER BESTWERT", icon: "crown.fill", color: Color(hex: PaletteHex.success), glowing: true)
                } else {
                    ResultPill(text: "Bestwert \(GermanNumber.int(summary.bestScore))", color: Color(hex: PaletteHex.inkDim))
                }
                if let boost = summary.boost {
                    ResultPill(text: BoostedRunText.bonusLine(factor: boost.factor, bonusXp: boost.bonusXp),
                               icon: "bolt.fill", color: Color(hex: PaletteHex.gold), glowing: true)
                        .accessibilityLabel("\(BoostedRunText.settledPill): \(BoostedRunText.bonusLine(factor: boost.factor, bonusXp: boost.bonusXp))")
                }
            }
        } cards: {
            rewardsCard
            runCard
            if let bonus = stats.bonus, !bonus.entries.isEmpty {
                bonusCard(bonus)
            }
            DailyMissionsDoneCard(ids: progression.unlockedAchievementIds, worldId: stats.worldId,
                                  unlocked: model.save.unlockedAchievements, tint: tint)
            UnlocksCard(achievementIds: progression.unlockedAchievementIds.filter { !DailyMissionSystem.isMissionId($0) },
                        worldIds: progression.unlockedWorldIds, accent: accent, tint: tint)
            if !summary.saved { UnsavedNote() }
            Text(summary.frameStats)
                .font(.system(size: ResultStyle.frameStatsSize, design: .monospaced))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(ResultStyle.frameStatsAlpha))
                .frame(maxWidth: .infinity)
        } actions: {
            AccentButton(title: "Zur\u{00FC}ck", icon: "chevron.left", accent: accent,
                         tint: tint, wide: true) { model.backToMenu() }
            GoldButton(title: "NOCHMAL", icon: "arrow.clockwise") {
                if endless != nil { model.startEndless() } else { model.startRun(worldId: stats.worldId) }
            }
        }
    }

    // MARK: Karten

    private var rewardsCard: some View {
        VStack(alignment: .leading, spacing: ResultStyle.sectionSpacing) {
            EyebrowText(endless == nil ? "BELOHNUNG" : "BELOHNUNG DER SERIE", color: accent)
            HStack(spacing: ResultStyle.tileSpacing) {
                RewardTile(icon: "sparkles", label: endless == nil ? "XP" : "XP (SERIE)",
                           value: "+\(GermanNumber.int(endless?.totalXp ?? stats.xpGained))", color: accent)
                RewardTile(icon: "circle.hexagongrid.fill", label: endless == nil ? "COINS" : "COINS (SERIE)",
                           value: "+\(GermanNumber.int(endless?.totalCoins ?? progression.coinsGained))",
                           color: Color(hex: MenuPalette.coin))
            }
            LevelProgressRow(progress: summary.levelProgress, progression: progression, accent: accent)
        }
        .glassCard(tint: tint)
    }

    private var runCard: some View {
        VStack(alignment: .leading, spacing: ResultStyle.sectionSpacing) {
            EyebrowText("DEINE RUNDE", color: accent)
            HStack(spacing: ResultStyle.tileSpacing) {
                RewardTile(icon: "circle.grid.cross.fill", label: "RELIKTE", value: "\(stats.totalCollected)",
                           detail: "verpasst \(stats.missed)", color: Color(hex: PaletteHex.ink))
                RewardTile(icon: "flame.fill", label: "BESTE SERIE", value: "\(stats.bestCombo)",
                           detail: "\u{00D7}\(GermanNumber.upToTwo(stats.bestMultiplier))", color: Color(hex: PaletteHex.gold))
            }
        }
        .glassCard(tint: tint)
    }

    private func bonusCard(_ bonus: RunBonusSummary) -> some View {
        VStack(alignment: .leading, spacing: ResultStyle.sectionSpacing) {
            EyebrowText("ABSCHLUSSPR\u{00C4}MIEN", color: Color(hex: PaletteHex.gold))
            ForEach(bonus.entries, id: \.id) { entry in
                HStack(alignment: .center, spacing: MenuStyle.innerSpacing) {
                    VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                        Text(entry.label)
                            .font(.system(size: ResultStyle.rowLabelSize, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(hex: PaletteHex.ink))
                        Text(entry.detail)
                            .font(.system(size: ResultStyle.rowDetailSize, design: .rounded))
                            .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    }
                    Spacer(minLength: MenuStyle.innerSpacing)
                    VStack(alignment: .trailing, spacing: MenuStyle.tightSpacing) {
                        Text("+\(GermanNumber.int(entry.score))")
                            .font(.system(size: ResultStyle.rowValueSize, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color(hex: PaletteHex.gold))
                        Text("+\(GermanNumber.int(entry.xp)) XP")
                            .font(.system(size: ResultStyle.rowDetailSize, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(accent)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if bonus.capped {
                Text("Gedeckelt auf +\(GermanNumber.int(bonus.score)) Punkte \u{00B7} +\(GermanNumber.int(bonus.xp)) XP")
                    .font(.system(size: ResultStyle.rowDetailSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
            }
        }
        .glassCard(tint: tint)
    }
}

// MARK: Gemeinsame Bausteine der Ergebnisseiten

/// Rahmen jeder Ergebnisseite: Kulisse, Kopf, Planet, Hero, Karten, Knoepfe.
/// Solo, Endlos, Tageslauf und Duell teilen ihn, damit sie wie aus einem Guss
/// wirken.
struct ResultLayout<Header: View, Hero: View, Cards: View, Actions: View>: View {
    let worldId: String
    @ViewBuilder let header: (Bool) -> Header
    @ViewBuilder let hero: (Bool) -> Hero
    @ViewBuilder let cards: () -> Cards
    @ViewBuilder let actions: () -> Actions

    @EnvironmentObject private var model: AppModel
    @StateObject private var stage = MenuStage()

    private var style: WorldStyle { WorldStyle.of(worldId) }

    var body: some View {
        ZStack {
            stageLayer
            GeometryReader { geo in
                let compact = Double(geo.size.height) < MenuStyle.compactHeight
                VStack(spacing: ResultStyle.sectionSpacing) {
                    // Die ganze Seite scrollt, nur die Knoepfe stehen fest: Nach
                    // einem Run mit vielen Erfolgen bliebe der Liste sonst
                    // nur ein schmaler Streifen unter Planet und Punktzahl.
                    ScrollView {
                        VStack(spacing: ResultStyle.sectionSpacing) {
                            header(compact)
                            // Freier Platz fuer Planet und Schiff - gezeichnet in der Szene.
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(height: compact ? ResultStyle.compactHeroHeight : ResultStyle.heroHeight)
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                                    stage.layoutHero($0, animated: false)
                                }
                            hero(compact)
                            VStack(spacing: PageStyle.listSpacing) {
                                cards()
                            }
                            .padding(.top, MenuStyle.lineSpacing)
                        }
                        .padding(.bottom, PageStyle.listBottomInset)
                    }
                    .scrollIndicators(.hidden)
                    .mask {
                        VStack(spacing: 0) {
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: ResultStyle.scrollFadeHeight)
                        }
                    }
                    HStack(spacing: ResultStyle.buttonSpacing) {
                        actions()
                    }
                }
                .padding(.horizontal, MenuStyle.horizontalPadding)
                .padding(.top, MenuStyle.topPadding)
                .padding(.bottom, MenuStyle.bottomPadding)
            }
        }
    }

    private var stageLayer: some View {
        ZStack {
            MenuStageLayer(stage: stage, worldId: worldId, look: ShipLook.of(save: model.save, worldStyle: style))
            LinearGradient(colors: [Color(hex: MenuPalette.shadow).opacity(ResultStyle.stageDimTopAlpha),
                                    Color(hex: MenuPalette.shadow).opacity(ResultStyle.stageDimBottomAlpha)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// "RUN BEENDET" klein in der Weltfarbe, darunter die Stufe mit Schein -
/// wie die Stufe im Hauptmenue.
struct ResultHeader: View {
    let eyebrow: String
    let worldName: String
    let accent: Color

    var body: some View {
        VStack(spacing: ResultStyle.headerSpacing) {
            EyebrowText(eyebrow, color: accent)
            Text(worldName)
                .font(.system(size: ResultStyle.worldNameSize, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .shadow(color: accent.opacity(MenuStyle.worldNameGlowAlpha), radius: MenuStyle.worldNameGlowRadius)
                .lineLimit(1)
                .minimumScaleFactor(MenuStyle.minTextScale)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Die Punktzahl als Hero: golden wie der Jagd-Knopf, mit Schein.
struct HeroScore: View {
    let value: Int
    let caption: String
    let compact: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(GermanNumber.int(value))
                .font(.system(size: compact ? ResultStyle.compactScoreSize : ResultStyle.scoreSize,
                              weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(LinearGradient(colors: [Color(hex: MenuPalette.huntTop), Color(hex: MenuPalette.huntMid)],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(hex: MenuPalette.shadow).opacity(ResultStyle.scoreShadowAlpha),
                        radius: ResultStyle.scoreShadowRadius)
                .shadow(color: Color(hex: MenuPalette.huntGlow).opacity(ResultStyle.scoreGlowAlpha),
                        radius: ResultStyle.scoreGlowRadius)
                .lineLimit(1)
                .minimumScaleFactor(MenuStyle.minTextScale)
            Text(caption)
                .font(.system(size: ResultStyle.scoreCaptionSize, weight: .bold, design: .rounded))
                .kerning(MenuStyle.taglineKern)
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.taglineAlpha))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Kurze Glaspille unter der Hero-Zahl ("NEUER BESTWERT", "GESCHAFFT").
struct ResultPill: View {
    let text: String
    var icon: String?
    let color: Color
    var glowing = false

    var body: some View {
        HStack(spacing: MenuStyle.chipStackSpacing) {
            if let icon {
                Image(systemName: icon).font(.system(size: ResultStyle.tileIconSize, weight: .bold))
            }
            Text(text)
                .font(.system(size: ResultStyle.pillTextSize, weight: .bold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(MenuStyle.minTextScale)
        }
        .foregroundStyle(color)
        .padding(.horizontal, ResultStyle.pillPadding)
        .frame(minHeight: ResultStyle.pillHeight)
        .background(Capsule().fill(color.opacity(glowing ? ResultStyle.pillFillAlpha : 0)))
        .glassPanel(tint: MenuPalette.shadow, cornerRadius: ResultStyle.pillHeight / 2)
        .overlay {
            if glowing {
                Capsule().strokeBorder(color.opacity(PageStyle.actionStrokeAlpha), lineWidth: MenuStyle.edgeWidth)
            }
        }
        .shadow(color: color.opacity(glowing ? MenuStyle.accentGlowAlpha : 0), radius: ResultStyle.winnerGlowRadius)
    }
}

/// Eine Zahl mit Symbol und Beschriftung in einer Karte (XP, Coins, Relikte).
struct RewardTile: View {
    let icon: String
    let label: String
    let value: String
    var detail: String?
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
            HStack(spacing: MenuStyle.chipStackSpacing) {
                Image(systemName: icon)
                    .font(.system(size: ResultStyle.tileIconSize, weight: .bold))
                    .foregroundStyle(color)
                    .shadow(color: color.opacity(MenuStyle.accentGlowAlpha), radius: MenuStyle.smallGlowRadius)
                Text(label)
                    .font(.system(size: ResultStyle.tileLabelSize, weight: .bold, design: .rounded))
                    .kerning(MenuStyle.eyebrowKern)
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            HStack(alignment: .firstTextBaseline, spacing: MenuStyle.chipStackSpacing) {
                Text(value)
                    .font(.system(size: ResultStyle.tileValueSize, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
                if let detail {
                    Text(detail)
                        .font(.system(size: ResultStyle.rowDetailSize, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        .lineLimit(1)
                }
            }
        }
        .padding(ResultStyle.tilePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: ResultStyle.tileCornerRadius, style: .continuous)
            .fill(.white.opacity(ResultStyle.tileFillAlpha)))
        .accessibilityElement(children: .combine)
    }
}

/// Level mit leuchtendem Balken; ein Aufstieg bekommt eine goldene Marke.
struct LevelProgressRow: View {
    let progress: LevelProgress
    let progression: ProgressionResult
    let accent: Color

    var body: some View {
        HStack(spacing: MenuStyle.innerSpacing) {
            Text("\(progress.level)")
                .font(.system(size: MenuStyle.profileNameSize, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .minimumScaleFactor(MenuStyle.ringTextMinScale)
                .frame(width: ResultStyle.levelBadgeSize, height: ResultStyle.levelBadgeSize)
                .background(Circle().fill(accent.opacity(MenuStyle.accentFillAlpha)))
                .overlay(Circle().stroke(accent.opacity(MenuStyle.accentStrokeAlpha), lineWidth: MenuStyle.edgeWidth))
            VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
                HStack {
                    Text("Level \(progression.levelsGained > 0 ? progression.newLevel : progress.level)")
                        .font(.system(size: ResultStyle.rowLabelSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                    if progression.levelsGained > 0 {
                        Text("AUFSTIEG +\(progression.levelsGained)")
                            .font(.system(size: ResultStyle.tileLabelSize, weight: .heavy, design: .rounded))
                            .kerning(MenuStyle.eyebrowKern)
                            .foregroundStyle(Color(hex: MenuPalette.huntInk))
                            .padding(.horizontal, MenuStyle.chipStackSpacing)
                            .padding(.vertical, MenuStyle.tightSpacing)
                            .background(Capsule().fill(Color(hex: MenuPalette.huntMid)))
                            .shadow(color: Color(hex: MenuPalette.huntGlow).opacity(MenuStyle.accentGlowAlpha),
                                    radius: MenuStyle.smallGlowRadius)
                    }
                    Spacer(minLength: 0)
                    Text(progress.xpNeeded > 0
                        ? "\(GermanNumber.int(progress.xpInLevel)) / \(GermanNumber.int(progress.xpNeeded)) XP"
                        : "MAX")
                        .font(.system(size: ResultStyle.rowDetailSize, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                }
                GlowBar(ratio: progress.ratio, accent: accent, height: ResultStyle.levelBarHeight)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Neue Erfolge und Welten - mit Symbol und Beschreibung statt einer
/// nackten Namensliste.
struct UnlocksCard: View {
    let achievementIds: [String]
    let worldIds: [String]
    let accent: Color
    let tint: UInt32

    var body: some View {
        if !achievementIds.isEmpty || !worldIds.isEmpty {
            VStack(alignment: .leading, spacing: ResultStyle.sectionSpacing) {
                if !achievementIds.isEmpty {
                    EyebrowText("ERFOLGE", color: Color(hex: MenuPalette.star))
                    ForEach(achievementIds, id: \.self) { id in
                        let def = Achievements.byId[id]
                        row(icon: "trophy.fill", color: Color(hex: MenuPalette.star),
                            title: def?.name ?? id, detail: def?.description)
                    }
                }
                if !worldIds.isEmpty {
                    EyebrowText("NEUE STUFE", color: accent)
                    ForEach(worldIds, id: \.self) { id in
                        // Hindernis statt Eigenheit: Die Eigenheit ist seit
                        // Schritt 2 die Tagesregel, nicht Teil der Stufe.
                        let world = Worlds.get(id)
                        row(icon: "lock.open.fill", color: Color(hex: WorldStyle.of(id).deep.auroraA),
                            title: ArenaStage.name(worldId: id), detail: WorldText.obstacle(world.obstacleMode))
                    }
                }
            }
            .glassCard(tint: tint)
        }
    }

    private func row(icon: String, color: Color, title: String, detail: String?) -> some View {
        HStack(spacing: MenuStyle.innerSpacing) {
            Image(systemName: icon)
                .font(.system(size: ResultStyle.iconBadgeSymbolSize, weight: .bold))
                .foregroundStyle(color)
                .frame(width: ResultStyle.iconBadgeSize, height: ResultStyle.iconBadgeSize)
                .background(Circle().fill(color.opacity(MenuStyle.accentFillAlpha)))
                .shadow(color: color.opacity(MenuStyle.accentStrokeAlpha), radius: MenuStyle.smallGlowRadius)
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                Text(title)
                    .font(.system(size: ResultStyle.rowLabelSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                if let detail {
                    Text(detail)
                        .font(.system(size: ResultStyle.rowDetailSize, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Neu erledigte Tagesauftraege mit ihren Coins. Eigene Karte, weil sie
/// als Erfolge reisen, aber nach eigener Rechnung zahlen - und weil sie das
/// Tagesziel sind, nicht ein Eintrag unter vielen.
struct DailyMissionsDoneCard: View {
    let ids: [String]
    /// Stufe der Runde - bestimmt das angezeigte Punkteziel.
    let worldId: String
    /// Stand nach dem Run; die Serie haengt nur an Vortagen.
    let unlocked: [String]
    let tint: UInt32

    private var missionIds: [String] { ids.filter { DailyMissionSystem.isMissionId($0) } }

    var body: some View {
        if !missionIds.isEmpty {
            VStack(alignment: .leading, spacing: ResultStyle.sectionSpacing) {
                EyebrowText(DailyMissionText.heading, color: Color(hex: MenuPalette.coin))
                ForEach(missionIds, id: \.self) { id in
                    HStack(spacing: MenuStyle.innerSpacing) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: ResultStyle.iconBadgeSymbolSize, weight: .bold))
                            .foregroundStyle(Color(hex: PaletteHex.success))
                            .frame(width: ResultStyle.iconBadgeSize, height: ResultStyle.iconBadgeSize)
                        Text(DailyMissionSystem.title(for: id, worldId: worldId) ?? id)
                            .font(.system(size: ResultStyle.rowLabelSize, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: PaletteHex.ink))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: MenuStyle.innerSpacing)
                        Text("+\(GermanNumber.int(DailyMissionSystem.coins(for: id, unlocked: unlocked)))")
                            .font(.system(size: ResultStyle.rowValueSize, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color(hex: MenuPalette.coin))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("missionDone")
                }
            }
            .glassCard(tint: tint)
        }
    }
}

/// Warnung, wenn der Spielstand nicht in den Speicher kam.
struct UnsavedNote: View {
    var body: some View {
        Label("Spielstand konnte nicht gespeichert werden.", systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: ResultStyle.rowLabelSize, weight: .bold, design: .rounded))
            .foregroundStyle(Color(hex: PaletteHex.danger))
            .frame(maxWidth: .infinity)
    }
}
