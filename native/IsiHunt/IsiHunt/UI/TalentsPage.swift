import IsiHuntCore
import SwiftUI

/// Talentbaum nach dem Vorbild `TalentScene.ts`: Gruppen Bewegung, Sammeln,
/// Ertrag; je Talent Rang, Wirkung je Rang, aktuelle Gesamtwirkung und
/// "Lernen" fuer einen Talentpunkt. Der Reset ist kostenlos und erstattet
/// alle Punkte - mit Rueckfrage wie im Web.
///
/// Angemeldet bucht der Server (Phase 4b, wie `TalentScene.ts`): erst die
/// Outbox, dann der Serverstand, dann `purchase_talent` bzw. `reset_talents`,
/// und die Antwort wird uebernommen. Im Teststand bleibt alles lokal.
struct TalentsPage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var account: AccountModel
    @State private var confirmReset = false
    /// Eine Buchung beim Server laeuft - weitere Kaeufe warten (TS `busy`).
    @State private var booking = false
    @StateObject private var feedback = FeedbackModel()
    @State private var purchaseCount = 0

    private var save: SaveData { model.save }
    private var invested: Int { TalentAllocationSystem.talentPointsSpent(save.talents) }
    private var stats: PlayerStats { Talents.resolveStats(save.talents) }

    private static let groups: [TalentGroup] = [.movement, .collecting, .yield]

    var body: some View {
        ZStack {
            PageScaffold(title: "TALENTE", tint: tint, accent: accent, onBack: onBack) {
                WalletChips(save: save, tint: tint)
            } content: {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PageStyle.listSpacing) {
                        summary
                        ForEach(Self.groups, id: \.self) { group in
                            EyebrowText(group.rawValue, color: accent)
                                .padding(.top, PageStyle.groupSpacing - PageStyle.listSpacing)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(Talents.all.filter { $0.group == group }, id: \.id) { talent in
                                TalentCard(talent: talent, rank: Talents.rank(save.talents, talent.id),
                                           effect: TalentEffectText.current(talent.id, stats: stats),
                                           canLearn: save.talentPoints > 0 && !booking,
                                           accent: accent, tint: tint) { learn(talent) }
                            }
                        }
                        resetCard
                    }
                    .padding(.bottom, PageStyle.listBottomInset)
                }
                .scrollIndicators(.hidden)
            }
            FeedbackOverlay(model: feedback, tint: tint)
            if confirmReset {
                GlassConfirmation(
                    title: "Willst du wirklich alle Talente zur\u{00FC}cksetzen?",
                    detail: "Kostenlos: Alle \(invested) investierten Talentpunkte werden erstattet.",
                    confirmTitle: "Zur\u{00FC}cksetzen", accent: accent, tint: tint,
                    onCancel: { withAnimation(.spring(duration: MenuStyle.pressSpring)) { confirmReset = false } },
                    onConfirm: reset
                )
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: purchaseCount) { _, _ in save.hapticsEnabled }
    }

    // MARK: Teile

    private var summary: some View {
        HStack(spacing: MenuStyle.goalSpacing) {
            Image(systemName: "sparkles")
                .font(.system(size: MenuStyle.goalSymbolSize, weight: .semibold))
                .foregroundStyle(Color(hex: MenuPalette.talent))
                .frame(width: MenuStyle.goalIconSize, height: MenuStyle.goalIconSize)
                .background(Circle().fill(Color(hex: MenuPalette.talent).opacity(MenuStyle.accentFillAlpha)))
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                Text(save.talentPoints == 1 ? "1 Talentpunkt frei" : "\(save.talentPoints) Talentpunkte frei")
                    .font(.system(size: MenuStyle.goalTitleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                Text(save.talentPoints > 0
                    ? "Jeder Rang kostet einen Punkt. \(invested) bereits investiert."
                    : "Neue Punkte gibt es mit jedem Levelaufstieg. \(invested) investiert.")
                    .font(.system(size: MenuStyle.goalDetailSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .glassCard(tint: tint)
        .accessibilityElement(children: .combine)
    }

    private var resetCard: some View {
        VStack(spacing: MenuStyle.innerSpacing) {
            AccentButton(title: "Talente zur\u{00FC}cksetzen", icon: "arrow.counterclockwise",
                         accent: Color(hex: MenuPalette.talent), tint: tint, enabled: invested > 0 && !booking,
                         wide: true) {
                withAnimation(.spring(duration: MenuStyle.pressSpring)) { confirmReset = true }
            }
            Text("Reset ist kostenlos und erstattet alle investierten Talentpunkte.")
                .font(.system(size: PageStyle.cardMetaSize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                .multilineTextAlignment(.center)
        }
        .padding(.top, PageStyle.groupSpacing)
    }


    // MARK: Handlungen

    /// Der Server bucht, wenn ein Konto da ist - der Teststand bleibt lokal.
    private var serverSync: ProgressSync? {
        guard account.isSignedIn, !SaveSystem.shared.isTestProfileActive() else { return nil }
        return account.sync
    }

    private var bookingFeedback: Feedback {
        Feedback(text: "Wird gebucht \u{00B7} bitte warten \u{2026}", icon: "hourglass", color: Color(hex: PaletteHex.gold))
    }

    private func failure(_ text: String) -> Feedback {
        Feedback(text: text, icon: "exclamationmark.circle", color: Color(hex: PaletteHex.danger))
    }

    private func learn(_ talent: TalentDef) {
        guard !booking else { return }
        if let sync = serverSync {
            booking = true
            feedback.show(bookingFeedback)
            Task {
                // Laeuft zu Ende, auch wenn die Seite inzwischen zu ist: Ein
                // bezahlter Rang darf nicht verloren gehen (TalentScene.ts).
                let result = await sync.purchaseTalent(talent.id)
                booking = false
                model.reloadSave()
                switch result {
                case .success:
                    purchaseCount += 1
                    feedback.show(Feedback(text: "\(talent.name) gelernt", icon: "sparkles", color: accent))
                case .failure(let error):
                    feedback.show(failure(error.message))
                }
                account.refreshSyncStatus()
            }
            return
        }
        let outcome = model.change { ProgressionSystem.purchaseTalent(talent.id, in: &$0) }
        switch outcome {
        case .saved:
            purchaseCount += 1
            feedback.show(Feedback(text: "\(talent.name) gelernt", icon: "sparkles", color: accent))
        case .unsaved:
            feedback.show(.unsaved)
        case .rejected:
            feedback.show(failure("Nicht genug Talentpunkte f\u{00FC}r diesen Rang."))
        }
    }

    private func reset() {
        withAnimation(.spring(duration: MenuStyle.pressSpring)) { confirmReset = false }
        guard !booking else { return }
        if let sync = serverSync {
            booking = true
            feedback.show(bookingFeedback)
            Task {
                let result = await sync.resetTalents()
                booking = false
                model.reloadSave()
                switch result {
                case .success:
                    feedback.show(Feedback(text: "Talente zur\u{00FC}ckgesetzt", icon: "arrow.counterclockwise",
                                           color: accent))
                case .failure(let error):
                    feedback.show(failure(error.message))
                }
            }
            return
        }
        let outcome = model.change { ProgressionSystem.resetTalents(in: &$0) }
        switch outcome {
        case .saved:
            feedback.show(Feedback(text: "Talente zur\u{00FC}ckgesetzt", icon: "arrow.counterclockwise", color: accent))
        case .unsaved:
            feedback.show(.unsaved)
        case .rejected:
            feedback.show(Feedback(text: "Es gibt keine investierten Talentpunkte zum Zur\u{00FC}cksetzen.",
                          icon: "info.circle", color: Color(hex: PaletteHex.gold)))
        }
    }

}

private struct TalentCard: View {
    let talent: TalentDef
    let rank: Int
    let effect: String?
    let canLearn: Bool
    let accent: Color
    let tint: UInt32
    let learn: () -> Void

    private var maxed: Bool { rank >= talent.maxRank }

    var body: some View {
        VStack(alignment: .leading, spacing: MenuStyle.innerSpacing) {
            HStack(alignment: .firstTextBaseline) {
                Text(talent.name)
                    .font(.system(size: PageStyle.cardTitleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                Spacer(minLength: MenuStyle.innerSpacing)
                Text("RANG \(rank)/\(talent.maxRank)")
                    .font(.system(size: PageStyle.cardMetaSize, weight: .bold, design: .rounded).monospacedDigit())
                    .kerning(PageStyle.cardMetaKern)
                    .foregroundStyle(maxed ? Color(hex: PaletteHex.gold) : Color(hex: PaletteHex.inkDim))
            }
            Text(talent.description)
                .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .center, spacing: MenuStyle.innerSpacing) {
                VStack(alignment: .leading, spacing: MenuStyle.chipStackSpacing) {
                    RankPips(rank: rank, maxRank: talent.maxRank, accent: accent)
                    Text(maxed ? "VOLL AUSGEBAUT" : "N\u{00C4}CHSTER \(talent.perRank)")
                        .font(.system(size: PageStyle.cardMetaSize, weight: .bold, design: .rounded))
                        .kerning(PageStyle.cardMetaKern)
                        .foregroundStyle(Color(hex: PaletteHex.gold))
                        .fixedSize(horizontal: false, vertical: true)
                    if let effect {
                        Text("Aktuell \(effect)")
                            .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
                            .foregroundStyle(accent)
                    }
                }
                Spacer(minLength: 0)
                // Mit Verb wie im Web: "1 Punkt" nannte nur den Preis, nicht die Handlung.
                AccentButton(title: maxed ? "Maximum" : "Lernen \u{00B7} 1 Punkt", accent: accent, tint: tint,
                             enabled: !maxed && canLearn, action: learn)
                    .accessibilityLabel(maxed ? "\(talent.name) voll ausgebaut" : "\(talent.name) lernen, ein Talentpunkt")
            }
        }
        .glassCard(tint: tint)
    }
}

/// Ein Punkt je Rang - gefuellt, was gelernt ist.
private struct RankPips: View {
    let rank: Int
    let maxRank: Int
    let accent: Color

    var body: some View {
        HStack(spacing: PageStyle.pipSpacing) {
            ForEach(0..<maxRank, id: \.self) { index in
                let filled = index < rank
                Circle()
                    .fill(filled ? Color(hex: PaletteHex.gold) : .white.opacity(PageStyle.pipEmptyAlpha))
                    .frame(width: PageStyle.pipSize, height: PageStyle.pipSize)
                    .shadow(color: filled ? Color(hex: PaletteHex.gold).opacity(MenuStyle.accentGlowAlpha) : .clear,
                            radius: MenuStyle.smallGlowRadius)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Gesamtwirkung eines Talents als kurzer Text ("+15% Tempo"). Dieselben
/// Rechnungen wie `RunSetup.activeTalentLines` (Pausenliste), hier je Talent
/// und mit Glueckstreffer. `nil`, solange das Talent nichts bewirkt.
enum TalentEffectText {
    private static let percent = 100.0
    private static let msPerSecond = 1000.0

    static func current(_ id: TalentId, stats: PlayerStats) -> String? {
        switch id {
        case .reach:
            let value = JS.roundToInt(stats.collectRadius - GameConfig.playerBaseCollectRadius)
            return value > 0 ? "+\(value) Sammelradius" : nil
        case .swiftness:
            let value = JS.roundToInt((stats.moveSpeed / GameConfig.playerBaseSpeed - 1) * percent)
            return value > 0 ? "+\(value)% Tempo" : nil
        case .magnetism:
            let value = JS.roundToInt(stats.magnetRadius)
            return value > 0 ? "+\(value) Sogreichweite" : nil
        case .endurance:
            let value = JS.roundToInt((stats.runDurationMs - GameConfig.runDurationMs) / msPerSecond)
            return value > 0 ? "+\(value) Sekunden" : nil
        case .focus:
            let value = JS.roundToInt(stats.comboGraceMs - GameConfig.comboGraceMs)
            return value > 0 ? "+\(value) ms Combo-Fenster" : nil
        case .prospector:
            let value = JS.roundToInt(stats.rarityPromotionChance * percent)
            return value > 0 ? "+\(value)% Aufstiegschance" : nil
        case .insight:
            let value = JS.roundToInt((stats.xpMultiplier - 1) * percent)
            return value > 0 ? "+\(value)% XP" : nil
        case .fortune:
            let value = JS.roundToInt((stats.scoreMultiplier - 1) * percent)
            return value > 0 ? "+\(value)% Punkte" : nil
        case .resonance:
            guard stats.seriesMultiplierBonus > 0 else { return nil }
            return "+\(GermanNumber.upToTwo(stats.seriesMultiplierBonus))x Serienbonus"
        case .shield:
            let value = JS.roundToInt(stats.obstacleResistance * percent)
            return value > 0 ? "-\(value)% Hinderniswirkung" : nil
        case .luck:
            let talentShare = stats.critChance - Balance.shared.data.talents.baseCritChance
            let value = JS.roundToInt(talentShare * percent)
            return value > 0 ? "+\(value)% Chance auf \u{00D7}3" : nil
        }
    }
}
