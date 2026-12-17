import Foundation

/// Der Ablauf eines Online-Duells - Port der Flusslogik aus
/// `src/scenes/OnlineDuelScene.ts` (Lobby, Einladungen, Talentphase, Start,
/// Ergebnis, Rematch) und der Duellteile von `src/scenes/GameScene.ts`
/// (Live-Stand, Stale-Erkennung, Abgabe am Rundenende).
///
/// Im Web stecken diese Regeln in zwei Scenes und sind deshalb nicht
/// testbar (CLAUDE.md, "Scenes sind mangels Canvas nicht unit-testbar").
/// Hier sind sie eine Zustandsmaschine ohne Oberflaeche: Die App zeigt
/// `snapshot` an und ruft die oeffentlichen Methoden; alles Netz laeuft ueber
/// `DuelService` und die Kanal-Klassen.
///
/// `@MainActor`, weil jeder Zustandswechsel direkt in die Oberflaeche geht.
/// Netz- und Timer-Rueckrufe springen per `enqueue` hierher.
@MainActor
public final class OnlineDuelSession {
    public private(set) var snapshot = DuelSessionSnapshot() {
        didSet { if snapshot != oldValue { onChange?(snapshot) } }
    }

    /// Wird nach jeder Aenderung von `snapshot` gerufen.
    public var onChange: ((DuelSessionSnapshot) -> Void)?

    private let service: DuelService
    private let backend: DuelBackend
    private let challenge: ChallengeSystem
    private let scheduler: DuelScheduler
    private let playerName: @Sendable () -> String?
    private let isSignedIn: @Sendable () -> Bool
    private let randomBytes: @Sendable (Int) -> [UInt8]
    private let log: @Sendable (DuelLogEntry) -> Void
    /// Push-Einladung (Phase 2.79); `nil` = nur die Lobby wie bisher.
    private let push: DuelPushService?
    private let work = WorkTracker()

    private var lobbyChannel: DuelLobbyChannel?
    private var roomChannel: DuelRoomChannel?
    private var participantToken = ""
    private var outgoingInvitationIds: [String] = []

    private var invitationPollTimer: DuelTimer?
    private var lobbyPollTimer: DuelTimer?
    private var talentTimer: DuelTimer?
    private var liveTimer: DuelTimer?
    private var resultPollTimer: DuelTimer?
    private var rematchPollTimer: DuelTimer?
    private var pushPollTimer: DuelTimer?
    private var pushPollRunning = false
    /// Raum, den die laufende Push-Einladung angelegt hat - betreten wird er
    /// erst, wenn der Eingeladene angenommen hat.
    private var pendingPushAccess: DuelRoomAccess?

    // Sperren aus der Web-Scene - dieselben Namen, dieselbe Bedeutung.
    private var busy = false
    private var runStarted = false
    private var talentDraftStarted = false
    private var talentReadySubmitted = false
    private var talentSubmitting = false
    private var startTimeRequestStarted = false
    private var lobbyPollRunning = false
    private var resultPollRunning = false
    private var rematchRequestStarted = false
    private var resultPollStartedAt: Double = 0
    private var lastKnownMatchNumber = OnlineDuelConfig.firstMatchNumber

    // Runde
    private var localScore: Double = 0
    private var localActivity = DuelActivity.playing
    private var opponentLastSeenAt: [Int: Double] = [:]
    private var opponentTerminal: Set<Int> = []
    /// Per Presence verschwunden, aber noch nicht als ausgestiegen belegt:
    /// Ein App-Wechsel von 2-3 s reisst die Presence genauso wie ein echter
    /// Ausstieg. Erst die geschlossene Raumabfrage macht daraus einen Abgang.
    private var presenceGone: Set<Int> = []
    private var lastRoomClosedCheckAt: Double = 0
    private var roomClosedCheckRunning = false
    /// Erhoeht sich bei jedem Raumwechsel; spaete Antworten alter Raeume
    /// erkennen sich daran und verfallen.
    private var generation = 0

    public init(
        service: DuelService, backend: DuelBackend, challenge: ChallengeSystem,
        scheduler: DuelScheduler = SystemDuelScheduler(),
        playerName: @escaping @Sendable () -> String?,
        isSignedIn: @escaping @Sendable () -> Bool,
        randomBytes: @escaping @Sendable (Int) -> [UInt8] = { count in
            var generator = SystemRandomNumberGenerator()
            return (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        },
        log: @escaping @Sendable (DuelLogEntry) -> Void = { _ in },
        push: DuelPushService? = nil
    ) {
        self.service = service
        self.backend = backend
        self.challenge = challenge
        self.scheduler = scheduler
        self.playerName = playerName
        self.isSignedIn = isSignedIn
        self.randomBytes = randomBytes
        self.log = log
        self.push = push
    }

    /// Wartet, bis alle angestossenen Netz- und Timer-Rueckrufe durch sind.
    /// Fuer Tests und Vorschauen; die App braucht das nicht.
    public func waitUntilIdle() async {
        while work.count > 0 { await Task.yield() }
    }

    /// Von beliebigem Thread aus: Arbeit auf den Hauptakteur legen und
    /// mitzaehlen, damit `waitUntilIdle` sie abwarten kann.
    nonisolated private func enqueue(_ operation: @escaping @Sendable @MainActor () async -> Void) {
        let work = self.work
        work.begin()
        Task { @MainActor in
            await operation()
            work.end()
        }
    }

    private func notice(_ notice: DuelNotice) { snapshot.notice = notice }

    private var localIndex: Int { snapshot.localPlayerIndex }

    // MARK: - Globale Lobby

    /// Betritt die Bereitschaftslobby: andere Spieler sehen, Einladungen
    /// empfangen (TS `subscribeToDuelLobby`).
    public func openLobby(worldId: String) {
        guard snapshot.phase == .idle || snapshot.phase == .browsing else { return }
        snapshot.worldId = worldId
        snapshot.phase = .browsing
        guard lobbyChannel == nil else { return }
        guard isSignedIn() else { return notice(.signInRequired) }
        guard let name = playerName(), !PlayerName.sanitize(name).isEmpty else { return notice(.playerNameMissing) }
        lobbyChannel = DuelLobbyChannel(
            backend: backend, localPlayerName: name,
            presenceKeyBytes: randomBytes(OnlineDuelConfig.presenceKeyByteCount)
        ) { [weak self] event in
            self?.enqueue { [weak self] in self?.handleLobby(event) }
        }
        enqueue { await self.loadPendingInvitations() }
        startInvitationPolling()
    }

    private func handleLobby(_ event: DuelLobbyEvent) {
        switch event {
        case .players(let players):
            guard snapshot.incomingInvitation == nil else { return }
            snapshot.availablePlayers = players.filter { $0.availability == .available }
        case .invitationReceived:
            // Waehrend eines Raums bleibt die Lobby offen, damit andere den
            // Status IM DUELL sehen - eine Einladung darf dort nichts tun.
            guard snapshot.phase == .browsing else { return }
            lobbyChannel?.setAvailability(.busy)
            enqueue { await self.loadPendingInvitations() }
        case .channelError(let reason):
            guard snapshot.incomingInvitation == nil, snapshot.phase == .browsing else { return }
            notice(.lobbyUnreachable(reason))
        }
    }

    private func startInvitationPolling() {
        guard invitationPollTimer == nil else { return }
        invitationPollTimer = scheduler.every(OnlineDuelConfig.invitationPollIntervalMs) { [weak self] in
            self?.enqueue { await self?.loadPendingInvitations() }
        }
    }

    /// TS `loadPendingDuelInvitations`. Nur ausserhalb eines Raums - sonst
    /// riss eine neue Einladung den Spieler aus seiner Lobby.
    private func loadPendingInvitations() async {
        guard snapshot.phase == .browsing, snapshot.incomingInvitation == nil, !busy else { return }
        let result = await service.listInvitations()
        guard snapshot.phase == .browsing, case .success(let invitations) = result, let first = invitations.first
        else { return }
        lobbyChannel?.setAvailability(.busy)
        if snapshot.incomingInvitation == nil { snapshot.incomingInvitation = first }
    }

    /// Laedt einen Spieler ein. Ohne Raum entsteht dabei der Raum und man
    /// wird Host; mit Raum (nur Host) kommt ein weiterer Platz dazu.
    public func invite(playerName target: String) async {
        let inRoom = !snapshot.roomCode.isEmpty
        guard !busy, isSignedIn(), !inRoom || snapshot.isHost else { return }
        guard snapshot.phase == .browsing || snapshot.phase == .roomLobby else { return }
        setBusy(true)
        notice(.sendingInvitation(target))
        let result = await service.createInvitation(worldId: snapshot.worldId, targetPlayerName: target)
        setBusy(false)
        switch result {
        case .failure(let failure):
            notice(.failure(failure))
        case .success(let created):
            lobbyChannel?.announceInvitation(id: created.invitation.id, targetPlayerName: created.targetPlayerName)
            lobbyChannel?.setAvailability(.busy)
            outgoingInvitationIds.append(created.invitation.id)
            if inRoom {
                notice(.invitationSent(target))
                return
            }
            enterRoom(DuelRoomAccess(
                code: created.code, seed: created.seed, worldId: created.invitation.worldId,
                participantToken: created.participantToken, playerIndex: OnlineDuelConfig.hostPlayerIndex,
                playerCount: 1, maxPlayers: OnlineDuelConfig.maxPlayerCount, matchNumber: OnlineDuelConfig.firstMatchNumber))
            notice(.invitationSent(target))
        }
    }

    public func acceptInvitation() async {
        guard let invitation = snapshot.incomingInvitation, !busy else { return }
        setBusy(true)
        notice(.acceptingInvitation)
        let result = await service.acceptInvitation(id: invitation.id)
        setBusy(false)
        switch result {
        case .failure(let failure):
            notice(.failure(failure))
        case .success(let access):
            snapshot.incomingInvitation = nil
            lobbyChannel?.setAvailability(.busy)
            enterRoom(access)
        }
    }

    public func declineInvitation() async {
        guard let invitation = snapshot.incomingInvitation, !busy else { return }
        setBusy(true)
        notice(.decliningInvitation)
        let result = await service.declineInvitation(id: invitation.id)
        setBusy(false)
        switch result {
        case .failure(let failure):
            notice(.failure(failure))
        case .success:
            snapshot.incomingInvitation = nil
            lobbyChannel?.setAvailability(.available)
            notice(.invitationDeclined)
        }
    }

    /// Raum ohne Einladung erzeugen (Code-Weg; im Web seit ADR-0022 ohne
    /// sichtbaren Einstieg, im Vertrag aber vorhanden).
    public func createRoom(worldId: String) async {
        guard !busy, snapshot.roomCode.isEmpty else { return }
        snapshot.worldId = worldId
        setBusy(true)
        notice(.creatingRoom)
        let result = await service.createRoom(worldId: worldId)
        setBusy(false)
        switch result {
        case .failure(let failure): notice(.failure(failure))
        case .success(let access):
            lobbyChannel?.setAvailability(.busy)
            enterRoom(access)
        }
    }

    /// Einem Raum per Code beitreten (Code-Weg, siehe `createRoom`).
    public func joinRoom(code: String) async {
        guard !busy, snapshot.roomCode.isEmpty else { return }
        setBusy(true)
        notice(.joiningRoom)
        let result = await service.joinRoom(code: code)
        setBusy(false)
        switch result {
        case .failure(let failure): notice(.failure(failure))
        case .success(nil): notice(.roomNotFound)
        case .success(let access?):
            lobbyChannel?.setAvailability(.busy)
            enterRoom(DuelRoomAccess(
                code: access.code, seed: access.seed, worldId: access.worldId,
                participantToken: access.participantToken, playerIndex: access.playerIndex,
                playerCount: access.playerCount, maxPlayers: access.maxPlayers))
        }
    }

    // MARK: - Push-Einladung (Phase 2.79)

    /// Gibt es Zufallssuche und Einladung per Name? Ohne Push-Zugang bleibt
    /// nur die Lobby.
    public var supportsPushInvitations: Bool { push != nil }

    private var canStartPushInvitation: Bool {
        !busy && isSignedIn() && snapshot.phase == .browsing && snapshot.roomCode.isEmpty
            && snapshot.incomingInvitation == nil
    }

    /// "Zufallsgegner": Der Server zieht jemanden aus der Duell-Liste, der
    /// gerade erreichbar ist (Einwilligung, Geraet, Nachtruhe, Tageslimits).
    public func inviteRandomOpponent() async {
        guard push != nil, canStartPushInvitation else { return }
        let searchId = DuelPushRules.searchId(bytes: randomBytes(OnlineDuelConfig.seedByteCount))
        await sendPushInvitation(mode: .random(searchId: searchId), attempt: 1, targetName: nil)
    }

    /// Gezielt einladen. Wer in der Lobby steht, bekommt die gewohnte
    /// Einladung - er sieht sie sofort. Wer nicht da ist, bekommt eine
    /// Push-Mitteilung und hat `DuelPushConfig.answerWindowSeconds`.
    public func invitePlayer(named raw: String) async {
        let name = PlayerName.sanitize(raw)
        guard !name.isEmpty else {
            return notice(.failure(DuelFailure(.invalidInput, DuelRules.Message.invalidPlayerName)))
        }
        let inLobby = snapshot.availablePlayers.contains { $0.playerName.lowercased() == name.lowercased() }
        if inLobby || push == nil || !snapshot.roomCode.isEmpty {
            return await invite(playerName: name)
        }
        guard canStartPushInvitation else { return }
        await sendPushInvitation(mode: .targeted, attempt: 1, targetName: name)
    }

    private func sendPushInvitation(mode: DuelPushMode, attempt: Int, targetName: String?) async {
        guard let push else { return }
        let current = generation
        setBusy(true)
        notice(targetName.map { DuelNotice.sendingInvitation($0) } ?? .searchingOpponent)
        let requestStart = scheduler.now()
        let result: Result<CreatedDuelPushInvitation, DuelFailure>
        switch mode {
        case .random(let searchId): result = await push.inviteRandom(worldId: snapshot.worldId, searchId: searchId)
        case .targeted: result = await push.invite(worldId: snapshot.worldId, playerName: targetName ?? "")
        }
        let requestEnd = scheduler.now()
        setBusy(false)
        guard generation == current else { return }
        switch result {
        case .failure(let failure):
            endPushWait()
            if case .random = mode, DuelPushRules.isNobodyAvailable(failure) {
                notice(attempt > 1 ? .noFurtherOpponent : .nobodyAvailable)
            } else {
                notice(.failure(failure))
            }
        case .success(let created):
            let invitation = created.created
            pendingPushAccess = DuelRoomAccess(
                code: invitation.code, seed: invitation.seed, worldId: invitation.invitation.worldId,
                participantToken: invitation.participantToken, playerIndex: OnlineDuelConfig.hostPlayerIndex,
                playerCount: 1, maxPlayers: OnlineDuelConfig.maxPlayerCount, matchNumber: OnlineDuelConfig.firstMatchNumber)
            let half = 2.0
            snapshot.pushWait = DuelPushWait(
                mode: mode, invitationId: invitation.invitation.id, inviteeName: created.inviteeName,
                expiresAtServerMs: created.expiresAtMs,
                clockOffsetMs: created.serverNowMs - (requestStart + requestEnd) / half, attempt: attempt)
            snapshot.phase = .awaitingOpponent
            notice(.none)
            lobbyChannel?.setAvailability(.busy)
            let id = invitation.invitation.id
            let log = self.log
            enqueue {
                let delivery = await push.deliver(invitationId: id)
                log(DuelLogEntry(label: "duel:push-delivery", detail: "\(delivery)", isError: {
                    if case .failed = delivery { return true }
                    return false
                }()))
            }
            startPushPolling()
        }
    }

    private func startPushPolling() {
        guard pushPollTimer == nil else { return }
        pushPollTimer = scheduler.every(DuelPushConfig.statusPollIntervalMs) { [weak self] in
            self?.enqueue { await self?.pollPushInvitation() }
        }
    }

    private func stopPushPolling() {
        pushPollTimer?.cancel()
        pushPollTimer = nil
    }

    private func pollPushInvitation() async {
        guard let push, snapshot.phase == .awaitingOpponent, let wait = snapshot.pushWait, !pushPollRunning else { return }
        pushPollRunning = true
        defer { pushPollRunning = false }
        let current = generation
        let result = await push.state(invitationId: wait.invitationId)
        guard generation == current, snapshot.phase == .awaitingOpponent,
            snapshot.pushWait?.invitationId == wait.invitationId
        else { return }
        switch result {
        case .success(let state):
            await apply(wait.step(for: state.status), wait: wait)
        case .failure(let failure):
            log(DuelLogEntry(label: "duel:push-state", detail: failure.text, isError: true))
            await apply(wait.stepWithoutAnswer(localNowMs: scheduler.now()), wait: wait)
        }
    }

    private func apply(_ step: DuelPushStep, wait: DuelPushWait) async {
        switch step {
        case .keepWaiting:
            return
        case .enterRoom:
            guard let access = pendingPushAccess else { return }
            stopPushPolling()
            pendingPushAccess = nil
            snapshot.pushWait = nil
            enterRoom(access)
        case .inviteNext:
            // Die Suche laeuft weiter, ohne Abbrechen: Die Seite bleibt beim
            // Warten, nur ohne Countdown, bis der naechste eingeladen ist.
            stopPushPolling()
            pendingPushAccess = nil
            snapshot.pushWait = nil
            await sendPushInvitation(mode: wait.mode, attempt: wait.attempt + 1, targetName: nil)
        case .giveUp(let reason):
            endPushWait()
            notice(reason)
        }
    }

    /// Zurueck in die Lobby. Den Raum der Einladung schliesst der Server
    /// selbst, wenn er die Frist abrechnet oder die Absage bucht.
    private func endPushWait() {
        stopPushPolling()
        pendingPushAccess = nil
        snapshot.pushWait = nil
        if snapshot.phase == .awaitingOpponent {
            snapshot.phase = .browsing
            lobbyChannel?.setAvailability(.available)
        }
    }

    /// Antippen der Mitteilung: genau diese Einladung annehmen - sie muss
    /// dafuer nicht erst in der Lobby auftauchen. Die App oeffnet vorher die
    /// Lobby (`openLobby`), damit der Raum seine Welt kennt.
    public func acceptInvitation(id: String) async {
        guard !busy, snapshot.phase == .browsing, snapshot.roomCode.isEmpty else { return }
        setBusy(true)
        notice(.acceptingInvitation)
        let result = await service.acceptInvitation(id: id)
        setBusy(false)
        switch result {
        case .failure(let failure):
            // Nur bekannte Absagen heissen "vorbei"; ein Funkloch nicht -
            // dann taucht die Einladung, solange sie lebt, in der Lobby auf.
            notice(DuelPushRules.isFinalAcceptRejection(failure) ? .pushInvitationGone : .failure(failure))
        case .success(let access):
            snapshot.incomingInvitation = nil
            lobbyChannel?.setAvailability(.busy)
            enterRoom(access)
        }
    }

    private func setBusy(_ value: Bool) {
        busy = value
        snapshot.isBusy = value
    }

    // MARK: - Raumlobby

    private func enterRoom(_ access: DuelRoomAccess) {
        participantToken = access.participantToken
        lastKnownMatchNumber = access.matchNumber ?? OnlineDuelConfig.firstMatchNumber
        challenge.startOnline(
            access.worldId, seed: access.seed, roomCode: access.code, localPlayerIndex: access.playerIndex,
            participantToken: access.participantToken, playerCount: Swift.max(1, access.playerCount))
        snapshot.roomCode = access.code
        snapshot.worldId = access.worldId
        snapshot.isHost = access.isHost
        snapshot.localPlayerIndex = access.playerIndex
        snapshot.playerCount = access.playerCount
        snapshot.maxPlayers = access.maxPlayers
        snapshot.matchNumber = lastKnownMatchNumber
        snapshot.incomingInvitation = nil
        enterLobbyFlow()
    }

    /// TS `enterLobby` + `runLobbyFlow`: Kanal auf, Uhr abgleichen, pollen.
    private func enterLobbyFlow() {
        generation += 1
        let current = generation
        runStarted = false
        talentDraftStarted = false
        talentReadySubmitted = false
        talentSubmitting = false
        startTimeRequestStarted = false
        snapshot.phase = .roomLobby
        snapshot.talentDraftDeadlineMs = nil
        snapshot.talentDraftConfirmed = false
        snapshot.talentReadyCount = 0
        snapshot.startAtLocalMs = nil
        snapshot.opponents = [:]
        snapshot.talentDraft = challenge.duelTalentDraft(for: localIndex)
        syncNamesFromChallenge()
        notice(.connecting)

        guard let state = challenge.getState(), state.online != nil else { return }
        roomChannel?.unsubscribe()
        roomChannel = DuelRoomChannel(
            backend: backend, code: snapshot.roomCode, localPlayerIndex: localIndex,
            localPlayerName: challenge.playerLabel(localIndex), participantToken: participantToken,
            sharedChannelKey: state.seed, scheduler: scheduler, log: log
        ) { [weak self] event in
            self?.enqueue { [weak self] in self?.handleRoom(event, generation: current) }
        }

        enqueue {
            let offset = await self.service.measureClockOffset()
            guard self.generation == current, !self.runStarted else { return }
            switch offset {
            case .success(let value):
                self.snapshot.clockOffsetMs = value
                self.challenge.updateOnlineSync(clockOffsetMs: value, startAtServerMs: nil)
                if !self.talentDraftStarted { self.notice(self.snapshot.isHost ? .waitingForPlayers : .waitingForHost) }
            case .failure(let failure):
                // Das Web bricht hier ab und pollt nie - die Lobby stuende.
                // Ohne Abgleich startet die Runde mit Offset 0 und bis zu
                // einer halben Laufzeit Versatz; besser als gar nicht.
                self.notice(.failure(failure))
            }
            self.startLobbyPolling()
            await self.pollLobbyStatus()
        }
    }

    /// Ein Presence-Vollabgleich darf Namen bestaetigter Teilnehmer nicht
    /// loeschen. Wer den Raum verlaesst, schliesst ihn (phase_2_43), und neue
    /// Plaetze kommen nur oben dazu - jede Position unter `playerCount` bleibt
    /// also bis zum Ende besetzt. Fehlt sie im Abgleich, ist der Spieler nur
    /// noch nicht im Kanal: nach dem Rematch wartet er etwa bis zu seinem
    /// naechsten Raumstatus-Poll im alten Kanal, und der neue meldet bis dahin
    /// allein den Ausloeser. Ohne diese Regel stand der dann allein in der
    /// Liste, bis Presence oder Lobbyabfrage ihn korrigierten - oder nie.
    private func keepingConfirmedNames(_ names: [String?]) -> [String?] {
        let known = challenge.getState()?.online?.playerNames ?? []
        return (0..<OnlineDuelConfig.maxPlayerCount).map { index in
            let incoming = names.indices.contains(index) ? names[index] : nil
            guard incoming == nil, index < snapshot.playerCount, known.indices.contains(index) else { return incoming }
            return known[index]
        }
    }

    private func syncNamesFromChallenge() {
        let names = challenge.getState()?.online?.playerNames ?? []
        snapshot.playerNames = (0..<OnlineDuelConfig.maxPlayerCount).map { names.indices.contains($0) ? names[$0] : nil }
    }

    private func startLobbyPolling() {
        guard lobbyPollTimer == nil else { return }
        lobbyPollTimer = scheduler.every(OnlineDuelConfig.startPollIntervalMs) { [weak self] in
            self?.enqueue { await self?.pollLobbyStatus() }
        }
    }

    /// TS `pollLobbyStatus`: Lobbyansicht, dann Raumstatus. Der Raumstatus
    /// ist der tragende Weg; Broadcasts sind nur die Abkuerzung.
    private func pollLobbyStatus() async {
        guard !runStarted, !lobbyPollRunning, !snapshot.roomCode.isEmpty else { return }
        lobbyPollRunning = true
        defer { lobbyPollRunning = false }
        let current = generation
        let code = snapshot.roomCode
        let token = participantToken

        let lobby = await service.lobbyState(code: code, token: token)
        guard !runStarted, generation == current else { return }
        var lobbyNames: [String?]?
        if case .success(let state?) = lobby {
            snapshot.playerCount = state.playerCount
            snapshot.maxPlayers = state.maxPlayers
            snapshot.slots = state.slots.sorted { $0.index < $1.index }
            snapshot.pendingInvitations = state.pendingInvitations
            var names = [String?](repeating: nil, count: OnlineDuelConfig.maxPlayerCount)
            for slot in state.slots { names[slot.index] = slot.playerName }
            lobbyNames = names
            if !talentDraftStarted { snapshot.playerNames = names }
            if snapshot.isHost, !state.pendingInvitations.isEmpty {
                notice(.openInvitations(state.pendingInvitations.map(\.inviteeName)))
            }
        }

        let status = await service.roomStatus(code: code, token: token)
        guard !runStarted, generation == current, case .success(let room?) = status else { return }
        snapshot.playerCount = room.playerCount
        snapshot.maxPlayers = room.maxPlayers
        if room.playerCount >= OnlineDuelConfig.minPlayersToStart {
            challenge.updateOnlinePlayerCount(room.playerCount)
        }
        if room.talentDraftStartedAtMs != nil, !talentDraftStarted { beginTalentDraft() }
        if !talentDraftStarted {
            if let lobbyNames { snapshot.playerNames = lobbyNames } else { syncNamesFromChallenge() }
        }
        if let startAt = room.startAtMs {
            beginRun(startAtServerMs: startAt)
            return
        }
        if talentDraftStarted {
            snapshot.talentReadyCount = room.talentReadyCount
            notice(.talentReady(count: room.talentReadyCount, total: snapshot.playerCount))
            if room.talentReadyCount >= snapshot.playerCount { await startDuelAfterTalentDraft() }
            return
        }
        notice(.playersConnected(count: room.playerCount, max: room.maxPlayers, isHost: snapshot.isHost))
    }

    private func handleRoom(_ event: DuelRoomEvent, generation eventGeneration: Int) {
        guard eventGeneration == generation else { return }
        switch event {
        case .playerNames(let names, let isFullSync):
            challenge.updateOnlinePlayerNames(
                isFullSync ? keepingConfirmedNames(names) : names, replaceExisting: isFullSync)
            if !talentDraftStarted || runStarted { syncNamesFromChallenge() }
        case .talentDraftStarted:
            beginTalentDraft()
        case .startTimeSet(let startAt):
            beginRun(startAtServerMs: startAt)
        case .opponentDisconnected(let index):
            if runStarted {
                guard index != localIndex else { return }
                // Wer `fertig` gemeldet hat und dann ins Menue geht, hat sein
                // Ergebnis schon abgegeben - es kommt per Broadcast oder Poll.
                // Als Ausstieg gezaehlt, gewaenne der andere durch Aufgabe.
                // Presence allein beweist keinen Ausstieg (App-Wechsel), nur der
                // geschlossene Raum - bis dahin gilt er als abwesend und wird
                // weiter erwartet.
                guard !opponentTerminal.contains(index), !hasResult(index) else { return }
                markGone(index)
                presenceGone.insert(index)
                enqueue { [weak self] in await self?.verifyRoomClosed() }
            } else {
                notice(.playerLeftLobby)
            }
        case .channelError(let reason):
            if !runStarted { notice(.connectionError(reason)) }
        case .opponentRoundResult(let index, let result):
            // Das Web hoert erst im Ergebnisbildschirm zu und verlaesst sich
            // davor aufs Polling. Feste Positionen machen frueheres
            // Eintragen unschaedlich - und sparen bis zu einem Polltakt.
            guard runStarted, index != localIndex else { return }
            applyResult(index, result)
        case .opponentLiveState(let index, let state):
            guard runStarted, index != localIndex else { return }
            opponentLastSeenAt[index] = scheduler.now()
            presenceGone.remove(index)
            if state.activity == .finished || state.activity == .left {
                opponentTerminal.insert(index)
            } else if snapshot.departedPlayers.contains(index), !snapshot.isComplete {
                // Der Presence-Abgang war doch nur ein Abriss: Wer wieder
                // Staende schickt, spielt mit und wird wieder erwartet.
                snapshot.departedPlayers.remove(index)
                opponentTerminal.remove(index)
            }
            snapshot.opponents[index] = DuelOpponentStatus(
                score: state.score, activity: state.activity, isGone: false, hasReported: true)
            if state.activity == .left { markDeparted(index) }
        case .opponentReady:
            break
        }
    }

    // MARK: - Talentphase

    /// Host: Talentphase oeffnen (TS `startTalentDraft`).
    public func startTalentDraft() async {
        guard snapshot.isHost, !busy, snapshot.playerCount >= OnlineDuelConfig.minPlayersToStart,
            snapshot.phase == .roomLobby
        else { return }
        setBusy(true)
        notice(.startingTalentDraft)
        let current = generation
        let result = await service.startTalentDraft(code: snapshot.roomCode, token: participantToken)
        setBusy(false)
        guard generation == current, !talentDraftStarted, !runStarted else { return }
        switch result {
        case .failure(let failure): notice(.failure(failure))
        case .success(let startedAt):
            beginTalentDraft()
            roomChannel?.broadcastTalentDraftStarted(startedAt)
        }
    }

    private func beginTalentDraft() {
        guard !talentDraftStarted, !runStarted else { return }
        talentDraftStarted = true
        snapshot.phase = .talentDraft
        snapshot.talentDraft = challenge.duelTalentDraft(for: localIndex)
        snapshot.talentDraftDeadlineMs = scheduler.now() + Double(ChallengeConfig.duelTalentDraftDurationMs)
        notice(.talentDraftOpen)
        talentTimer?.cancel()
        talentTimer = scheduler.every(OnlineDuelConfig.talentDraftTickMs) { [weak self] in
            self?.enqueue { await self?.talentTick() }
        }
    }

    private func talentTick() async {
        guard let deadline = snapshot.talentDraftDeadlineMs, scheduler.now() >= deadline else { return }
        await confirmTalentDraft()
    }

    /// Aendert einen Rang des eigenen Builds - in der Talentphase vor dem
    /// Bestaetigen und im Ergebnis fuer das Rematch.
    @discardableResult
    public func changeTalentRank(_ talentId: TalentId, delta: Int) -> Bool {
        let editable = (snapshot.phase == .talentDraft && !snapshot.talentDraftConfirmed && !talentSubmitting)
            || (snapshot.phase == .finished && snapshot.canRematch && !rematchRequestStarted)
        guard editable,
            let ranks = challenge.changeDuelTalentRank(
                localIndex, talentId: talentId, delta: delta, budget: ChallengeConfig.duelTalentPointBudget)
        else { return false }
        snapshot.talentDraft = ranks
        return true
    }

    /// Bestaetigt den Build; nach Ablauf der 20 s geschieht das von selbst.
    public func confirmTalentDraft() async {
        guard talentDraftStarted, !talentReadySubmitted, !talentSubmitting, !runStarted else { return }
        talentSubmitting = true
        talentTimer?.cancel()
        talentTimer = nil
        snapshot.talentDraftConfirmed = true
        let current = generation
        let result = await service.submitTalentDraft(
            code: snapshot.roomCode, token: participantToken, draft: challenge.duelTalentDraft(for: localIndex))
        talentSubmitting = false
        guard generation == current else { return }
        switch result {
        case .failure(let failure):
            // Wie im Web: wieder freigeben, der Spieler bestaetigt erneut.
            snapshot.talentDraftConfirmed = false
            notice(.failure(failure))
        case .success:
            talentReadySubmitted = true
            notice(.talentDraftSaved)
            await pollLobbyStatus()
        }
    }

    /// Host: Startzeit setzen, sobald alle bestaetigt haben.
    private func startDuelAfterTalentDraft() async {
        guard snapshot.isHost, talentDraftStarted, talentReadySubmitted, !startTimeRequestStarted, !busy,
            !runStarted
        else { return }
        startTimeRequestStarted = true
        setBusy(true)
        notice(.startingDuel)
        let current = generation
        let result = await service.setStartTime(code: snapshot.roomCode, token: participantToken)
        setBusy(false)
        guard generation == current, !runStarted else { return }
        switch result {
        case .failure(let failure):
            startTimeRequestStarted = false
            notice(.failure(failure))
        case .success(let startAt):
            roomChannel?.broadcastStartTime(startAt)
            beginRun(startAtServerMs: startAt)
        }
    }

    // MARK: - Runde

    /// TS `beginRun` + `GameScene` Online-Start.
    private func beginRun(startAtServerMs: Double) {
        guard !runStarted else { return }
        runStarted = true
        stopLobbyTimers()
        lobbyChannel?.unsubscribe()
        lobbyChannel = nil
        challenge.updateOnlinePlayerCount(snapshot.playerCount)
        challenge.updateOnlineSync(clockOffsetMs: snapshot.clockOffsetMs, startAtServerMs: startAtServerMs)
        localScore = 0
        localActivity = .playing
        opponentTerminal = []
        presenceGone = []
        lastRoomClosedCheckAt = 0
        let now = scheduler.now()
        opponentLastSeenAt = [:]
        snapshot.opponents = [:]
        for index in 0..<snapshot.playerCount where index != localIndex {
            opponentLastSeenAt[index] = now
            snapshot.opponents[index] = DuelOpponentStatus()
        }
        snapshot.results = Array(repeating: nil, count: snapshot.playerCount)
        snapshot.departedPlayers = []
        snapshot.isComplete = false
        snapshot.winnerIndex = nil
        snapshot.resultsTimedOut = false
        snapshot.talentDraftDeadlineMs = nil
        snapshot.startAtLocalMs = startAtServerMs - snapshot.clockOffsetMs
        snapshot.phase = .running
        notice(.none)
        liveTimer = scheduler.every(OnlineDuelConfig.scoreBroadcastIntervalMs) { [weak self] in
            self?.enqueue { self?.liveTick() }
        }
    }

    private func stopLobbyTimers() {
        for timer in [invitationPollTimer, lobbyPollTimer, talentTimer, rematchPollTimer] { timer?.cancel() }
        invitationPollTimer = nil
        lobbyPollTimer = nil
        talentTimer = nil
        rematchPollTimer = nil
    }

    /// Alle Gegner haben das Duell verlassen, die eigene Runde laeuft aber
    /// noch. Die Szene beendet sie dann ueber ihren normalen Abschluss -
    /// `finishRound` mit dem Stand bis hierher -, statt hart abzubrechen:
    /// So bleibt es ein gewoehnliches Ergebnis, das auch abgegeben wird.
    public var shouldEndRoundEarly: Bool { snapshot.phase == .running && snapshot.opponentsAllDeparted }

    /// Eigener Punktestand waehrend der Runde - geht im 400-ms-Takt raus.
    public func updateLocalScore(_ score: Double) {
        guard snapshot.phase == .running else { return }
        localScore = score
    }

    /// Hintergrund/zurueck: sofort melden, nicht erst im naechsten Takt.
    /// `away` heisst nicht angehalten - die Runde laeuft weiter.
    public func setLocalActivity(_ activity: DuelActivity) {
        guard snapshot.phase == .running, activity != localActivity else { return }
        localActivity = activity
        sendLiveState()
    }

    private func liveTick() {
        guard snapshot.phase == .running else { return }
        sendLiveState()
        checkOpponentsAlive()
        // Im Takt der Ergebnisabfrage erneut, falls der Raum erst spaeter
        // schliesst oder die erste Abfrage am Funkloch scheiterte.
        if !presenceGone.isEmpty,
            scheduler.now() - lastRoomClosedCheckAt >= OnlineDuelConfig.resultPollIntervalMs
        {
            enqueue { [weak self] in await self?.verifyRoomClosed() }
        }
    }

    /// Belegt einen Presence-Abgang: `leave_duel_room` schliesst den Raum, die
    /// Abfrage liefert danach fuer alle nichts. Ein Netzfehler heisst nur
    /// "unbekannt" und laesst den Gegner erwartet.
    private func verifyRoomClosed() async {
        guard runStarted, !presenceGone.isEmpty, !roomClosedCheckRunning,
            snapshot.phase == .running || snapshot.phase == .awaitingResults
        else { return }
        roomClosedCheckRunning = true
        defer { roomClosedCheckRunning = false }
        lastRoomClosedCheckAt = scheduler.now()
        let current = generation
        let status = await service.roomStatus(code: snapshot.roomCode, token: participantToken)
        guard generation == current, case .success(nil) = status else { return }
        confirmPresenceDepartures()
    }

    private func confirmPresenceDepartures() {
        let gone = presenceGone
        presenceGone = []
        for index in gone.sorted() { markDeparted(index) }
    }

    private func sendLiveState() {
        roomChannel?.broadcastLiveState(
            playerIndex: localIndex, state: DuelLiveState(score: localScore, activity: localActivity))
    }

    /// TS `checkOpponentAlive`: wer `liveStaleMs` schweigt, gilt als weg.
    private func checkOpponentsAlive() {
        let now = scheduler.now()
        for index in 0..<snapshot.playerCount where index != localIndex && !opponentTerminal.contains(index) {
            guard let lastSeen = opponentLastSeenAt[index], now - lastSeen > OnlineDuelConfig.liveStaleMs else {
                continue
            }
            markGone(index)
        }
    }

    /// Ein Gegner hat das Duell verlassen, ohne ein Ergebnis abzugeben. Das
    /// Web wartet auf ihn bis zur Ergebnisfrist (GameScene.ts, HudScene.ts) -
    /// obwohl `leave_duel_room` den Raum schliesst und von ihm nichts mehr
    /// kommen kann. Hier zaehlt er als ausgeschieden.
    private func markDeparted(_ index: Int) {
        guard runStarted, !snapshot.isComplete, index != localIndex, index >= 0, index < snapshot.playerCount,
            !snapshot.departedPlayers.contains(index), !hasResult(index)
        else { return }
        snapshot.departedPlayers.insert(index)
        opponentTerminal.insert(index)
        var status = snapshot.opponents[index] ?? DuelOpponentStatus()
        status.activity = .left
        status.isGone = false
        status.hasReported = true
        snapshot.opponents[index] = status
        completeIfSettled()
    }

    private func hasResult(_ index: Int) -> Bool {
        snapshot.results.indices.contains(index) && snapshot.results[index] != nil
    }

    private func markGone(_ index: Int) {
        var status = snapshot.opponents[index] ?? DuelOpponentStatus()
        guard !status.isGone else { return }
        status.isGone = true
        snapshot.opponents[index] = status
    }

    /// Rundenende: Live-Stand `finished`, Ergebnis eintragen, an die anderen
    /// senden und dauerhaft abgeben (Outbox mit Wiederholung).
    public func finishRound(_ result: DuelRoundResult) {
        guard snapshot.phase == .running else { return }
        liveTimer?.cancel()
        liveTimer = nil
        localScore = result.score
        localActivity = .finished
        sendLiveState()
        roomChannel?.broadcastRoundResult(playerIndex: localIndex, result: result)
        snapshot.phase = .awaitingResults
        resultPollStartedAt = scheduler.now()
        applyResult(localIndex, result)

        let code = snapshot.roomCode
        let token = participantToken
        let service = self.service
        let log = self.log
        enqueue {
            if case .failure(let failure) = await service.submitRoundResult(code: code, token: token, result: result) {
                log(DuelLogEntry(label: "duel:result-lost", detail: "Ergebnis nicht gespeichert: \(failure.text)", isError: true))
            }
        }
        guard !snapshot.isComplete else { return }
        resultPollTimer = scheduler.every(OnlineDuelConfig.resultPollIntervalMs) { [weak self] in
            self?.enqueue { await self?.pollResults() }
        }
    }

    /// TS `pollOpponentResult`.
    private func pollResults() async {
        guard snapshot.phase == .awaitingResults, !resultPollRunning else { return }
        if scheduler.now() - resultPollStartedAt > OnlineDuelConfig.resultTimeoutMs {
            stopResultPolling()
            snapshot.resultsTimedOut = true
            notice(.resultsMissing)
            return
        }
        resultPollRunning = true
        defer { resultPollRunning = false }
        let current = generation
        let status = await service.roomStatus(code: snapshot.roomCode, token: participantToken)
        guard generation == current, snapshot.phase == .awaitingResults else { return }
        if case .success(nil) = status {
            confirmPresenceDepartures()
            return
        }
        guard case .success(let room?) = status else { return }
        for index in 0..<room.playerCount where index != localIndex {
            if room.playerResults.indices.contains(index), let result = room.playerResults[index] {
                applyResult(index, result)
            }
        }
    }

    private func stopResultPolling() {
        resultPollTimer?.cancel()
        resultPollTimer = nil
    }

    /// TS `applyOpponentResult`: Broadcast und Polling koennen doppelt
    /// liefern - feste Positionen und der `isComplete`-Waechter fangen das ab.
    private func applyResult(_ index: Int, _ result: DuelRoundResult) {
        guard !snapshot.isComplete, !challenge.isComplete(), index >= 0, index < snapshot.playerCount else { return }
        challenge.submitOnlineRound(index, result.challengeRound)
        if snapshot.results.indices.contains(index) { snapshot.results[index] = result }
        // Ein Ergebnis widerlegt den Ausstieg: Wer abgibt, hat zu Ende gespielt.
        snapshot.departedPlayers.remove(index)
        completeIfSettled()
    }

    /// Fertig, sobald jede Position ein Ergebnis hat oder ausgestiegen ist.
    /// Die eigene zaehlt nie als ausgestiegen - entschieden wird also erst,
    /// wenn die eigene Runde abgegeben ist.
    private func completeIfSettled() {
        guard !snapshot.isComplete else { return }
        let allResultsIn = challenge.isComplete()
        guard allResultsIn
            || (0..<snapshot.playerCount).allSatisfy({ snapshot.departedPlayers.contains($0) || hasResult($0) })
        else { return }
        stopResultPolling()
        snapshot.isComplete = true
        // `ChallengeSystem` wertet nur volle Matches; mit Aussteigern
        // entscheidet dieselbe Regel (eindeutige Hoechstzahl) unter denen,
        // die abgegeben haben.
        snapshot.winnerIndex = allResultsIn ? challenge.winnerIndex() : Self.winnerIndex(among: snapshot.results)
        // Ein Aussteiger hat den Raum geschlossen (phase_2_43), und
        // `request_duel_rematch` verlangt einen offenen Raum mit allen Ergebnissen.
        snapshot.canRematch = snapshot.playerCount == OnlineDuelConfig.rematchPlayerCount
            && snapshot.departedPlayers.isEmpty
        if snapshot.phase == .awaitingResults {
            snapshot.phase = .finished
            snapshot.talentDraft = challenge.duelTalentDraft(for: localIndex)
            notice(.none)
        }
    }

    /// `ChallengeSystem.winnerIndex` fuer ein Teilfeld: eindeutige
    /// Hoechstzahl gewinnt, Gleichstand an der Spitze heisst kein Sieger.
    /// Verglichen wird wie dort auf ganzen Punkten.
    private static func winnerIndex(among results: [DuelRoundResult?]) -> Int? {
        let scores = results.enumerated().compactMap { index, result in result.map { (index, $0.challengeRound.score) } }
        guard let best = scores.map(\.1).max() else { return nil }
        let leaders = scores.filter { $0.1 == best }
        return leaders.count == 1 ? leaders[0].0 : nil
    }

    // MARK: - Rematch

    /// Rematch zu zweit mit dem aktuellen Build (TS `requestOnlineRematch`).
    ///
    /// Anders als das Web geht es danach zurueck in die Raumlobby mit neuem
    /// Seed und neuem Kanal: Der Server setzt beim Rematch `start_at` und
    /// damit die Talentphase zurueck (phase_2_42 Trigger), der Kanal haengt
    /// per RLS am neuen Seed (phase_2_37). Der Host oeffnet die Talentphase
    /// erneut, der vorgeschlagene Build ist der aus der Anfrage.
    public func requestRematch() async {
        guard snapshot.phase == .finished, snapshot.canRematch, !rematchRequestStarted else { return }
        rematchRequestStarted = true
        let current = generation
        let result = await service.requestRematch(
            code: snapshot.roomCode, token: participantToken, draft: challenge.duelTalentDraft(for: localIndex))
        guard generation == current else { return }
        switch result {
        case .failure(let failure):
            rematchRequestStarted = false
            notice(.failure(failure))
        case .success(let response):
            lastKnownMatchNumber = response.matchNumber
            if let seed = response.seed {
                resetForRematch(seed: seed, matchNumber: response.matchNumber, drafts: nil)
                return
            }
            snapshot.phase = .rematchWaiting
            notice(.rematchQueued)
            rematchPollTimer = scheduler.every(OnlineDuelConfig.startPollIntervalMs) { [weak self] in
                self?.enqueue { await self?.pollRematch() }
            }
        }
    }

    private func pollRematch() async {
        guard snapshot.phase == .rematchWaiting, rematchPollTimer != nil else { return }
        let current = generation
        let result = await service.roomStatus(code: snapshot.roomCode, token: participantToken)
        guard generation == current, snapshot.phase == .rematchWaiting else { return }
        switch result {
        case .failure(let failure): notice(.failure(failure))
        case .success(nil): break
        case .success(let room?):
            guard room.matchNumber > lastKnownMatchNumber else { return }
            resetForRematch(seed: room.seed, matchNumber: room.matchNumber,
                            drafts: [room.hostTalentDraft, room.guestTalentDraft])
        }
    }

    private func resetForRematch(seed: String, matchNumber: Int, drafts: [TalentRanks]?) {
        rematchPollTimer?.cancel()
        rematchPollTimer = nil
        guard let previous = challenge.getState(), let online = previous.online else { return }
        // `resetOnlineMatch` behaelt wie im Web die Ergebnisse des alten
        // Matches - die erste eigene Abgabe galte dann sofort als komplett,
        // mit dem alten Gegnerwert. Deshalb frisch starten und nur Namen und
        // Builds uebernehmen.
        challenge.startOnline(
            previous.worldId, seed: seed, roomCode: online.roomCode, localPlayerIndex: online.localPlayerIndex,
            participantToken: online.participantToken,
            suggestedDrafts: drafts ?? previous.duelTalentDrafts,
            playerCount: previous.playerCount ?? OnlineDuelConfig.defaultPlayerCount)
        challenge.resetOnlineMatch(seed: seed, matchNumber: matchNumber)
        challenge.updateOnlinePlayerNames(online.playerNames)
        rematchRequestStarted = false
        lastKnownMatchNumber = matchNumber
        snapshot.matchNumber = matchNumber
        snapshot.results = []
        snapshot.isComplete = false
        snapshot.winnerIndex = nil
        snapshot.canRematch = false
        snapshot.resultsTimedOut = false
        snapshot.departedPlayers = []
        enterLobbyFlow()
    }

    // MARK: - Verlassen

    /// Raum verlassen (Server zuerst, damit der Platz frei wird), offene
    /// eigene Einladungen zurueckziehen, Kanaele schliessen, Duell vergessen.
    public func leave() async {
        // Eine laufende Push-Einladung darf der Herausforderer nicht
        // zuruecknehmen (Vorgabe des Nutzers) - auch nicht ueber "Verlassen".
        guard snapshot.canLeave else { return }
        notice(.leaving)
        generation += 1
        let code = snapshot.roomCode
        let token = participantToken
        let invitations = outgoingInvitationIds
        stopAllTimers()
        roomChannel?.unsubscribe()
        roomChannel = nil
        lobbyChannel?.unsubscribe()
        lobbyChannel = nil
        if !code.isEmpty, !token.isEmpty { _ = await service.leaveRoom(code: code, token: token) }
        for id in invitations { _ = await service.cancelInvitation(id: id) }
        challenge.clear()
        resetState()
    }

    private func stopAllTimers() {
        stopLobbyTimers()
        stopPushPolling()
        liveTimer?.cancel()
        liveTimer = nil
        stopResultPolling()
    }

    private func resetState() {
        participantToken = ""
        outgoingInvitationIds = []
        pendingPushAccess = nil
        pushPollRunning = false
        busy = false
        runStarted = false
        talentDraftStarted = false
        talentReadySubmitted = false
        talentSubmitting = false
        startTimeRequestStarted = false
        rematchRequestStarted = false
        lastKnownMatchNumber = OnlineDuelConfig.firstMatchNumber
        opponentLastSeenAt = [:]
        opponentTerminal = []
        presenceGone = []
        snapshot = DuelSessionSnapshot()
    }
}

/// Zaehlt laufende Rueckrufe - fuer `waitUntilIdle`.
private final class WorkTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var running = 0

    func begin() { lock.withLock { running += 1 } }
    func end() { lock.withLock { running -= 1 } }
    var count: Int { lock.withLock { running } }
}
