import Combine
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

    func makeScene(viewSize: CGSize, world: ArenaStyle, look: ShipLook) {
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

    /// Schiff tauschen, ohne die Kulisse neu einzublenden (Anprobe im Shop).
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
/// `src/ui/MenuView.ts`: Profil, Arena mit Stufenwahl, Planet und Schiff,
/// naechstes Ziel, Jagd. Sync und Online-Teile des Webs fehlen bewusst. Die untere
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
    @EnvironmentObject private var push: DuelPushModel
    @StateObject private var stage = MenuStage()
    /// Login-Bonus (MenuScene.ts `showLoginBonusPopup`).
    @StateObject private var bonusFeedback = FeedbackModel()
    /// Im Menue gewaehlte Stufe; `nil`, solange der Spieler nichts gewaehlt hat.
    @State private var selectedStage: Int?
    @State private var huntGlow = false
    @State private var page: MenuPage?
    /// Laeuft gerade die stille Admin-Pruefung nach der Versions-Geste?
    @State private var adminCheckRunning = false
    /// Zuletzt gemeldeter Tag. Nur dazu da, dass SwiftUI das Menue nach
    /// Mitternacht neu zeichnet - sonst zeigte ein offen gelassenes Menue bis
    /// zum naechsten Antippen die Regel und die Auftraege von gestern.
    @State private var shownDayKey: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var save: SaveData { model.save }
    /// Immer frisch aus der Uhr; das Lesen von `shownDayKey` meldet SwiftUI
    /// nur die Abhaengigkeit an. Wuerde der Schluessel selbst gespeichert,
    /// bliebe er stehen, falls einmal keine Meldung kommt.
    private var todayKey: String {
        _ = shownDayKey
        return model.challenge.dailyKeyForToday()
    }
    private var highestStage: Int { ArenaStage.highestUnlocked(level: save.level) }

    /// Zuletzt gespielte Stufe vorauswaehlen - `save.lastWorldId` haelt seit
    /// dem Arena-Umbau die Stufe als Welt-ID, damit Spielstand und Server
    /// unveraendert bleiben. Gesperrte Stufen nie: Sank das Level (etwa
    /// durch eine Migration), faellt die Wahl auf die hoechste offene.
    private var currentStage: Int {
        min(selectedStage ?? ArenaStage.stage(of: save.lastWorldId), highestStage)
    }

    /// Welt hinter der Stufe - sie traegt Regeln und Server-Kennung der Runde.
    private var world: WorldDef { ArenaStage.world(currentStage) }

    /// Das Menue zeigt eine feste Arena statt wechselnder Planeten.
    private var style: ArenaStyle { .arena }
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
            if push.showOptInCard, page == nil {
                DuelOptInCard(accent: accent, tint: style.deep.bottom, busy: push.busy) { yes in
                    Task { await push.answerPrompt(yes) }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: PageStyle.pageFadeSec), value: page)
        .animation(.easeInOut(duration: PageStyle.pageFadeSec), value: push.showOptInCard)
        // Nach der Namenswahl bzw. beim ersten Start nach dem Update steht
        // hier zum ersten Mal ein Konto mit Profil - dann einmal fragen.
        .task { await push.refresh(accountId: ProgressOutbox.shared.activeAccountId) }
        // "Annehmen" bzw. Antippen einer Duell-Einladung: direkt in den Kampf.
        .onChange(of: push.pendingAccept, initial: true) { _, pending in
            guard pending != nil, let id = push.takePendingAccept() else { return }
            model.acceptPushInvitation(id)
        }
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
        // Steht das Menue schon, wenn eine Seite angefordert wird (Antippen
        // der Tageslauf-Erinnerung), kommt kein neues `onAppear`.
        .onChange(of: model.pendingPage) { _, pending in
            guard let pending else { return }
            model.pendingPage = nil
            page = pending
        }
        .sensoryFeedback(.selection, trigger: world.id) { _, _ in save.hapticsEnabled }
        // Tageswechsel im offenen Menue (iOS meldet ihn auf irgendeinem
        // Thread) und Rueckkehr aus dem Hintergrund, in dem die Mitternacht
        // verschlafen wurde - beide rechnen Regel und Auftraege neu.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            refreshDay()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshDay() }
        }
        .onChange(of: page) { _, newPage in
            stage.setHeroVisible(newPage?.showsHero ?? true)
            // Zurueck im Menue traegt das Schiff, was gekauft oder angezogen
            // wurde - nicht die letzte Anprobe.
            if newPage == nil { stage.setLook(ShipLook.of(save: save)) }
        }
    }

    private func refreshDay() {
        shownDayKey = model.challenge.dailyKeyForToday()
    }

    // MARK: Unterseiten

    private func open(_ target: MenuPage) {
        page = target
    }

    /// Die Versions-Geste oeffnet den Wartungsbereich nur, wenn der Server das
    /// Konto als Admin bestaetigt (`get_admin_dashboard` prueft
    /// `profiles.is_admin`). Fuer alle anderen passiert nichts - keine Seite,
    /// kein "kein Zugriff", nichts, was verraet, dass es dort etwas gibt.
    /// Schuetzen tut weiter der Server; das hier verbirgt nur den Eingang.
    private func openAdminIfGranted() async {
        guard !adminCheckRunning, let service = account.makeAdminService() else { return }
        adminCheckRunning = true
        defer { adminCheckRunning = false }
        guard case .success = await service.dashboard() else { return }
        // Wer inzwischen die Optionen verlassen hat, wird nicht umgeleitet.
        if page == .settings { open(.admin) }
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
            ShopPage(accent: accent, tint: tint, compact: compact, stage: stage, onBack: closePage)
        case .collection:
            CollectionPage(accent: accent, tint: tint, onBack: closePage)
        case .achievements:
            AchievementsPage(accent: accent, tint: tint, onBack: closePage)
        case .leaderboard:
            LeaderboardPage(accent: accent, tint: tint, onBack: closePage)
        case .settings:
            SettingsPage(accent: accent, tint: tint, onBack: closePage, onOpenProfile: { open(.profile) },
                         onOpenRewardCode: { open(.rewardCode) }, onOpenAdmin: { Task { await openAdminIfGranted() } })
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
        MenuStageLayer(stage: stage, look: ShipLook.of(save: save))
    }

    // MARK: Aufbau

    private func content(compact: Bool) -> some View {
        VStack(spacing: compact ? MenuStyle.compactSectionSpacing : MenuStyle.sectionSpacing) {
            header
            wordmark(compact: compact)
            hero
            worldInfo(compact: compact)
            dailyMissionsCard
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

    // MARK: Arena mit Stufenwahl

    /// Wechselt die Stufe, nie ueber die hoechste freigeschaltete hinaus. Die
    /// Kulisse bleibt stehen - die Arena ist dieselbe, nur die Stufe waechst.
    private func step(_ direction: Int) {
        let target = currentStage + direction
        guard target >= 1, target <= highestStage else { return }
        selectedStage = target
    }

    /// Freier Bereich fuer Planet und Schiff - gezeichnet wird in der Szene.
    private var hero: some View {
        Color.clear
            .frame(maxWidth: .infinity, minHeight: MenuStyle.minHeroHeight, maxHeight: .infinity)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage.layoutHero($0) }
    }

    private func worldInfo(compact: Bool) -> some View {
        let nextLocked = ArenaStage.nextLocked(level: save.level)
        let atTop = currentStage >= highestStage
        return VStack(spacing: MenuStyle.chipStackSpacing) {
            Text("ARENA")
                .font(.system(size: MenuStyle.eyebrowSize, weight: .bold, design: .rounded))
                .kerning(MenuStyle.eyebrowKern)
                .foregroundStyle(accent)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: MenuStyle.innerSpacing) {
                ArrowButton(systemName: "minus", enabled: currentStage > 1, tint: style.deep.bottom) { step(-1) }
                    .accessibilityLabel("Stufe senken")
                    .accessibilityIdentifier("stageDown")
                Text(ArenaStage.label(currentStage))
                    .font(.system(size: compact ? MenuStyle.compactWorldNameSize : MenuStyle.worldNameSize,
                                  weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .shadow(color: accent.opacity(MenuStyle.worldNameGlowAlpha), radius: MenuStyle.worldNameGlowRadius)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(ArenaStage.name(currentStage)), \(worldSubtitle)")
                .accessibilityIdentifier("stageLabel")
                ArrowButton(systemName: "plus", enabled: !atTop, tint: style.deep.bottom) { step(1) }
                    .accessibilityLabel(atTop && nextLocked != nil ? "Stufe erh\u{00F6}hen, gesperrt" : "Stufe erh\u{00F6}hen")
                    .accessibilityIdentifier("stageUp")
            }
            Text(worldSubtitle)
                .font(.system(size: MenuStyle.worldDetailSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                .multilineTextAlignment(.center)
                .lineLimit(MenuStyle.worldDetailLines)
                .minimumScaleFactor(MenuStyle.minTextScale)
                .accessibilityIdentifier("stageSubtitle")
            todayRuleLine
            // Nur am oberen Ende sichtbar: Dort fragt der Spieler, warum es
            // nicht weitergeht.
            if atTop, let nextLocked {
                HStack(spacing: MenuStyle.lineSpacing) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: MenuStyle.lockIconSize, weight: .bold))
                    Text("\(ArenaStage.name(nextLocked)) ab Level \(ArenaStage.unlockLevel(nextLocked))")
                        .font(.system(size: MenuStyle.worldDetailSize, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stageLockHint")
            }
        }
        .animation(.easeOut(duration: MenuStyle.worldChangeSec), value: currentStage)
    }

    /// Bonus und Hindernis der gewaehlten Stufe. Die Eigenheit steht seit
    /// Schritt 2 des Arena-Umbaus nicht mehr hier, sondern als Tagesregel
    /// darunter - sie gilt fuer jede Stufe gleich.
    private var worldSubtitle: String {
        let (scoreBonus, xpBonus) = WorldText.bonusPercent(world)
        let bonus = scoreBonus == 0 && xpBonus == 0
            ? "Basisbeute" : "Punkte +\(scoreBonus) % \u{00B7} XP +\(xpBonus) %"
        return [bonus, WorldText.obstacle(world.obstacleMode)].joined(separator: " \u{00B7} ")
    }

    /// Regel des Tages - derselbe Tagesschluessel wie Tageslauf und Jagd
    /// (`AppModel.startRun`), damit Anzeige und Runde uebereinstimmen.
    private var todayRule: WorldModifier {
        ArenaRule.daily(dayKey: todayKey)
    }

    private var todayRuleLine: some View {
        VStack(spacing: MenuStyle.tightSpacing) {
            Text(RuleText.today(todayRule))
                .font(.system(size: MenuStyle.eyebrowSize, weight: .bold, design: .rounded))
                .kerning(MenuStyle.eyebrowKern)
                .foregroundStyle(accent)
            Text(RuleText.detail(todayRule))
                .font(.system(size: MenuStyle.worldDetailSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                .multilineTextAlignment(.center)
                .lineLimit(MenuStyle.worldDetailLines)
                .minimumScaleFactor(MenuStyle.minTextScale)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("todayRule")
    }

    // MARK: Tagesauftraege

    /// Die drei Auftraege des Tages fuer die gewaehlte Stufe - das
    /// Punkteziel waechst mit ihr. Ersetzt die Karte "Naechstes Ziel": Die
    /// Tagesauftraege sind das naechste Ziel, und der Platz im Menue reicht
    /// nicht fuer beide.
    private var dailyMissionsCard: some View {
        let dayKey = DebugMissionDay.key(today: todayKey)
        let rows = DailyMissionSystem.status(dayKey: dayKey, worldId: world.id, unlocked: save.unlockedAchievements)
        let streak = DailyMissionSystem.currentStreak(dayKey: dayKey, unlocked: save.unlockedAchievements)
        let allDone = rows.allSatisfy(\.done)
        let allCoins = DailyMissions.allCoins(
            streak: DailyMissionSystem.streakBefore(dayKey: dayKey, unlocked: save.unlockedAchievements))
        return VStack(alignment: .leading, spacing: MenuStyle.missionRowSpacing) {
            HStack(spacing: MenuStyle.innerSpacing) {
                Text(DailyMissionText.heading)
                    .font(.system(size: MenuStyle.eyebrowSize, weight: .bold, design: .rounded))
                    .kerning(MenuStyle.eyebrowKern)
                    .foregroundStyle(accent)
                Spacer(minLength: 0)
                Text(DailyMissionText.footer(allDone: allDone, allCoins: allCoins, streak: streak))
                    .font(.system(size: MenuStyle.missionCoinSize, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: MenuPalette.coin))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
                    .accessibilityIdentifier("dailyMissionsStreak")
            }
            ForEach(rows, id: \.id) { row in
                HStack(spacing: MenuStyle.innerSpacing) {
                    Image(systemName: row.done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: MenuStyle.missionCheckSize, weight: .semibold))
                        .foregroundStyle(row.done ? Color(hex: PaletteHex.success)
                                                  : Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    Text(row.text)
                        .font(.system(size: MenuStyle.missionTextSize, weight: row.done ? .regular : .semibold,
                                      design: .rounded))
                        .foregroundStyle(Color(hex: row.done ? PaletteHex.inkDim : PaletteHex.ink))
                        .strikethrough(row.done)
                        .lineLimit(1)
                        .minimumScaleFactor(MenuStyle.minTextScale)
                    Spacer(minLength: 0)
                    Text("+\(DailyMissions.missionCoins)")
                        .font(.system(size: MenuStyle.missionCoinSize, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(hex: MenuPalette.coin).opacity(row.done ? MenuStyle.dimTextAlpha : 1))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.text) \(row.done ? "Erledigt" : "Offen")")
                .accessibilityIdentifier("dailyMission\(row.slot)")
            }
        }
        .padding(MenuStyle.goalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(tint: style.deep.bottom)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dailyMissions")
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

/// Die SpriteKit-Kulisse als eigene View - ueberall die Arena. Sie haengt
/// nur an Stage und Schiff - nicht am Kontomodell. Wird `SpriteView` bei jeder Neuzeichnung
/// des Menues mit ausgewertet (etwa bei jedem Sync-Statuswechsel oder
/// Tastendruck im Konto-Bildschirm), blendet SwiftUI die Szene sichtbar ab
/// und wieder auf.
struct MenuStageLayer: View {
    @ObservedObject var stage: MenuStage
    let look: ShipLook

    var body: some View {
        let style = ArenaStyle.arena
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
