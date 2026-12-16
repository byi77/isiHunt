import IsiHuntCore
import SwiftUI

/// Vorschalt-Seite des Endlosmodus: Rekord, Regeln, Start.
///
/// Im Web startet "Endlos" ohne Zwischenseite direkt die Runde
/// (MenuScene.ts); die Erklaerung steht dort nur verstreut in HUD und
/// Bestenliste. Hier steht sie einmal vorne, wie die Einfuehrung von Duell
/// und Tageslauf (ChallengeScene.ts `buildIntro`).
struct EndlessPage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var model: AppModel
    @ObservedObject var record: EndlessRecordStore

    private var firstWorld: WorldDef { Endless.world(1) }

    var body: some View {
        PageScaffold(title: "ENDLOS", tint: tint, accent: accent, onBack: onBack) {
            EmptyView()
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: PageStyle.listSpacing) {
                    recordCard
                    EyebrowText("SO L\u{00C4}UFT ES", color: accent)
                        .padding(.top, PageStyle.groupSpacing - PageStyle.listSpacing)
                    RuleList(rules: rules, accent: accent, tint: tint)
                }
                .padding(.bottom, PageStyle.listBottomInset)
            }
            .scrollIndicators(.hidden)
            AccentButton(title: "Endlos starten", icon: "infinity", accent: accent, tint: tint, wide: true) {
                model.startEndless()
            }
            .padding(.bottom, MenuStyle.bottomPadding)
        }
    }

    private var recordCard: some View {
        HStack(spacing: MenuStyle.goalSpacing) {
            ModeIcon(systemName: "trophy.fill", color: Color(hex: MenuPalette.coin))
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                EyebrowText("DEIN REKORD", color: accent)
                if let best = record.best {
                    Text("\(GermanNumber.int(best.totalScore)) Punkte")
                        .font(.system(size: MenuStyle.goalTitleSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                    Text("Bis Runde \(best.round) \u{00B7} nur auf diesem Ger\u{00E4}t")
                        .font(.system(size: PageStyle.cardBodySize, weight: .regular, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim))
                } else {
                    Text("Noch keine Serie gespielt")
                        .font(.system(size: MenuStyle.goalTitleSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                }
            }
            Spacer(minLength: 0)
        }
        .glassCard(tint: tint)
        .accessibilityElement(children: .combine)
    }

    /// Alle Zahlen aus `Endless` - aendert sich die Balance, stimmt der Text.
    private var rules: [String] {
        let msPerSecond = 1000.0
        let percent = 100.0
        let seconds = Int(Endless.roundMs / msPerSecond)
        let shield = Int(Endless.seriesShieldMs / msPerSecond)
        let shrink = Int((Endless.seriesGraceShrinkPerRound * percent).rounded())
        return [
            "Runden zu \(seconds) Sekunden. Start auf \(ArenaStage.name(worldId: firstWorld.id)), alle zwei Runden eine Stufe h\u{00F6}her.",
            "Jede Runde hat ein Ziel f\u{00FC}r den Gesamtstand - erste H\u{00FC}rde \(GermanNumber.int(Int(Endless.totalGate(1)))) Punkte.",
            "Runde N z\u{00E4}hlt jeden Punkt N-fach - das Ziel w\u{00E4}chst mit.",
            "Deine Serie l\u{00E4}uft \u{00FC}ber den Checkpoint weiter, die ersten \(shield) Sekunden gesch\u{00FC}tzt.",
            "Je Runde wird das Serienfenster um \(shrink) % k\u{00FC}rzer, Relikte bleiben k\u{00FC}rzer sichtbar.",
            "Am Checkpoint w\u{00E4}hlst du ein Talent, jede \(Endless.doubleTalentEvery). Runde zwei - nur f\u{00FC}r diese Serie.",
            "Hindernisse bremsen nur, sie kosten keine Zeit.",
            "Jede Runde z\u{00E4}hlt sofort als Fortschritt: XP, Coins und Erfolge bleiben.",
        ]
    }
}

/// Checkpoint zwischen zwei Endlos-Runden - GameScene.ts
/// `showEndlessCheckpoint`: Bilanz, Talentwahl, weiter oder aussteigen.
struct EndlessCheckpointView: View {
    let result: EndlessRoundResult
    let onContinue: (EndlessState) -> Void
    let onExit: () -> Void

    @State private var state: EndlessState
    @State private var remaining: Int
    @State private var offer: [TalentId]
    @State private var confirmExit = false

    init(result: EndlessRoundResult, onContinue: @escaping (EndlessState) -> Void, onExit: @escaping () -> Void) {
        self.result = result
        self.onContinue = onContinue
        self.onExit = onExit
        _state = State(initialValue: result.state)
        _remaining = State(initialValue: EndlessSystem.talentPicks(afterRound: result.state.round))
        _offer = State(initialValue: EndlessSystem.offer(result.state))
    }

    private var nextRound: Int { state.round + 1 }
    private var nextWorld: WorldDef { Endless.world(nextRound) }
    private var tint: UInt32 { WorldStyle.of(result.summary.stats.worldId).deep.bottom }
    /// Gold fuer die Wahl selbst, Weltfarbe fuer den Ertrag - wie im Ergebnis.
    private var accent: Color { Color(hex: PaletteHex.gold) }
    private var worldAccent: Color { Color(hex: WorldStyle.of(result.summary.stats.worldId).deep.auroraA) }
    private var choosing: Bool { remaining > 0 && !offer.isEmpty }

    var body: some View {
        ZStack {
            RunOverlayShade()
            ScrollView {
                VStack(spacing: ModeStyle.checkpointSpacing) {
                    header
                    rewardTiles
                    nextRoundRow
                    if choosing {
                        EyebrowText("TALENT W\u{00C4}HLEN \u{00B7} \(remaining) FREI", color: accent)
                            .padding(.top, MenuStyle.lineSpacing)
                        ForEach(offer, id: \.self) { id in
                            TalentChoiceTile(id: id, rank: Talents.rank(state.talents, id), accent: accent, tint: tint) {
                                pick(id)
                            }
                        }
                    } else {
                        GoldButton(title: "WEITER", icon: "play.fill") {
                            onContinue(EndlessSystem.nextRound(state))
                        }
                        .padding(.top, MenuStyle.lineSpacing)
                    }
                    QuietButton(title: "Serie beenden", icon: "flag.checkered", tint: tint) {
                        withAnimation(.spring(duration: MenuStyle.pressSpring)) { confirmExit = true }
                    }
                    .padding(.top, MenuStyle.lineSpacing)
                }
                .padding(PageStyle.dialogPadding)
                .frame(maxWidth: ResultStyle.overlayMaxWidth)
                .glassPanel(tint: tint)
                .padding(.horizontal, MenuStyle.horizontalPadding)
                .containerRelativeFrame(.vertical, alignment: .center) { length, _ in length }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)

            if confirmExit {
                // Der Knopf liegt unter den Talentwahlen; ein verrutschter
                // Daumen beendete im Web die Serie ohne Rueckweg.
                GlassConfirmation(
                    title: "Serie wirklich beenden?",
                    detail: "Die Serie ist danach vorbei und kann nicht fortgesetzt werden. Verdiente Punkte, XP und Coins bleiben.",
                    confirmTitle: "Ja, beenden", accent: Color(hex: PaletteHex.danger), tint: tint,
                    onCancel: { withAnimation(.spring(duration: MenuStyle.pressSpring)) { confirmExit = false } },
                    onConfirm: onExit
                )
            }
        }
    }

    private var header: some View {
        VStack(spacing: MenuStyle.tightSpacing) {
            EyebrowText("CHECKPOINT \(state.round) ERREICHT", color: accent)
                .accessibilityAddTraits(.isHeader)
            Text(GermanNumber.int(state.totalScore))
                .font(.system(size: ModeStyle.checkpointScoreSize, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(LinearGradient(colors: [Color(hex: MenuPalette.huntTop), Color(hex: MenuPalette.huntMid)],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(hex: MenuPalette.huntGlow).opacity(ResultStyle.scoreGlowAlpha),
                        radius: ResultStyle.scoreGlowRadius)
                .lineLimit(1)
                .minimumScaleFactor(MenuStyle.minTextScale)
            Text("PUNKTE GESAMT")
                .font(.system(size: ResultStyle.scoreCaptionSize, weight: .bold, design: .rounded))
                .kerning(MenuStyle.taglineKern)
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.taglineAlpha))
        }
        .accessibilityElement(children: .combine)
    }

    private var rewardTiles: some View {
        HStack(spacing: ResultStyle.tileSpacing) {
            RewardTile(icon: "sparkles", label: "XP", value: "+\(GermanNumber.int(result.summary.stats.xpGained))",
                       color: worldAccent)
            RewardTile(icon: "circle.hexagongrid.fill", label: "COINS",
                       value: "+\(GermanNumber.int(result.summary.progression.coinsGained))",
                       color: Color(hex: MenuPalette.coin))
        }
    }

    /// Was die naechste Runde bringt: Stufe, Ziel und Punktefaktor.
    private var nextRoundRow: some View {
        HStack(spacing: ResultStyle.tileSpacing) {
            RewardTile(icon: "stairs", label: "N\u{00C4}CHSTE STUFE", value: ArenaStage.label(worldId: nextWorld.id),
                       color: Color(hex: WorldStyle.of(nextWorld.id).deep.auroraA))
            RewardTile(icon: "flag.fill", label: "N\u{00C4}CHSTES ZIEL",
                       value: GermanNumber.int(Int(Endless.totalGate(nextRound))),
                       detail: "Punkte \u{00D7}\(GermanNumber.upToTwo(Endless.rewards(nextRound).scoreMultiplier))",
                       color: Color(hex: PaletteHex.gold))
        }
    }

    private func pick(_ id: TalentId) {
        guard EndlessSystem.pick(id, in: &state) else { return }
        withAnimation(.spring(duration: MenuStyle.pressSpring)) {
            remaining -= 1
            offer = EndlessSystem.offer(state)
        }
    }
}

/// Eine Talentwahl am Checkpoint: Symbol, Name, Wirkung, Rang vorher und
/// nachher. Die ganze Kachel ist der Knopf - am Checkpoint zaehlt Tempo.
private struct TalentChoiceTile: View {
    let id: TalentId
    /// Rang in dieser Serie vor der Wahl.
    let rank: Int
    let accent: Color
    let tint: UInt32
    let action: () -> Void

    private var def: TalentDef? { Talents.def(id) }
    private var maxRank: Int { Talents.maxRank(id) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: MenuStyle.innerSpacing) {
                Image(systemName: TalentGlyph.symbol(id))
                    .font(.system(size: ModeStyle.talentTileSymbolSize, weight: .bold))
                    .foregroundStyle(accent)
                    .frame(width: ModeStyle.talentTileIconSize, height: ModeStyle.talentTileIconSize)
                    .background(Circle().fill(accent.opacity(MenuStyle.accentFillAlpha)))
                    .overlay(Circle().stroke(accent.opacity(MenuStyle.accentStrokeAlpha), lineWidth: MenuStyle.edgeWidth))
                    .shadow(color: accent.opacity(MenuStyle.accentStrokeAlpha), radius: MenuStyle.smallGlowRadius)
                VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(def?.name ?? id.rawValue)
                            .font(.system(size: ModeStyle.talentTileNameSize, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: PaletteHex.ink))
                        Spacer(minLength: MenuStyle.chipStackSpacing)
                        Text("RANG \(rank) \u{2192} \(rank + 1)/\(maxRank)")
                            .font(.system(size: PageStyle.cardMetaSize, weight: .bold, design: .rounded).monospacedDigit())
                            .kerning(PageStyle.cardMetaKern)
                            .foregroundStyle(accent)
                    }
                    if let def {
                        Text(def.description)
                            .font(.system(size: ModeStyle.talentTileDetailSize, design: .rounded))
                            .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("+1 Rang: \(def.perRank)")
                            .font(.system(size: PageStyle.cardMetaSize, weight: .semibold, design: .rounded))
                            .foregroundStyle(accent.opacity(MenuStyle.dimTextAlpha))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(PageStyle.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(tint: tint, cornerRadius: PageStyle.cardCornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: PageStyle.cardCornerRadius, style: .continuous)
                    .strokeBorder(accent.opacity(ModeStyle.talentTileStrokeAlpha), lineWidth: MenuStyle.edgeWidth)
            )
            .contentShape(RoundedRectangle(cornerRadius: PageStyle.cardCornerRadius, style: .continuous))
        }
        .buttonStyle(PressScale())
        .accessibilityLabel("\(def?.name ?? id.rawValue) w\u{00E4}hlen, Rang \(rank + 1) von \(maxRank)")
    }
}

/// Abdunklung ueber der laufenden Runde fuer Checkpoint und Pause: Das
/// Material macht sie unscharf, Schwarz darueber nimmt ihr die Unruhe.
struct RunOverlayShade: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Color(hex: MenuPalette.shadow).opacity(ResultStyle.overlayShadeAlpha)
        }
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: Bausteine der Modus-Seiten

/// Rundes Symbol links in einer Karte - wie das Zielsymbol im Hauptmenue.
struct ModeIcon: View {
    let systemName: String
    let color: Color

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: MenuStyle.goalSymbolSize, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: MenuStyle.goalIconSize, height: MenuStyle.goalIconSize)
            .background(Circle().fill(color.opacity(MenuStyle.accentFillAlpha)))
    }
}

/// Regeln als Punktliste in einer Glaskarte (ChallengeScene.ts `rules`).
struct RuleList: View {
    let rules: [String]
    let accent: Color
    let tint: UInt32

    var body: some View {
        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            ForEach(rules, id: \.self) { rule in
                HStack(alignment: .firstTextBaseline, spacing: MenuStyle.chipSpacing) {
                    Circle().fill(accent).frame(width: ModeStyle.bulletSize, height: ModeStyle.bulletSize)
                    Text(rule)
                        .font(.system(size: PageStyle.cardBodySize, weight: .regular, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .glassCard(tint: tint)
    }
}
