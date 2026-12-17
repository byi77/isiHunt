import IsiHuntCore
import SwiftUI

/// Einfuehrung des Tageslaufs - ChallengeScene.ts `buildIntro`, Zweig
/// `daily`, samt "TAGESLAUF ERLEDIGT". Im Web fuehrt der Weg ueber die
/// Weltinfo (WorldInfoScene.ts); hier steht die Stufe direkt auf der Seite.
struct DailyPage: View {
    let world: WorldDef
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var model: AppModel

    private var completedToday: Bool {
        model.save.lastDailyKey == model.challenge.dailyKeyForToday()
    }

    var body: some View {
        PageScaffold(title: "TAGESLAUF", tint: tint, accent: accent, onBack: onBack) {
            EmptyView()
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: PageStyle.listSpacing) {
                    if completedToday {
                        headline("TAGESLAUF ERLEDIGT", "Morgen wartet eine neue Herausforderung auf dich.",
                                 icon: "checkmark.seal.fill")
                        RuleList(rules: [
                            "Diesen Tageslauf hast du heute bereits gespielt.",
                            "Ein neuer Lauf und ein neuer Bonus werden morgen freigeschaltet.",
                        ], accent: accent, tint: tint)
                    } else {
                        headline("TAGES-HERAUSFORDERUNG", "Jeden Tag ein fester Lauf f\u{00FC}r alle.",
                                 icon: "calendar")
                        RuleList(rules: rules, accent: accent, tint: tint)
                        Text(ArenaStage.name(worldId: world.id))
                            .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded))
                            .foregroundStyle(accent)
                            .frame(maxWidth: .infinity)
                        ruleLine
                    }
                }
                .padding(.bottom, PageStyle.listBottomInset)
            }
            .scrollIndicators(.hidden)
            if !completedToday {
                AccentButton(title: "Tageslauf starten", icon: "calendar", accent: accent, tint: tint, wide: true) {
                    model.startDaily(worldId: world.id)
                }
                .padding(.bottom, MenuStyle.bottomPadding)
            }
        }
    }

    /// Regel des Tageslaufs aus demselben Tagesschluessel, mit dem
    /// `ChallengeSystem.startDaily` den Lauf anlegt - sonst koennte die Seite
    /// eine andere Regel zeigen, als die Runde spielt (`RunSetup.daily`).
    private var rule: WorldModifier {
        ArenaRule.daily(dayKey: model.challenge.dailyKeyForToday())
    }

    private var ruleLine: some View {
        VStack(spacing: MenuStyle.tightSpacing) {
            EyebrowText(RuleText.round(rule), color: accent)
            Text(RuleText.detail(rule))
                .font(.system(size: MenuStyle.worldDetailSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dailyRule")
    }

    /// ChallengeScene.ts, Regeln des Tageslaufs - Zahlen aus Config und Balance.
    private var rules: [String] {
        let balance = Balance.shared
        let msPerSecond = 1000.0
        let seconds = Int(ChallengeConfig.durationMs / msPerSecond)
        let coins = balance.dailyCompletionBonusCoins + balance.dailyScoreBonusMaxTiers * balance.dailyScoreBonusCoins
        let xp = balance.dailyCompletionBonusXp + balance.dailyScoreBonusMaxTiers * balance.dailyScoreBonusXp
        return [
            "Du spielst mindestens \(seconds) Sekunden.",
            "Der Seed ist heute f\u{00FC}r alle gleich.",
            "Deine gekauften Talente und ihre Wirkungen sind aktiv.",
            "Einmal t\u{00E4}glich: bis zu \(coins) Bonus-Coins und \(xp) XP.",
            "Der Lauf z\u{00E4}hlt zus\u{00E4}tzlich als normaler Fortschritt.",
        ]
    }

    private func headline(_ title: String, _ detail: String, icon: String) -> some View {
        HStack(spacing: MenuStyle.goalSpacing) {
            ModeIcon(systemName: icon, color: accent)
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                EyebrowText(title, color: accent)
                Text(detail)
                    .font(.system(size: MenuStyle.goalTitleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .glassCard(tint: tint)
    }
}

/// Gegnerwahl und Talentvergabe vor dem Bot-Duell - DuelSelectScene.ts und
/// ChallengeScene.ts `buildTalentDraft`. "Online-Duell" fuehrt in die
/// Bereitschaftslobby (`OnlineDuelView`, Phase 5b).
struct DuelPage: View {
    let world: WorldDef
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var model: AppModel
    @State private var drafting = false
    @State private var draft = TalentRanks()
    @State private var deadline = Date()
    @State private var started = false
    /// Ob der Build ein Vorschlag aus dem vorigen Duell ist (Rematch).
    @State private var hasSuggestion = false

    private static let playerIndex = 0
    private var budget: Int { ChallengeConfig.duelTalentPointBudget }
    private var spent: Int { TalentAllocationSystem.talentPointsSpent(draft) }

    var body: some View {
        PageScaffold(title: drafting ? "BOT-DUELL" : "DUELL", tint: tint, accent: accent, onBack: cancel) {
            EmptyView()
        } content: {
            if drafting { draftContent } else { opponentContent }
        }
        .onAppear {
            // Nach "Rematch" steht schon ein Bot-Duell ohne Runde bereit.
            if let state = model.challenge.getState(), state.kind == .bot, state.rounds.isEmpty {
                beginDraft()
            }
        }
    }

    private func cancel() {
        if drafting { model.challenge.clear() }
        onBack()
    }

    // MARK: Gegnerwahl

    private var opponentContent: some View {
        VStack(alignment: .leading, spacing: PageStyle.listSpacing) {
            EyebrowText("W\u{00C4}HLE GEGNER \u{00B7} \(ArenaStage.label(worldId: world.id))", color: accent)
            opponentCard(title: OnlineDuelText.onlineCardTitle, detail: OnlineDuelText.onlineCardDetail,
                         action: OnlineDuelText.onlineCardAction, icon: "antenna.radiowaves.left.and.right",
                         enabled: true) {
                model.openOnlineDuel(worldId: world.id)
            }
            opponentCard(title: "BOT", detail: "Ein Lauf gegen einen mittelstarken Bot.",
                         action: "Gegen Bot", icon: "cpu", enabled: true) {
                model.prepareBot(worldId: world.id)
                beginDraft()
            }
            Spacer(minLength: 0)
        }
    }

    private func opponentCard(
        title: String, detail: String, action: String, icon: String, enabled: Bool, run: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: MenuStyle.chipSpacing) {
            HStack(spacing: MenuStyle.goalSpacing) {
                ModeIcon(systemName: icon, color: accent)
                VStack(alignment: .leading, spacing: ModeStyle.opponentSpacing) {
                    Text(title)
                        .font(.system(size: PageStyle.cardTitleSize, weight: .heavy, design: .rounded))
                        .kerning(PageStyle.cardMetaKern)
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                    Text(detail)
                        .font(.system(size: PageStyle.cardBodySize, weight: .regular, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            AccentButton(title: action, accent: accent, tint: tint, enabled: enabled, wide: true, action: run)
        }
        .glassCard(tint: tint)
    }

    // MARK: Talentvergabe

    private func beginDraft() {
        draft = model.challenge.duelTalentDraft(for: Self.playerIndex)
        hasSuggestion = TalentAllocationSystem.talentPointsSpent(draft) > 0
        let msPerSecond = 1000.0
        deadline = Date().addingTimeInterval(ChallengeConfig.duelTalentDraftDurationMs / msPerSecond)
        started = false
        drafting = true
    }

    private func change(_ id: TalentId, by delta: Int) {
        guard let next = model.challenge.changeDuelTalentRank(
            Self.playerIndex, talentId: id, delta: delta, budget: budget) else { return }
        draft = next
    }

    private func start() {
        guard !started else { return }
        started = true
        model.startBotRun()
    }

    private var draftContent: some View {
        VStack(spacing: PageStyle.listSpacing) {
            ScrollView {
                VStack(alignment: .leading, spacing: ModeStyle.draftRowSpacing) {
                    Text("Mittelstarker Bot: Halte deine Serie aktiv. Siegbonus: +\(Balance.shared.botVictoryBonusCoins) Coins und +\(Balance.shared.botVictoryBonusXp) XP.")
                        .font(.system(size: PageStyle.cardBodySize, weight: .regular, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                        .fixedSize(horizontal: false, vertical: true)
                    // Die Regel haengt am Seed des Duells, nicht am Tag - sie
                    // steht schon fest, bevor der Spieler seine Talente waehlt.
                    if let seed = model.challenge.getState()?.seed {
                        EyebrowText(RuleText.round(ArenaRule.duel(seed: seed)), color: accent)
                            .accessibilityIdentifier("duelRule")
                    }
                    EyebrowText("DUELL-TALENTE \u{00B7} \(spent)/\(budget) PUNKTE \u{00B7} \(budget - spent) VERBLEIBEND",
                                color: Color(hex: PaletteHex.gold))
                    ForEach(Talents.all, id: \.id) { talent in
                        draftRow(talent)
                    }
                }
                .padding(.bottom, PageStyle.listBottomInset)
            }
            .scrollIndicators(.hidden)
            TimelineView(.periodic(from: .now, by: ModeStyle.draftTickSec)) { context in
                let left = max(0, deadline.timeIntervalSince(context.date))
                Text(left > 0
                    ? "\(Int(left.rounded(.up))) Sekunden zur Talentvergabe"
                    : "Talentvergabe beendet - Duell startet ...")
                    .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.gold))
            }
            AccentButton(title: hasSuggestion ? "Vorschlag \u{00FC}bernehmen" : "Talente best\u{00E4}tigen",
                         icon: "play.fill", accent: accent, tint: tint, wide: true, action: start)
                .padding(.bottom, MenuStyle.bottomPadding)
        }
        // ChallengeScene.ts: Laeuft die Zeit ab, startet das Duell selbst.
        .task(id: deadline) {
            let wait = deadline.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if !Task.isCancelled, drafting { start() }
        }
    }

    private func draftRow(_ talent: TalentDef) -> some View {
        let rank = Talents.rank(draft, talent.id)
        return HStack(spacing: MenuStyle.chipSpacing) {
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                Text(talent.name)
                    .font(.system(size: ModeStyle.draftNameSize, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                Text(talent.perRank)
                    .font(.system(size: ModeStyle.draftDetailSize, weight: .regular, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.gold))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            Spacer(minLength: 0)
            Text("R\(rank)/\(talent.maxRank)")
                .font(.system(size: ModeStyle.draftRankSize, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .frame(width: ModeStyle.draftRankWidth)
            stepper("minus", enabled: rank > 0) { change(talent.id, by: -1) }
                .accessibilityLabel("\(talent.name) senken")
            stepper("plus", enabled: rank < talent.maxRank && spent < budget) { change(talent.id, by: 1) }
                .accessibilityLabel("\(talent.name) steigern")
        }
        .glassCard(tint: tint)
    }

    private func stepper(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: ModeStyle.stepperIconSize, weight: .bold))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .frame(width: ModeStyle.stepperSize, height: ModeStyle.stepperSize)
                .glassPanel(tint: tint, cornerRadius: ModeStyle.stepperSize / 2)
        }
        .buttonStyle(PressScale())
        .opacity(enabled ? 1 : PageStyle.disabledActionAlpha)
        .disabled(!enabled)
    }
}

/// Ergebnis von Tageslauf und Bot-Duell - ChallengeScene.ts `buildResult` mit
/// `challengeResultContent` (resultContent.ts). Derselbe Rahmen wie
/// `ResultView`: Arena-Kulisse, Hero, Glaskarten.
struct ChallengeResultView: View {
    let summary: ChallengeSummary
    @EnvironmentObject private var model: AppModel

    private var isDaily: Bool { summary.kind == .daily }
    private var style: ArenaStyle { .arena }
    private var accent: Color { Color(hex: style.deep.auroraA) }
    private var tint: UInt32 { style.deep.bottom }

    /// Der Spieler steht im Duell vorn (`entries[0]`), der Bot dahinter.
    private enum Verdict { case won, lost, draw }

    private var verdict: Verdict {
        guard let winner = summary.winnerIndex, summary.entries.indices.contains(winner) else { return .draw }
        return winner == 0 ? .won : .lost
    }

    private var verdictColor: Color {
        switch verdict {
        case .won: Color(hex: PaletteHex.success)
        case .lost: Color(hex: PaletteHex.danger)
        case .draw: Color(hex: PaletteHex.inkDim)
        }
    }

    private var badge: String {
        if isDaily { return summary.dailyReward == nil ? "HEUTE SCHON VERBUCHT" : "GESCHAFFT" }
        guard let winner = summary.winnerIndex, summary.entries.indices.contains(winner) else { return "UNENTSCHIEDEN" }
        return "\(summary.entries[winner].label) gewinnt"
    }

    var body: some View {
        ResultLayout { _ in
            ResultHeader(eyebrow: isDaily ? "TAGESLAUF BEENDET" : "DUELL BEENDET", worldName: summary.worldName,
                         accent: accent)
        } hero: { compact in
            VStack(spacing: ResultStyle.headerSpacing) {
                if isDaily {
                    HeroScore(value: summary.entries.first?.round.score ?? 0, caption: "PUNKTE", compact: compact)
                    ResultPill(text: badge, icon: summary.dailyReward == nil ? "checkmark.circle" : "checkmark.seal.fill",
                               color: summary.dailyReward == nil ? Color(hex: PaletteHex.inkDim) : Color(hex: PaletteHex.success),
                               glowing: summary.dailyReward != nil)
                } else {
                    verdictTitle(compact: compact)
                    ResultPill(text: badge, icon: verdict == .won ? "crown.fill" : nil, color: verdictColor,
                               glowing: verdict != .draw)
                }
                Text(isDaily ? "Morgen wartet der n\u{00E4}chste Lauf auf dich." : "Bereit f\u{00FC}r die n\u{00E4}chste Runde?")
                    .font(.system(size: MenuStyle.worldDetailSize, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                    .padding(.top, MenuStyle.lineSpacing)
            }
        } cards: {
            if let reward = summary.dailyReward {
                rewardCard("TAGESBONUS", coins: reward.coins, xp: reward.xp)
            }
            if let reward = summary.botReward {
                rewardCard("BOT BESIEGT", coins: reward.coins, xp: reward.xp,
                           note: reward.localOnly == true ? SyncText.botRewardLocalOnly : nil)
            }
            if isDaily {
                ForEach(Array(summary.entries.enumerated()), id: \.offset) { _, entry in
                    dailyRoundCard(entry)
                }
            } else {
                versusCard
            }
            if let progression = summary.progression {
                progressCard(progression)
                DailyMissionsDoneCard(ids: progression.unlockedAchievementIds, worldId: summary.worldId,
                                      unlocked: model.save.unlockedAchievements, tint: tint)
            }
            if !summary.saved { UnsavedNote() }
        } actions: {
            AccentButton(title: "Zum Men\u{00FC}", icon: "house.fill", accent: accent, tint: tint,
                         wide: true) { model.leaveChallenge() }
            if !isDaily {
                GoldButton(title: "REMATCH", icon: "arrow.triangle.2.circlepath") { model.rematchBot() }
            }
        }
    }

    // MARK: Teile

    private func verdictTitle(compact: Bool) -> some View {
        let text = switch verdict {
        case .won: "SIEG"
        case .lost: "NIEDERLAGE"
        case .draw: "UNENTSCHIEDEN"
        }
        return Text(text)
            .font(.system(size: compact ? ResultStyle.compactVerdictSize : ResultStyle.verdictSize,
                          weight: .black, design: .rounded))
            .kerning(ResultStyle.verdictKern)
            .foregroundStyle(LinearGradient(colors: [.white, verdictColor], startPoint: .top, endPoint: .bottom))
            .shadow(color: Color(hex: MenuPalette.shadow).opacity(ResultStyle.scoreShadowAlpha),
                    radius: ResultStyle.scoreShadowRadius)
            .shadow(color: verdictColor.opacity(ResultStyle.scoreGlowAlpha), radius: ResultStyle.scoreGlowRadius)
            .lineLimit(1)
            .minimumScaleFactor(MenuStyle.minTextScale)
            .accessibilityAddTraits(.isHeader)
    }

    /// `note`: resultContent.ts - eine Bot-Praemie ohne Server-Match bleibt
    /// auf dem Geraet und verschwindet beim naechsten Abgleich.
    private func rewardCard(_ title: String, coins: Int, xp: Int, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: ResultStyle.sectionSpacing) {
            EyebrowText(title, color: Color(hex: PaletteHex.gold))
            HStack(spacing: ResultStyle.tileSpacing) {
                RewardTile(icon: "circle.hexagongrid.fill", label: "COINS", value: "+\(GermanNumber.int(coins))",
                           color: Color(hex: MenuPalette.coin))
                RewardTile(icon: "sparkles", label: "XP", value: "+\(GermanNumber.int(xp))", color: accent)
            }
            if let note {
                Text(note)
                    .font(.system(size: PageStyle.cardMetaSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard(tint: tint)
    }

    private func dailyRoundCard(_ entry: ChallengeSummary.Entry) -> some View {
        VStack(alignment: .leading, spacing: ResultStyle.sectionSpacing) {
            EyebrowText(entry.label.uppercased(), color: accent)
            HStack(spacing: ResultStyle.tileSpacing) {
                RewardTile(icon: "circle.grid.cross.fill", label: relicWord(entry.round.totalCollected).uppercased(),
                           value: "\(entry.round.totalCollected)", color: Color(hex: PaletteHex.ink))
                RewardTile(icon: "flame.fill", label: "BESTE KETTE", value: "\(entry.round.bestCombo)",
                           color: Color(hex: PaletteHex.gold))
            }
        }
        .glassCard(tint: tint)
    }

    /// Spieler und Bot nebeneinander; die Spalte des Siegers leuchtet.
    private var versusCard: some View {
        let scores = summary.entries.map(\.round.score)
        return VStack(spacing: ResultStyle.sectionSpacing) {
            HStack(alignment: .center, spacing: ResultStyle.tileSpacing) {
                ForEach(Array(summary.entries.enumerated()), id: \.offset) { index, entry in
                    if index > 0 {
                        Text("VS")
                            .font(.system(size: ResultStyle.versusMarkSize, weight: .black, design: .rounded))
                            .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    }
                    versusColumn(entry, won: summary.winnerIndex == index)
                }
            }
            if summary.entries.count > 1 {
                HStack(spacing: MenuStyle.chipStackSpacing) {
                    EyebrowText("PUNKTEABSTAND", color: accent)
                    Text("\(GermanNumber.int((scores.max() ?? 0) - (scores.min() ?? 0))) Punkte")
                        .font(.system(size: ResultStyle.rowLabelSize, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .glassCard(tint: tint)
    }

    private func versusColumn(_ entry: ChallengeSummary.Entry, won: Bool) -> some View {
        let winColor = Color(hex: PaletteHex.success)
        let shape = RoundedRectangle(cornerRadius: ResultStyle.tileCornerRadius, style: .continuous)
        return VStack(spacing: ResultStyle.versusSpacing) {
            HStack(spacing: MenuStyle.lineSpacing) {
                if won {
                    Image(systemName: "crown.fill").font(.system(size: ResultStyle.tileIconSize, weight: .bold))
                }
                Text(won ? "SIEG \u{00B7} \(entry.label)" : entry.label)
                    .font(.system(size: ResultStyle.versusLabelSize, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            .foregroundStyle(won ? winColor : Color(hex: PaletteHex.inkDim))
            Text(GermanNumber.int(entry.round.score))
                .font(.system(size: ResultStyle.versusScoreSize, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: won ? PaletteHex.ink : PaletteHex.inkDim))
                .lineLimit(1)
                .minimumScaleFactor(MenuStyle.minTextScale)
            // Zwei feste Zeilen statt eines Umbruchs mitten in "beste Kette".
            VStack(spacing: 0) {
                Text("\(entry.round.totalCollected) \(relicWord(entry.round.totalCollected))")
                Text("beste Kette \(entry.round.bestCombo)")
            }
            .font(.system(size: ResultStyle.versusTextSize, weight: .medium, design: .rounded).monospacedDigit())
            .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
            .lineLimit(1)
            .minimumScaleFactor(MenuStyle.minTextScale)
        }
        .padding(ResultStyle.tilePadding)
        .frame(maxWidth: .infinity)
        .background(shape.fill(won ? winColor.opacity(ResultStyle.winnerFillAlpha) : .white.opacity(ResultStyle.tileFillAlpha)))
        .overlay {
            if won { shape.strokeBorder(winColor.opacity(ResultStyle.winnerStrokeAlpha), lineWidth: MenuStyle.edgeWidth) }
        }
        .shadow(color: winColor.opacity(won ? ResultStyle.winnerGlowAlpha : 0), radius: ResultStyle.winnerGlowRadius)
        .accessibilityElement(children: .combine)
    }

    /// Der Tageslauf zaehlt auch als normaler Run - das soll man sehen.
    private func progressCard(_ progression: ProgressionResult) -> some View {
        VStack(alignment: .leading, spacing: ResultStyle.sectionSpacing) {
            HStack {
                EyebrowText("FORTSCHRITT \u{00B7} LAUF", color: accent)
                Spacer(minLength: 0)
                if progression.levelsGained > 0 {
                    ResultPill(text: "Level \(progression.newLevel) erreicht", icon: "arrow.up.circle.fill",
                               color: Color(hex: PaletteHex.gold), glowing: true)
                }
            }
            HStack(spacing: ResultStyle.tileSpacing) {
                RewardTile(icon: "sparkles", label: "XP", value: "+\(GermanNumber.int(summary.runXp))", color: accent)
                RewardTile(icon: "circle.hexagongrid.fill", label: "COINS",
                           value: "+\(GermanNumber.int(progression.coinsGained))", color: Color(hex: MenuPalette.coin))
            }
        }
        .glassCard(tint: tint)
    }

    private func relicWord(_ count: Int) -> String { count == 1 ? "Relikt" : "Relikte" }
}
