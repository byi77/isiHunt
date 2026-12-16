import IsiHuntCore
import SpriteKit
import SwiftUI

/// Haelt die Kulissenszene ueber Neuzeichnungen der View hinweg.
@MainActor
final class MenuStage: ObservableObject {
    private(set) var scene: MenuScene?
    private var pendingHero: CGRect?
    /// Gewuenschte Sichtbarkeit, falls sie vor der Szene feststeht - eine
    /// Seite ohne Planet (Online-Duell) blendet ihn sonst erst beim ersten
    /// Wechsel aus.
    private var pendingHeroVisible: Bool?

    func makeScene(viewSize: CGSize, world: WorldStyle, look: ShipLook) {
        guard scene == nil, viewSize.width > 0, viewSize.height > 0 else { return }
        let scene = MenuScene(viewSize: viewSize, world: world, look: look)
        if let pendingHero { scene.layoutHero(frame: pendingHero, animated: false) }
        if let pendingHeroVisible { scene.setHeroVisible(pendingHeroVisible) }
        self.scene = scene
        objectWillChange.send()
    }

    /// - Parameter animated: `false` fuer eine Flaeche, die mit dem Inhalt
    ///   scrollt (Ergebnisseite) - dort soll der Planet folgen, nicht neu einblenden.
    func layoutHero(_ frame: CGRect, animated: Bool = true) {
        pendingHero = frame
        scene?.layoutHero(frame: frame, animated: animated)
    }

    /// Schiff tauschen, ohne die Welt neu einzublenden (Anprobe im Shop).
    func setLook(_ look: ShipLook) {
        scene?.setLook(look)
    }

    /// Planet und Schiff stehen nur im Menue und im Shop; vor Listen waeren
    /// sie Unruhe hinter dem Text.
    func setHeroVisible(_ visible: Bool) {
        pendingHeroVisible = visible
        scene?.setHeroVisible(visible)
    }
}

/// Die Unterseiten der unteren Leiste und der drei Modus-Knoepfe.
enum MenuPage: Hashable {
    case talents, shop, collection, achievements, leaderboard, settings
    case endless, daily, duel
    case profile, rewardCode
    /// Wartungsbereich (E4) - versteckt hinter der Versionsnummer.
    case admin

    /// Nur der Shop zeigt Planet und Schiff - als Anprobe.
    var showsHero: Bool { self == .shop }
}

/// Hauptmenue im Stil D (Phase 3, ADR-0043/0044) nach dem Vorbild
/// `src/ui/MenuView.ts`: Profil, Weltwahl mit Planet und Schiff, naechstes
/// Ziel, Jagd. Sync und Online-Teile des Webs fehlen bewusst. Die untere
/// Leiste oeffnet die Unterseiten; Endlos, Tageslauf und Duell (gegen den
/// Bot) oeffnen ihre Vorschalt-Seite.
///
/// Warum die Unterseiten hier eingeblendet werden statt per NavigationStack:
/// Die Tiefsee-Kulisse ist eine einzige SpriteKit-Szene. Liegen die Seiten
/// ueber derselben Szene, bleibt sie sichtbar und laeuft weiter, und der Shop
/// kann ihr Schiff fuer die Anprobe benutzen. Ein NavigationStack braechte
/// eigene, undurchsichtige Hintergruende und Systemleisten mit.
struct MenuView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var account: AccountModel
    @EnvironmentObject private var boosts: RunBoostModel
    @StateObject private var stage = MenuStage()
    /// Login-Bonus (MenuScene.ts `showLoginBonusPopup`).
    @StateObject private var bonusFeedback = FeedbackModel()
    @State private var selectedWorldId: String?
    @State private var huntGlow = false
    @State private var page: MenuPage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var save: SaveData { model.save }
    private var unlocked: [WorldDef] { Worlds.unlocked(level: save.level) }

    /// Zuletzt gespielte Welt vorauswaehlen - wie `GameScene.ts`, das ohne
    /// Angabe `save.lastWorldId` nimmt. Gesperrte Welten nie.
    private var world: WorldDef {
        if let selectedWorldId, let match = unlocked.first(where: { $0.id == selectedWorldId }) { return match }
        if let last = unlocked.first(where: { $0.id == save.lastWorldId }) { return last }
        return unlocked.first ?? Worlds.get(Worlds.defaultWorldId)
    }

    private var style: WorldStyle { WorldStyle.of(world.id) }
    private var accent: Color { Color(hex: style.deep.auroraA) }

    var body: some View {
        ZStack {
            stageLayer
            if let page, !page.showsHero {
                Color(hex: MenuPalette.shadow).opacity(PageStyle.listDimAlpha)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
            GeometryReader { geo in
                let compact = Double(geo.size.height) < MenuStyle.compactHeight
                ZStack {
                    if let page {
                        pageView(page, compact: compact)
                            .transition(.opacity)
                    } else {
                        content(compact: compact)
                            .transition(.opacity)
                    }
                }
            }
            FeedbackOverlay(model: bonusFeedback, tint: style.deep.bottom)
        }
        .animation(.easeInOut(duration: PageStyle.pageFadeSec), value: page)
        .onChange(of: account.loginBonusClaimed, initial: true) { _, claimed in
            guard claimed else { return }
            account.loginBonusClaimed = false
            // Wortlaut wie im Web: "TAEGLICHER BONUS / +25 COINS".
            bonusFeedback.show(Feedback(
                text: "T\u{00E4}glicher Bonus: +\(Balance.shared.dailyLoginBonusCoins) Coins",
                icon: "gift.fill", color: Color(hex: MenuPalette.coin)))
        }
        .onAppear {
            boosts.refresh()
            // Rematch im Duellergebnis fuehrt direkt zur Talentvergabe.
            guard let pending = model.pendingPage else { return }
            model.pendingPage = nil
            page = pending
        }
        .sensoryFeedback(.selection, trigger: world.id) { _, _ in save.hapticsEnabled }
        .onChange(of: page) { _, newPage in
            stage.setHeroVisible(newPage?.showsHero ?? true)
            // Zurueck im Menue traegt das Schiff, was gekauft oder angezogen
            // wurde - nicht die letzte Anprobe.
            if newPage == nil { stage.setLook(ShipLook.of(save: save, worldStyle: style)) }
        }
    }

    // MARK: Unterseiten

    private func open(_ target: MenuPage) {
        page = target
    }

    /// Zurueck ins Hauptmenue - wie im Web eine Rueckkehr in die
    /// `MenuScene`: gedrosselter Abgleich samt Upload.
    private func closePage() {
        page = nil
        account.menuReturned()
        // Nach einem eingeloesten Code stehen womoeglich neue Bonusrechte bereit.
        boosts.refresh()
    }

    @ViewBuilder
    private func pageView(_ page: MenuPage, compact: Bool) -> some View {
        let tint = style.deep.bottom
        switch page {
        case .talents:
            TalentsPage(accent: accent, tint: tint, onBack: closePage)
        case .shop:
            ShopPage(world: style, accent: accent, tint: tint, compact: compact, stage: stage, onBack: closePage)
        case .collection:
            CollectionPage(accent: accent, tint: tint, onBack: closePage)
        case .achievements:
            AchievementsPage(accent: accent, tint: tint, onBack: closePage)
        case .leaderboard:
            LeaderboardPage(world: world, accent: accent, tint: tint, onBack: closePage)
        case .settings:
            SettingsPage(accent: accent, tint: tint, onBack: closePage, onOpenProfile: { open(.profile) },
                         onOpenRewardCode: { open(.rewardCode) }, onOpenAdmin: { open(.admin) })
        case .profile:
            ProfilePage(world: world, accent: accent, tint: tint, onBack: closePage,
                        onOpenCollection: { open(.collection) }, onOpenSettings: { open(.settings) },
                        onOpenRewardCode: { open(.rewardCode) })
        case .rewardCode:
            RewardCodePage(accent: accent, tint: tint, onBack: closePage)
        case .admin:
            AdminPage(accent: accent, tint: tint, onBack: closePage)
        case .endless:
            EndlessPage(accent: accent, tint: tint, onBack: closePage, record: model.endlessRecord)
        case .daily:
            DailyPage(world: world, accent: accent, tint: tint, onBack: closePage)
        case .duel:
            DuelPage(world: world, accent: accent, tint: tint, onBack: closePage)
        }
    }

    // MARK: Kulisse

    private var stageLayer: some View {
        MenuStageLayer(stage: stage, worldId: world.id, look: ShipLook.of(save: save, worldStyle: style))
    }

    // MARK: Aufbau

    private func content(compact: Bool) -> some View {
        VStack(spacing: compact ? MenuStyle.compactSectionSpacing : MenuStyle.sectionSpacing) {
            header
            wordmark(compact: compact)
            hero
            worldInfo(compact: compact)
            nextGoalCard
            huntButton(compact: compact)
            boostSection
            secondaryRow
            tabBar
        }
        .padding(.horizontal, MenuStyle.horizontalPadding)
        .padding(.top, MenuStyle.topPadding)
        .padding(.bottom, MenuStyle.bottomPadding)
    }

    // MARK: Kopfzeile

    private var header: some View {
        let progress = ProgressionSystem.getLevelProgress(save)
        return HStack(spacing: MenuStyle.chipSpacing) {
            HStack(spacing: MenuStyle.innerSpacing) {
                LevelRing(level: progress.level, ratio: progress.ratio, accent: accent)
                VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
                    Text(save.playerName.isEmpty ? "Level \(progress.level)" : save.playerName)
                        .font(.system(size: MenuStyle.profileNameSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                        .lineLimit(1)
                    GlowBar(ratio: progress.ratio, accent: accent)
                    Text(progress.xpNeeded > 0
                        ? "\(GermanNumber.int(progress.xpInLevel)) / \(GermanNumber.int(progress.xpNeeded)) XP"
                        : "Maximales Level")
                        .font(.system(size: MenuStyle.xpTextSize, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        .lineLimit(1)
                }
                // Der Pfeil zeigt, dass die Karte zum Profil fuehrt.
                Image(systemName: "chevron.right")
                    .font(.system(size: MenuStyle.secondaryIconSize, weight: .bold))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
            }
            .padding(.leading, MenuStyle.profileLeadingPadding)
            .padding(.trailing, MenuStyle.profileTrailingPadding)
            .frame(maxWidth: .infinity, minHeight: MenuStyle.headerHeight, alignment: .leading)
            .glassPanel(tint: style.deep.bottom)
            // Im Web fuehrt der Knopf "Profil \u{203A}" in der Profilkarte des
            // Menues zum Profil (`MenuView.ts`). Hier ist die ganze Karte mit
            // Name und Level der Knopf.
            .contentShape(Rectangle())
            .onTapGesture { open(.profile) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Profil \u{00F6}ffnen")

            VStack(spacing: MenuStyle.chipStackSpacing) {
                StatChip(icon: "circle.hexagongrid.fill", value: GermanNumber.int(save.coins),
                         color: Color(hex: MenuPalette.coin), tint: style.deep.bottom)
                    .accessibilityLabel("\(GermanNumber.int(save.coins)) Coins")
                StatChip(icon: "sparkles", value: "\(save.talentPoints)",
                         color: Color(hex: MenuPalette.talent), tint: style.deep.bottom,
                         highlighted: save.talentPoints > 0)
                    .accessibilityLabel("\(save.talentPoints) Talentpunkte")
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func wordmark(compact: Bool) -> some View {
        VStack(spacing: MenuStyle.tightSpacing) {
            Text("isiHunt")
                .font(.system(size: compact ? MenuStyle.compactTitleSize : MenuStyle.titleSize,
                              weight: .heavy, design: .rounded))
                .kerning(MenuStyle.titleKern)
                .foregroundStyle(
                    LinearGradient(colors: [.white, Color(hex: style.deep.mote)],
                                   startPoint: .top, endPoint: .bottom)
                )
                .shadow(color: accent.opacity(MenuStyle.titleGlowAlpha), radius: MenuStyle.titleGlowRadius)
            if !compact {
                Text("JAGE DAS LICHT")
                    .font(.system(size: MenuStyle.taglineSize, weight: .semibold, design: .rounded))
                    .kerning(MenuStyle.taglineKern)
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.taglineAlpha))
            }
        }
        .accessibilityAddTraits(.isHeader)
        .overlay(alignment: .bottom) { syncBadge }
    }

    /// Nur sichtbar, solange etwas wartet oder unterwegs ist.
    @ViewBuilder
    private var syncBadge: some View {
        if account.syncStatus != .upToDate || account.outboxSaveFailed {
            SyncStatusBadge(status: account.syncStatus, outboxSaveFailed: account.outboxSaveFailed,
                            accent: accent, tint: style.deep.bottom)
                // Breiter als der Schriftzug darf sie sein - abgeschnitten nicht.
                .fixedSize()
                .offset(y: SyncStyle.badgeHeight / 2 + SyncStyle.badgeOffsetY)
                .transition(.opacity)
                .animation(.easeInOut(duration: PageStyle.pageFadeSec), value: account.syncStatus)
        }
    }

    // MARK: Weltwahl

    private var worldIndex: Int { unlocked.firstIndex(where: { $0.id == world.id }) ?? 0 }

    private func step(_ direction: Int) {
        let target = worldIndex + direction
        guard unlocked.indices.contains(target) else { return }
        let next = unlocked[target]
        selectedWorldId = next.id
        let nextStyle = WorldStyle.of(next.id)
        stage.scene?.show(world: nextStyle, look: ShipLook.of(save: save, worldStyle: nextStyle))
    }

    /// Freier Bereich fuer Planet und Schiff - gezeichnet wird in der Szene.
    private var hero: some View {
        Color.clear
            .frame(maxWidth: .infinity, minHeight: MenuStyle.minHeroHeight, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage.layoutHero($0) }
            .overlay(alignment: .leading) {
                ArrowButton(systemName: "chevron.left", enabled: worldIndex > 0, tint: style.deep.bottom) { step(-1) }
                    .accessibilityLabel("Vorherige Welt")
            }
            .overlay(alignment: .trailing) {
                ArrowButton(systemName: "chevron.right", enabled: worldIndex < unlocked.count - 1,
                            tint: style.deep.bottom) { step(1) }
                    .accessibilityLabel("N\u{00E4}chste Welt")
            }
            .gesture(
                DragGesture(minimumDistance: MenuStyle.swipeThreshold / 2)
                    .onEnded { value in
                        let dx = Double(value.translation.width)
                        if dx <= -MenuStyle.swipeThreshold { step(1) } else if dx >= MenuStyle.swipeThreshold { step(-1) }
                    }
            )
    }

    private func worldInfo(compact: Bool) -> some View {
        let stars = WorldStars.count(unlockedAchievements: save.unlockedAchievements, worldId: world.id)
        return VStack(spacing: MenuStyle.chipStackSpacing) {
            HStack(spacing: MenuStyle.innerSpacing) {
                Text(world.name)
                    .font(.system(size: compact ? MenuStyle.compactWorldNameSize : MenuStyle.worldNameSize,
                                  weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .shadow(color: accent.opacity(MenuStyle.worldNameGlowAlpha), radius: MenuStyle.worldNameGlowRadius)
                StarRow(count: stars)
            }
            .id(world.id)
            .transition(.opacity)
            Text(worldSubtitle)
                .font(.system(size: MenuStyle.worldDetailSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                .lineLimit(1)
                .minimumScaleFactor(MenuStyle.minTextScale)
            PageDots(selected: world.id, level: save.level, accent: accent)
        }
        .animation(.easeOut(duration: MenuStyle.worldChangeSec), value: world.id)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(world.name), \(stars) von \(WorldStars.starsPerWorld) Sternen. \(worldSubtitle)")
    }

    /// Wie `MenuView.ts worldSelection`: Eigenheit, Bonus und - falls die
    /// naechste Welt noch zu ist - deren Freischaltlevel.
    private var worldSubtitle: String {
        let feature = WorldText.feature(world.modifier)
        let (scoreBonus, xpBonus) = WorldText.bonusPercent(world)
        let allIndex = Worlds.all.firstIndex(where: { $0.id == world.id }) ?? 0
        if Worlds.all.indices.contains(allIndex + 1), Worlds.all[allIndex + 1].unlockLevel > save.level {
            let locked = Worlds.all[allIndex + 1]
            let bonus = scoreBonus != 0 ? "+\(scoreBonus) % Punkte \u{00B7} " : ""
            return "\(feature) \u{00B7} \(bonus)N\u{00E4}chste: \(locked.name) ab Level \(locked.unlockLevel)"
        }
        if scoreBonus == 0, xpBonus == 0 {
            return "Welt \(allIndex + 1)/\(Worlds.all.count) \u{00B7} \(feature) \u{00B7} Basisbeute"
        }
        return "Welt \(allIndex + 1)/\(Worlds.all.count) \u{00B7} \(feature) \u{00B7} Punkte +\(scoreBonus) % \u{00B7} XP +\(xpBonus) %"
    }

    // MARK: Naechstes Ziel

    private var nextGoalCard: some View {
        let shapes = Shop.shapes.map { ShapeOffer(id: $0.id, name: $0.name, cost: $0.cost) }
        let goal = NextGoalSystem.getNextGoal(save, shapes: shapes)
        let icon: String = switch goal.kind {
        case .talent: "sparkles"
        case .world: "globe.europe.africa.fill"
        case .shop: "bag.fill"
        case .daily: "calendar"
        case .run: "play.fill"
        }
        return HStack(spacing: MenuStyle.goalSpacing) {
            Image(systemName: icon)
                .font(.system(size: MenuStyle.goalSymbolSize, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: MenuStyle.goalIconSize, height: MenuStyle.goalIconSize)
                .background(Circle().fill(accent.opacity(MenuStyle.accentFillAlpha)))
                .overlay(Circle().stroke(accent.opacity(MenuStyle.accentStrokeAlpha), lineWidth: MenuStyle.edgeWidth))
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                Text("N\u{00C4}CHSTES ZIEL")
                    .font(.system(size: MenuStyle.eyebrowSize, weight: .bold, design: .rounded))
                    .kerning(MenuStyle.eyebrowKern)
                    .foregroundStyle(accent)
                Text(goal.title)
                    .font(.system(size: MenuStyle.goalTitleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
                Text(goal.detail)
                    .font(.system(size: MenuStyle.goalDetailSize, weight: .regular, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(MenuStyle.goalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(tint: style.deep.bottom)
        .accessibilityElement(children: .combine)
    }

    // MARK: Aktionen

    private func huntButton(compact: Bool) -> some View {
        Button {
            model.startRun(worldId: world.id)
        } label: {
            HStack(spacing: MenuStyle.innerSpacing) {
                Image(systemName: "scope")
                    .font(.system(size: MenuStyle.huntIconSize, weight: .bold))
                Text(save.totalRuns == 0 ? "ERSTE JAGD" : "JAGD")
                    .font(.system(size: MenuStyle.huntTextSize, weight: .black, design: .rounded))
                    .kerning(MenuStyle.huntKern)
            }
            .foregroundStyle(Color(hex: MenuPalette.huntInk))
            .frame(maxWidth: .infinity)
            .frame(height: compact ? MenuStyle.compactHuntHeight : MenuStyle.huntHeight)
            .background {
                let shape = RoundedRectangle(cornerRadius: MenuStyle.huntCornerRadius, style: .continuous)
                shape
                    .fill(LinearGradient(
                        colors: [Color(hex: MenuPalette.huntTop), Color(hex: MenuPalette.huntMid),
                                 Color(hex: MenuPalette.huntBottom)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .overlay(
                        shape.strokeBorder(LinearGradient(colors: [.white.opacity(MenuStyle.huntEdgeTopAlpha),
                                                          .white.opacity(MenuStyle.huntEdgeBottomAlpha)],
                                                 startPoint: .top, endPoint: .bottom),
                                  lineWidth: MenuStyle.huntEdgeWidth)
                    )
                    .shadow(color: Color(hex: MenuPalette.huntGlow)
                        .opacity(huntGlow ? MenuStyle.huntGlowMaxAlpha : MenuStyle.huntGlowMinAlpha),
                        radius: MenuStyle.huntGlowRadius)
            }
        }
        .buttonStyle(PressScale())
        .disabled(boosts.busy)
        .accessibilityLabel(save.totalRuns == 0 ? "Erste Jagd starten" : "Jagd starten")
        .onAppear {
            guard !reduceMotion else { huntGlow = true; return }
            withAnimation(.easeInOut(duration: MenuStyle.huntPulseSec).repeatForever(autoreverses: true)) {
                huntGlow = true
            }
        }
    }

    /// WorldInfoScene.ts `offerBoostedRun`: Bonusknopf nur mit Bestand oder
    /// offenem Start dieser Welt; darunter Hinweis und Status.
    @ViewBuilder
    private var boostSection: some View {
        let label = boosts.offerLabel(worldId: world.id)
        let status = boosts.status ?? account.boostNotice.map { AccountStatus(text: $0, tone: .hint) }
        if label != nil || status != nil {
            VStack(spacing: MenuStyle.lineSpacing) {
                if let label {
                    AccentButton(title: label, icon: "bolt.fill", accent: Color(hex: PaletteHex.gold),
                                 tint: style.deep.bottom, enabled: !boosts.busy, wide: true) {
                        account.boostNotice = nil
                        model.startBoostedRun(worldId: world.id)
                    }
                    .accessibilityIdentifier("boostedRunButton")
                    Text(BoostedRunText.hint)
                        .font(.system(size: MenuStyle.goalDetailSize, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        .multilineTextAlignment(.center)
                }
                if let status {
                    Text(status.text)
                        .font(.system(size: MenuStyle.goalDetailSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: status.tone == .warning ? PaletteHex.danger : PaletteHex.gold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("boostStatus")
                }
            }
            .transition(.opacity)
        }
    }

    private var secondaryRow: some View {
        HStack(spacing: MenuStyle.chipSpacing) {
            SecondaryButton(title: "Endlos", icon: "infinity", tint: style.deep.bottom) { open(.endless) }
            SecondaryButton(title: "Tageslauf", icon: "calendar", tint: style.deep.bottom) { open(.daily) }
            SecondaryButton(title: "Duell", icon: "person.2.fill", tint: style.deep.bottom) { open(.duel) }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            TabButton(title: "Talente", icon: "sparkles", badge: save.talentPoints, accent: accent) { open(.talents) }
            TabButton(title: "Shop", icon: "bag.fill", accent: accent) { open(.shop) }
            TabButton(title: "Sammlung", icon: "circle.grid.cross.fill", accent: accent) { open(.collection) }
            TabButton(title: "Erfolge", icon: "trophy.fill", accent: accent) { open(.achievements) }
            // Eigener Eintrag in der unteren Leiste wie im Web
            // (`MenuView.ts`, Reiter "Rangliste"): Die Liste umfasst Jagd,
            // Endlos und Duelle und gehoert damit keinem einzelnen Modus.
            TabButton(title: "Rangliste", icon: "list.number", accent: accent) { open(.leaderboard) }
            TabButton(title: "Optionen", icon: "gearshape.fill", accent: accent) { open(.settings) }
        }
        .frame(height: MenuStyle.tabBarHeight)
        .glassPanel(tint: style.deep.bottom)
    }
}

// MARK: Bausteine

/// Auch die Profilseite zeigt ihn.
struct LevelRing: View {
    let level: Int
    let ratio: Double
    let accent: Color

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(MenuStyle.trackAlpha), lineWidth: MenuStyle.levelRingWidth)
            Circle()
                .trim(from: 0, to: ratio)
                .stroke(accent, style: StrokeStyle(lineWidth: MenuStyle.levelRingWidth, lineCap: .round))
                .rotationEffect(.degrees(MenuStyle.ringStartDegrees))
                .shadow(color: accent.opacity(MenuStyle.accentGlowAlpha), radius: MenuStyle.smallGlowRadius)
            Text("\(level)")
                .font(.system(size: MenuStyle.profileNameSize, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .minimumScaleFactor(MenuStyle.ringTextMinScale)
        }
        .frame(width: MenuStyle.levelRingSize, height: MenuStyle.levelRingSize)
    }
}

private struct ArrowButton: View {
    let systemName: String
    let enabled: Bool
    let tint: UInt32
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: MenuStyle.arrowIconSize, weight: .bold))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .frame(width: MenuStyle.arrowSize, height: MenuStyle.arrowSize)
                .glassPanel(tint: tint, cornerRadius: MenuStyle.arrowSize / 2)
        }
        .buttonStyle(PressScale())
        .opacity(enabled ? 1 : MenuStyle.disabledAlpha)
        .disabled(!enabled)
    }
}

/// Seitenpunkte aller Welten: freigeschaltete hell, gesperrte schwach - so
/// sieht man, wie viel noch kommt.
private struct PageDots: View {
    let selected: String
    let level: Int
    let accent: Color

    var body: some View {
        HStack(spacing: MenuStyle.pageDotSpacing) {
            ForEach(Worlds.all, id: \.id) { world in
                let isSelected = world.id == selected
                let open = world.unlockLevel <= level
                Capsule()
                    .fill(isSelected ? accent : .white.opacity(open ? MenuStyle.unlockedDotAlpha : MenuStyle.lockedDotAlpha))
                    .frame(width: isSelected ? MenuStyle.pageDotSelectedWidth : MenuStyle.pageDotSize,
                           height: MenuStyle.pageDotSize)
                    .shadow(color: isSelected ? accent.opacity(MenuStyle.accentGlowAlpha) : .clear, radius: MenuStyle.smallGlowRadius)
            }
        }
        .animation(.spring(duration: MenuStyle.worldChangeSec), value: selected)
    }
}

private struct SecondaryButton: View {
    let title: String
    let icon: String
    let tint: UInt32
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: MenuStyle.chipStackSpacing) {
                Image(systemName: icon)
                    .font(.system(size: MenuStyle.secondaryIconSize, weight: .bold))
                Text(title)
                    .font(.system(size: MenuStyle.secondaryTextSize, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            .foregroundStyle(Color(hex: PaletteHex.ink))
            .frame(maxWidth: .infinity, minHeight: MenuStyle.secondaryHeight)
            .glassPanel(tint: tint, cornerRadius: MenuStyle.secondaryCornerRadius)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(title)
    }
}

private struct TabButton: View {
    let title: String
    let icon: String
    var badge = 0
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: MenuStyle.lineSpacing) {
                Image(systemName: icon)
                    .font(.system(size: MenuStyle.tabIconSize, weight: .semibold))
                    // Feste Hoehe: SF Symbols sind unterschiedlich hoch, sonst
                    // stehen die Beschriftungen nicht auf einer Linie.
                    .frame(height: MenuStyle.tabIconBox)
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text("\(badge)")
                                .font(.system(size: MenuStyle.badgeTextSize, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(hex: MenuPalette.huntInk))
                                .frame(minWidth: MenuStyle.badgeSize, minHeight: MenuStyle.badgeSize)
                                .background(Circle().fill(Color(hex: MenuPalette.huntMid)))
                                .offset(x: MenuStyle.badgeSize * MenuStyle.badgeOffsetX, y: -MenuStyle.badgeSize * MenuStyle.badgeOffsetY)
                        }
                    }
                Text(title)
                    .font(.system(size: MenuStyle.tabTextSize, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            .foregroundStyle(Color(hex: PaletteHex.ink))
            .frame(maxWidth: .infinity, minHeight: max(MenuStyle.minTouchTarget, MenuStyle.tabBarHeight))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(badge > 0 ? "\(title), \(badge) verf\u{00FC}gbar" : title)
    }
}

/// Die SpriteKit-Kulisse als eigene View. Sie haengt nur an Stage, Welt und
/// Schiff - nicht am Kontomodell. Wird `SpriteView` bei jeder Neuzeichnung
/// des Menues mit ausgewertet (etwa bei jedem Sync-Statuswechsel oder
/// Tastendruck im Konto-Bildschirm), blendet SwiftUI die Szene sichtbar ab
/// und wieder auf.
struct MenuStageLayer: View {
    @ObservedObject var stage: MenuStage
    let worldId: String
    let look: ShipLook

    var body: some View {
        let style = WorldStyle.of(worldId)
        GeometryReader { geo in
            ZStack {
                Color(hex: style.deep.bottom)
                if let scene = stage.scene {
                    SpriteView(
                        scene: scene,
                        preferredFramesPerSecond: MenuSceneStyle.preferredFramesPerSecond,
                        options: [.ignoresSiblingOrder]
                    )
                }
            }
            .onAppear {
                stage.makeScene(viewSize: geo.size, world: style, look: look)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
