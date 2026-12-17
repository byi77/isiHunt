import IsiHuntCore
import SwiftUI

/// Online-Duell ausserhalb der Runde nach dem Vorbild `OnlineDuelScene.ts`:
/// Bereitschaftslobby mit Einladung, Raumlobby fuer zwei bis vier Spieler,
/// Talentphase, Warten auf die Ergebnisse, Ergebnis, Rematch.
///
/// Ein Bildschirm, der der Phase der Session folgt - wie im Web eine Scene,
/// die ihre Teile je Phase neu aufbaut. Regeln und Texte liegen im Core
/// (`OnlineDuelSession`, `DuelNotice`, `OnlineDuelText`); hier bleibt die
/// Darstellung.
///
/// Abweichungen vom Web:
/// - Kein "Gegen Bot" in der Lobby: Den Bot bietet die Duellseite davor
///   schon an, eine zweite Stelle waere doppelt.
/// - REMATCH fragt sofort an, ohne vorgeschaltete Talentvergabe: Die
///   Session fuehrt nach dem Rematch zurueck in die Raumlobby, und die
///   naechste Talentphase schlaegt den bisherigen Build ohnehin vor
///   (`OnlineDuelSession.requestRematch`). Zweimal hintereinander verteilen
///   brachte nichts.
/// - Die Raumlobby zeigt eingeladene Plaetze als "Eingeladen ..." - die
///   Lobbyansicht des Servers (`get_duel_lobby_state`) kennt sie, das Web
///   nennt sie nur in der Statuszeile.
struct OnlineDuelView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var duel: OnlineDuelModel
    @EnvironmentObject private var push: DuelPushModel
    @StateObject private var stage = MenuStage()
    /// Feld "Spielername" der gezielten Einladung.
    @State private var targetName = ""
    /// Web `hasSuggestion`: Beim Oeffnen der Talentphase stand schon ein
    /// Build (Rematch) - der Knopf heisst dann "Vorschlag uebernehmen".
    @State private var draftHadSuggestion = false

    private var snapshot: DuelSessionSnapshot { duel.snapshot }
    private var session: OnlineDuelSession? { duel.session }
    private var world: WorldDef {
        Worlds.get(snapshot.worldId.isEmpty ? model.save.lastWorldId : snapshot.worldId)
    }

    private var style: ArenaStyle { .arena }
    private var accent: Color { Color(hex: style.deep.auroraA) }
    private var tint: UInt32 { style.deep.bottom }
    /// Waehrend des Verlassens und eines laufenden Aufrufs nichts anstossen.
    private var locked: Bool { duel.leaving || snapshot.isBusy }

    var body: some View {
        ZStack {
            if snapshot.phase == .finished {
                OnlineDuelResultView(snapshot: snapshot, world: world, leaving: duel.leaving,
                                     onRematch: rematch, onLeave: leave)
                    .transition(.opacity)
            } else if snapshot.phase == .awaitingOpponent {
                pushWaitingPage
                    .transition(.opacity)
            } else {
                page
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: PageStyle.pageFadeSec), value: snapshot.phase)
        .onChange(of: snapshot.phase, initial: true) { _, phase in
            guard phase == .talentDraft else { return }
            draftHadSuggestion = TalentAllocationSystem.talentPointsSpent(snapshot.talentDraft) > 0
        }
        // "Annehmen" in einer Mitteilung, waehrend diese Seite schon steht.
        .onChange(of: push.pendingAccept, initial: true) { _, pending in
            guard pending != nil, snapshot.phase == .browsing, let id = push.takePendingAccept() else { return }
            Task { await session?.acceptInvitation(id: id) }
        }
    }

    // MARK: Seite

    private var page: some View {
        ZStack {
            MenuStageLayer(stage: stage, look: ShipLook.neutral())
            Color(hex: MenuPalette.shadow).opacity(PageStyle.listDimAlpha)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            PageScaffold(title: title, tint: tint, accent: accent, onBack: leave) {
                EmptyView()
            } content: {
                VStack(spacing: PageStyle.listSpacing) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: PageStyle.listSpacing) {
                            intro
                            phaseCards
                        }
                        .padding(.bottom, PageStyle.listBottomInset)
                    }
                    .scrollIndicators(.hidden)
                    bottomActions
                        .padding(.bottom, MenuStyle.bottomPadding)
                }
            }
            if snapshot.phase == .browsing, let invitation = snapshot.incomingInvitation {
                invitationPrompt(invitation)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: PageStyle.pageFadeSec), value: snapshot.incomingInvitation)
        .onAppear { stage.setHeroVisible(false) }
    }

    private var title: String {
        switch snapshot.phase {
        case .idle, .browsing, .awaitingResults, .finished: OnlineDuelText.lobbyTitle
        case .awaitingOpponent: DuelPushText.waitingTitle
        case .roomLobby, .talentDraft, .running: OnlineDuelText.roomTitle
        case .rematchWaiting: OnlineDuelText.rematchTitle
        }
    }

    /// Unterzeile und Statuszeile - die Zeilen unter der Ueberschrift im Web.
    private var intro: some View {
        VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if snapshot.isHost, !snapshot.roomCode.isEmpty, snapshot.phase == .roomLobby {
                Text(OnlineDuelText.roomInfo(code: snapshot.roomCode))
                    .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let roomRule {
                EyebrowText(RuleText.round(roomRule), color: accent)
                    .accessibilityIdentifier("duelRule")
            }
            statusLine
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(tint: tint)
    }

    /// Regel der naechsten Runde, sobald der Raum seinen Seed kennt. Alle
    /// Teilnehmer lesen denselben Seed vom Server, also dieselbe Regel. Beim
    /// Warten auf die Revanche fehlt die Zeile: Der neue Seed steht dann noch
    /// nicht fest, und die alte Regel waere falsch.
    private var roomRule: WorldModifier? {
        guard !snapshot.roomCode.isEmpty, snapshot.phase == .roomLobby || snapshot.phase == .talentDraft,
            let state = model.challenge.getState(), state.kind == .duelOnline
        else { return nil }
        return ArenaRule.duel(seed: state.seed)
    }

        private var subtitle: String? {
        switch snapshot.phase {
        case .idle, .browsing: OnlineDuelText.lobbySubtitle
        case .roomLobby: snapshot.isHost ? OnlineDuelText.hostSubtitle : OnlineDuelText.guestSubtitle
        case .talentDraft: draftHadSuggestion ? OnlineDuelText.draftSuggestion : OnlineDuelText.draftIntro
        case .running, .awaitingOpponent: nil
        case .awaitingResults: OnlineDuelText.waitingSubtitle
        case .rematchWaiting: OnlineDuelText.rematchSubtitle(code: snapshot.roomCode)
        case .finished: nil
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        let text = duel.unavailable ?? snapshot.notice.text
        if !text.isEmpty {
            let isError = duel.unavailable != nil || snapshot.notice.isError
            Label(text, systemImage: isError ? "exclamationmark.triangle.fill" : (snapshot.isBusy ? "hourglass" : "info.circle"))
                .font(.system(size: OnlineDuelStyle.statusTextSize, weight: .medium, design: .rounded))
                .foregroundStyle(isError ? Color(hex: PaletteHex.danger) : Color(hex: PaletteHex.inkDim))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    @ViewBuilder
    private var phaseCards: some View {
        switch snapshot.phase {
        case .idle, .awaitingOpponent:
            EmptyView()
        case .browsing:
            if session?.supportsPushInvitations == true {
                challengeCard
                playersCard(heading: DuelPushText.waitingRoomHeading, empty: OnlineDuelText.nobodyReady,
                            limit: OnlineDuelConfig.visibleLobbyPlayers)
            } else {
                playersCard(heading: OnlineDuelText.readyPlayersHeading, empty: OnlineDuelText.nobodyReady,
                            limit: OnlineDuelConfig.visibleLobbyPlayers)
            }
        case .roomLobby:
            slotsCard
            if snapshot.isHost {
                playersCard(heading: OnlineDuelText.inviteMoreHeading, empty: OnlineDuelText.nobodyElseReady,
                            limit: OnlineDuelConfig.visibleRoomInvitePlayers)
            }
        case .talentDraft:
            draftCard
        case .running:
            HStack(spacing: MenuStyle.chipSpacing) {
                ProgressView().tint(accent)
                Text(DuelNotice.startingDuel.text)
                    .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
            }
            .frame(maxWidth: .infinity)
            .glassCard(tint: tint)
        case .awaitingResults:
            waitingCard
        case .rematchWaiting, .finished:
            EmptyView()
        }
    }

    // MARK: Herausfordern (Phase 2.79)

    /// Zufallsgegner aus der Duell-Liste oder gezielt per Name. Wer per Name
    /// in der Lobby steht, bekommt die gewohnte Einladung, sonst eine
    /// Mitteilung (`OnlineDuelSession.invitePlayer(named:)`).
    private var challengeCard: some View {
        let name = PlayerName.sanitize(targetName)
        return VStack(alignment: .leading, spacing: OnlineDuelStyle.playerRowSpacing) {
            EyebrowText(DuelPushText.challengeHeading, color: accent)
                .accessibilityAddTraits(.isHeader)
            Text(DuelPushText.randomDetail)
                .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim))
                .fixedSize(horizontal: false, vertical: true)
            AccentButton(title: DuelPushText.randomOpponent, icon: "dice.fill", accent: Color(hex: PaletteHex.gold),
                         tint: tint, enabled: !locked, wide: true) {
                Task { await session?.inviteRandomOpponent() }
            }
            .accessibilityIdentifier("duelRandomOpponent")
            HStack(spacing: MenuStyle.chipSpacing) {
                TextField("", text: $targetName,
                          prompt: Text(DuelPushText.nameField).foregroundStyle(Color(hex: PaletteHex.inkDim)
                              .opacity(AccountStyle.placeholderAlpha)))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.send)
                    .onSubmit { invite(name) }
                    .disabled(locked)
                    .font(.system(size: PageStyle.dialogFieldTextSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .tint(accent)
                    .padding(.horizontal, MenuStyle.innerSpacing)
                    .frame(height: PageStyle.dialogFieldHeight)
                    .glassPanel(tint: tint, cornerRadius: AccountStyle.fieldCornerRadius)
                    .accessibilityLabel(DuelPushText.nameField)
                    .accessibilityIdentifier("duelTargetName")
                AccentButton(title: DuelPushText.inviteByName, icon: "paperplane.fill", accent: accent, tint: tint,
                             enabled: !locked && !name.isEmpty) {
                    invite(name)
                }
                .accessibilityIdentifier("duelInviteByName")
            }
        }
        .glassCard(tint: tint)
    }

    private func invite(_ name: String) {
        guard !name.isEmpty, !locked else { return }
        Task { await session?.invitePlayer(named: name) }
    }

    // MARK: Warten auf den Eingeladenen

    /// Ohne Zurueck und ohne Abbrechen: Die Einladung laeuft ihre Frist zu
    /// Ende (Vorgabe des Nutzers). Der Countdown rechnet mit der Serveruhr
    /// (`DuelPushWait.remainingSeconds`), nicht mit der des Geraets.
    private var pushWaitingPage: some View {
        ZStack {
            MenuStageLayer(stage: stage, look: ShipLook.neutral())
            Color(hex: MenuPalette.shadow).opacity(PageStyle.dialogBackdropAlpha)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(spacing: PageStyle.dialogSpacing) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: OnlineDuelStyle.invitationIconSize, weight: .semibold))
                    .foregroundStyle(Color(hex: PaletteHex.gold))
                EyebrowText(DuelPushText.waitingTitle, color: accent)
                    .accessibilityAddTraits(.isHeader)
                if let wait = snapshot.pushWait {
                    Text(DuelPushText.waitingFor(wait.inviteeName))
                        .font(.system(size: PageStyle.dialogTitleSize, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("duelPushWaitingFor")
                    TimelineView(.periodic(from: .now, by: ModeStyle.draftTickSec)) { context in
                        let msPerSecond = 1000.0
                        Text(DuelPushText.countdown(
                            seconds: wait.remainingSeconds(localNowMs: context.date.timeIntervalSince1970 * msPerSecond)))
                            .font(.system(size: OnlineDuelStyle.pushCountdownSize, weight: .heavy, design: .rounded)
                                .monospacedDigit())
                            .foregroundStyle(Color(hex: PaletteHex.gold))
                            .accessibilityIdentifier("duelPushCountdown")
                    }
                    if wait.isRandom {
                        Text(DuelPushText.attempt(wait.attempt))
                            .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    }
                } else {
                    ProgressView().tint(accent)
                    Text(DuelPushText.searching)
                        .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                        .accessibilityIdentifier("duelPushSearching")
                }
                Text(DuelPushText.noCancel)
                    .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("duelPushNoCancel")
            }
            .padding(PageStyle.dialogPadding)
            .frame(maxWidth: OnlineDuelStyle.invitationMaxWidth)
            .glassPanel(tint: tint)
            .padding(.horizontal, MenuStyle.horizontalPadding)
            .accessibilityElement(children: .contain)
        }
        .onAppear { stage.setHeroVisible(false) }
    }

    // MARK: Spielerlisten

    /// `renderDuelLobbyPlayers` / `renderRoomInvitePlayers`.
    private func playersCard(heading: String, empty: String, limit: Int) -> some View {
        let players = Array(snapshot.availablePlayers.prefix(limit))
        return VStack(alignment: .leading, spacing: OnlineDuelStyle.playerRowSpacing) {
            EyebrowText(heading, color: accent)
                .accessibilityAddTraits(.isHeader)
            if players.isEmpty {
                Text(empty)
                    .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, MenuStyle.lineSpacing)
            }
            ForEach(players) { player in
                HStack(spacing: MenuStyle.chipSpacing) {
                    VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                        Text(player.playerName)
                            .font(.system(size: OnlineDuelStyle.playerNameSize, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: PaletteHex.ink))
                            .lineLimit(1)
                            .minimumScaleFactor(MenuStyle.minTextScale)
                        Text(OnlineDuelText.readyBadge)
                            .font(.system(size: OnlineDuelStyle.playerBadgeSize, weight: .heavy, design: .rounded))
                            .kerning(OnlineDuelStyle.playerBadgeKern)
                            .foregroundStyle(Color(hex: PaletteHex.gold))
                    }
                    Spacer(minLength: 0)
                    AccentButton(title: OnlineDuelText.invite, icon: "paperplane.fill", accent: accent, tint: tint,
                                 enabled: !locked) {
                        let name = player.playerName
                        Task { await session?.invite(playerName: name) }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .glassCard(tint: tint)
    }

    /// `renderRoomLobby`: vier feste Plaetze, der eigene mit "(Du)".
    private var slotsCard: some View {
        VStack(alignment: .leading, spacing: OnlineDuelStyle.slotRowSpacing) {
            EyebrowText(OnlineDuelText.connectedHeading(count: snapshot.playerCount, max: snapshot.maxPlayers),
                        color: accent)
                .accessibilityAddTraits(.isHeader)
            ForEach(0..<snapshot.maxPlayers, id: \.self) { index in
                slotRow(index)
            }
        }
        .glassCard(tint: tint)
    }

    private func slotRow(_ index: Int) -> some View {
        let name = snapshot.playerNames.indices.contains(index) ? snapshot.playerNames[index] : nil
        let slot = snapshot.slots.first { $0.index == index }
        let invited = name == nil && slot?.state == .invited
        let shown = name ?? (invited ? OnlineDuelText.invitedSlot : OnlineDuelText.waitingSlot)
        let occupied = name != nil
        return HStack(spacing: MenuStyle.chipSpacing) {
            Image(systemName: occupied ? "person.fill" : (invited ? "clock.fill" : "circle.dashed"))
                .font(.system(size: OnlineDuelStyle.slotIconSize, weight: .semibold))
                .foregroundStyle(occupied ? accent : Color(hex: PaletteHex.inkDim))
                .frame(width: OnlineDuelStyle.placeWidth)
            Text(OnlineDuelText.slotLine(index: index, name: shown, isLocal: index == snapshot.localPlayerIndex))
                .font(.system(size: OnlineDuelStyle.slotTextSize, weight: occupied ? .semibold : .regular,
                              design: .rounded))
                .foregroundStyle(Color(hex: occupied ? PaletteHex.ink : PaletteHex.inkDim))
                .opacity(occupied ? 1 : OnlineDuelStyle.freeSlotAlpha)
                .lineLimit(1)
                .minimumScaleFactor(MenuStyle.minTextScale)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Talentphase (`buildOnlineTalentDraft`)

    private var draftCard: some View {
        let spent = TalentAllocationSystem.talentPointsSpent(snapshot.talentDraft)
        return VStack(alignment: .leading, spacing: ModeStyle.draftRowSpacing) {
            EyebrowText(OnlineDuelText.draftBudget(spent: spent), color: Color(hex: PaletteHex.gold))
            ForEach(Talents.all, id: \.id) { talent in
                DuelDraftRow(talent: talent, ranks: snapshot.talentDraft, spent: spent, editable: draftEditable,
                             accent: accent, tint: tint) { delta in
                    session?.changeTalentRank(talent.id, delta: delta)
                }
            }
        }
    }

    private var draftEditable: Bool {
        snapshot.phase == .talentDraft && !snapshot.talentDraftConfirmed && !duel.leaving
    }

    @ViewBuilder
    private var draftFooter: some View {
        if let deadline = snapshot.talentDraftDeadlineMs, !snapshot.talentDraftConfirmed {
            TimelineView(.periodic(from: .now, by: ModeStyle.draftTickSec)) { context in
                let msPerSecond = 1000.0
                Text(OnlineDuelText.draftCountdown(
                    remainingMs: deadline - context.date.timeIntervalSince1970 * msPerSecond))
                    .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.gold))
            }
        }
        AccentButton(
            title: snapshot.talentDraftConfirmed
                ? OnlineDuelText.draftConfirmed
                : (draftHadSuggestion ? OnlineDuelText.acceptSuggestion : OnlineDuelText.confirmDraft),
            icon: snapshot.talentDraftConfirmed ? "checkmark" : "play.fill", accent: accent, tint: tint,
            enabled: draftEditable, wide: true
        ) {
            Task { await session?.confirmTalentDraft() }
        }
    }

    // MARK: Warten (`buildResult`, unvollstaendig)

    private var waitingCard: some View {
        VStack(alignment: .leading, spacing: OnlineDuelStyle.slotRowSpacing) {
            HStack(spacing: MenuStyle.chipSpacing) {
                if !snapshot.resultsTimedOut {
                    ProgressView().tint(accent).scaleEffect(OnlineDuelStyle.waitingIndicatorScale)
                }
                EyebrowText(OnlineDuelText.waitingTitle, color: accent)
                    .accessibilityAddTraits(.isHeader)
            }
            ForEach(0..<snapshot.playerCount, id: \.self) { index in
                let done = snapshot.results.indices.contains(index) && snapshot.results[index] != nil
                // Auf Aussteiger wird nicht gewartet - sie duerfen nicht wie
                // "spielt noch" aussehen.
                let left = !done && snapshot.departedPlayers.contains(index)
                HStack(spacing: MenuStyle.chipSpacing) {
                    Image(systemName: done ? "checkmark.circle.fill" : left ? "xmark.circle" : "hourglass")
                        .font(.system(size: OnlineDuelStyle.slotIconSize, weight: .semibold))
                        .foregroundStyle(done ? Color(hex: PaletteHex.success) : Color(hex: PaletteHex.inkDim))
                        .frame(width: OnlineDuelStyle.placeWidth)
                    Text(OnlineDuelText.slotLine(index: index, name: snapshot.label(for: index),
                                                 isLocal: index == snapshot.localPlayerIndex))
                        .font(.system(size: OnlineDuelStyle.slotTextSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                        .lineLimit(1)
                        .minimumScaleFactor(MenuStyle.minTextScale)
                    Spacer(minLength: 0)
                    Text(done ? OnlineDuelText.finishedMark : left ? OnlineDuelText.leftMark : OnlineDuelText.playingMark)
                        .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .glassCard(tint: tint)
    }

    // MARK: Fusszeile

    @ViewBuilder
    private var bottomActions: some View {
        VStack(spacing: PageStyle.listSpacing) {
            if snapshot.phase == .talentDraft { draftFooter }
            if snapshot.phase == .roomLobby, snapshot.isHost {
                GoldButton(title: OnlineDuelText.startDuel, icon: "flag.checkered") {
                    Task { await session?.startTalentDraft() }
                }
                .disabled(!snapshot.canStart || duel.leaving)
                .opacity(snapshot.canStart ? 1 : PageStyle.disabledActionAlpha)
            }
            QuietButton(title: leaveTitle, icon: "rectangle.portrait.and.arrow.right", tint: tint, action: leave)
                .disabled(duel.leaving)
        }
    }

    /// Web: "Abbrechen" vor der Runde, "Zum Menue" danach.
    private var leaveTitle: String {
        switch snapshot.phase {
        case .awaitingResults, .finished, .rematchWaiting: OnlineDuelText.toMenu
        default: OnlineDuelText.cancel
        }
    }

    // MARK: Einladung (`showInvitationPrompt`)

    private func invitationPrompt(_ invitation: DuelInvitation) -> some View {
        ZStack {
            Color(hex: MenuPalette.shadow).opacity(PageStyle.dialogBackdropAlpha)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: PageStyle.dialogSpacing) {
                Image(systemName: "person.2.wave.2.fill")
                    .font(.system(size: OnlineDuelStyle.invitationIconSize, weight: .semibold))
                    .foregroundStyle(Color(hex: PaletteHex.gold))
                Text(OnlineDuelText.invitationTitle)
                    .font(.system(size: PageStyle.dialogTitleSize, weight: .heavy, design: .rounded))
                    .kerning(PageStyle.cardMetaKern)
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .accessibilityAddTraits(.isHeader)
                Text(OnlineDuelText.invitationBody(inviter: invitation.inviterName,
                                                   worldId: invitation.worldId))
                    .font(.system(size: OnlineDuelStyle.invitationBodySize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(invitationStatus.text)
                    .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
                    .foregroundStyle(invitationStatus.isError ? Color(hex: PaletteHex.danger) : Color(hex: PaletteHex.inkDim))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: MenuStyle.chipSpacing) {
                    AccentButton(title: OnlineDuelText.decline, accent: Color(hex: PaletteHex.inkDim), tint: tint,
                                 enabled: !locked, wide: true) {
                        Task { await session?.declineInvitation() }
                    }
                    AccentButton(title: OnlineDuelText.accept, accent: Color(hex: PaletteHex.gold), tint: tint,
                                 enabled: !locked, wide: true) {
                        Task { await session?.acceptInvitation() }
                    }
                }
            }
            .padding(PageStyle.dialogPadding)
            .frame(maxWidth: OnlineDuelStyle.invitationMaxWidth)
            .glassPanel(tint: tint)
            .padding(.horizontal, MenuStyle.horizontalPadding)
        }
        .accessibilityAddTraits(.isModal)
    }

    /// Im Web steht der Zwischenstand in der Karte, nicht unter dem Kopf.
    private var invitationStatus: (text: String, isError: Bool) {
        switch snapshot.notice {
        case .acceptingInvitation, .decliningInvitation, .failure:
            return (snapshot.notice.text, snapshot.notice.isError)
        default:
            return (OnlineDuelText.invitationValidity, false)
        }
    }

    // MARK: Handlungen

    private func leave() {
        guard !duel.leaving, snapshot.canLeave else { return }
        model.leaveOnlineDuel()
    }

    private func rematch() {
        Task { await session?.requestRematch() }
    }
}

/// Eine Talentzeile mit + und - wie in der Bot-Talentvergabe (talentDraft.ts).
private struct DuelDraftRow: View {
    let talent: TalentDef
    let ranks: TalentRanks
    let spent: Int
    let editable: Bool
    let accent: Color
    let tint: UInt32
    let change: (Int) -> Void

    var body: some View {
        let rank = Talents.rank(ranks, talent.id)
        let budget = ChallengeConfig.duelTalentPointBudget
        HStack(spacing: MenuStyle.chipSpacing) {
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
            stepper("minus", enabled: editable && rank > 0) { change(-1) }
                .accessibilityLabel("\(talent.name) senken")
            stepper("plus", enabled: editable && rank < talent.maxRank && spent < budget) { change(1) }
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

/// Ergebnis des Online-Duells - OnlineDuelScene.ts `buildResult` mit
/// `challengeResultContent`. Derselbe Rahmen wie das Bot-Duell
/// (`ResultLayout`); statt zweier Spalten eine Platzierung, weil bis zu
/// vier Spieler darin stehen.
struct OnlineDuelResultView: View {
    let snapshot: DuelSessionSnapshot
    let world: WorldDef
    let leaving: Bool
    let onRematch: () -> Void
    let onLeave: () -> Void

    private var style: ArenaStyle { .arena }
    private var accent: Color { Color(hex: style.deep.auroraA) }
    private var tint: UInt32 { style.deep.bottom }
    private var verdict: DuelVerdict { DuelStandings.verdict(snapshot) }

    private var verdictColor: Color {
        switch verdict {
        case .won: Color(hex: PaletteHex.success)
        case .lost: Color(hex: PaletteHex.danger)
        case .draw: Color(hex: PaletteHex.inkDim)
        }
    }

    private var badge: String {
        if snapshot.wonByForfeit { return OnlineDuelText.forfeitBadge }
        guard let winner = snapshot.winnerIndex else { return OnlineDuelText.draw }
        return OnlineDuelText.winnerBadge(snapshot.label(for: winner))
    }

    var body: some View {
        ResultLayout { _ in
            ResultHeader(eyebrow: OnlineDuelText.resultEyebrow, worldName: ArenaStage.label(worldId: world.id), accent: accent)
        } hero: { compact in
            VStack(spacing: ResultStyle.headerSpacing) {
                verdictTitle(compact: compact)
                ResultPill(text: badge, icon: snapshot.winnerIndex == nil ? nil : "crown.fill", color: verdictColor,
                           glowing: verdict != .draw)
                // Ohne Gegner gibt es keine naechste Runde zu fragen - statt
                // dessen steht da, warum das Duell schon vorbei ist.
                Text(snapshot.wonByForfeit
                     ? OnlineDuelText.forfeitLine(names: DuelStandings.departedNames(snapshot))
                     : OnlineDuelText.resultSubtitle)
                    .multilineTextAlignment(.center)
                    .font(.system(size: MenuStyle.worldDetailSize, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                    .padding(.top, MenuStyle.lineSpacing)
            }
        } cards: {
            standingsCard
            if !snapshot.canRematch { nextDuelCard }
            if snapshot.notice != .none {
                Label(snapshot.notice.text, systemImage: snapshot.notice.isError ? "exclamationmark.triangle.fill" : "hourglass")
                    .font(.system(size: OnlineDuelStyle.statusTextSize, weight: .medium, design: .rounded))
                    .foregroundStyle(snapshot.notice.isError ? Color(hex: PaletteHex.danger) : Color(hex: PaletteHex.inkDim))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } actions: {
            AccentButton(title: OnlineDuelText.toMenu, icon: "house.fill", accent: accent, tint: tint,
                         enabled: !leaving, wide: true, action: onLeave)
            if snapshot.canRematch {
                GoldButton(title: OnlineDuelText.rematch, icon: "arrow.triangle.2.circlepath", action: onRematch)
                    .disabled(leaving)
            }
        }
    }

    private func verdictTitle(compact: Bool) -> some View {
        let text = switch verdict {
        case .won: OnlineDuelText.won
        case .lost: OnlineDuelText.lost
        case .draw: OnlineDuelText.draw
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

    private var standingsCard: some View {
        VStack(alignment: .leading, spacing: OnlineDuelStyle.standingSpacing) {
            EyebrowText(OnlineDuelText.standingsHeading, color: accent)
                .accessibilityAddTraits(.isHeader)
            ForEach(DuelStandings.standings(snapshot), id: \.index) { standing in
                standingRow(standing)
            }
            if snapshot.results.compactMap({ $0 }).count > 1 {
                HStack(spacing: MenuStyle.chipStackSpacing) {
                    EyebrowText(OnlineDuelText.scoreGapHeading, color: accent)
                    Text(OnlineDuelText.points(DuelStandings.scoreGap(snapshot)))
                        .font(.system(size: ResultStyle.rowLabelSize, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                }
                .padding(.top, MenuStyle.lineSpacing)
                .accessibilityElement(children: .combine)
            }
        }
        .glassCard(tint: tint)
    }

    private func standingRow(_ standing: DuelStanding) -> some View {
        let winColor = Color(hex: PaletteHex.success)
        let shape = RoundedRectangle(cornerRadius: ResultStyle.tileCornerRadius, style: .continuous)
        return HStack(spacing: MenuStyle.chipSpacing) {
            Text("\(standing.place).")
                .font(.system(size: OnlineDuelStyle.placeTextSize, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(standing.isWinner ? winColor : Color(hex: PaletteHex.inkDim))
                .frame(width: OnlineDuelStyle.placeWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                HStack(spacing: MenuStyle.lineSpacing) {
                    if standing.isWinner {
                        Image(systemName: "crown.fill").font(.system(size: ResultStyle.tileIconSize, weight: .bold))
                            .foregroundStyle(winColor)
                    }
                    Text(OnlineDuelText.playerName(snapshot.label(for: standing.index), isLocal: standing.isLocal))
                        .font(.system(size: OnlineDuelStyle.standingNameSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                        .lineLimit(1)
                        .minimumScaleFactor(MenuStyle.minTextScale)
                }
                Text(standing.result.map(OnlineDuelText.roundDetail) ?? OnlineDuelText.leftDetail)
                    .font(.system(size: OnlineDuelStyle.standingDetailSize, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            Spacer(minLength: 0)
            Text(standing.result.map { LeaderboardFormat.number($0.score) } ?? OnlineDuelText.leftMark)
                .font(.system(size: OnlineDuelStyle.standingScoreSize, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: standing.isWinner ? PaletteHex.ink : PaletteHex.inkDim))
        }
        .padding(ResultStyle.tilePadding)
        .background(shape.fill(standing.isWinner
            ? winColor.opacity(ResultStyle.winnerFillAlpha)
            : .white.opacity(standing.isLocal ? OnlineDuelStyle.localFillAlpha : ResultStyle.tileFillAlpha)))
        .overlay {
            if standing.isWinner {
                shape.strokeBorder(winColor.opacity(ResultStyle.winnerStrokeAlpha), lineWidth: MenuStyle.edgeWidth)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// resultContent.ts: Ab drei Spielern gibt es kein Rematch (Serverregel).
    private var nextDuelCard: some View {
        VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
            EyebrowText(OnlineDuelText.nextDuelHeading, color: accent)
            Text(OnlineDuelText.nextDuelLine)
                .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(tint: tint)
    }
}
