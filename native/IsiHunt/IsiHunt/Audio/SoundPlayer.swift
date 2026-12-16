import AVFoundation
import IsiHuntCore
import QuartzCore

/// Die Klaenge der Runde - Port von `SoundSystem.ts` und `SampleBank.ts`,
/// soweit eine Runde sie ausloest.
///
/// `AVAudioEngine` mit einem festen Satz vorverkabelter Stimmen (Spieler ->
/// Tonhoehe -> Mischpult) und vorab dekodierten Puffern: Ein Fang legt
/// nichts an und dekodiert nichts, er nimmt die naechste Stimme. Die
/// Sitzungskategorie `ambient` respektiert den Stummschalter und mischt sich
/// unter fremde Musik - ein Arcade-Spiel soll keinen Podcast abwuergen.
@MainActor
final class SoundPlayer {
    static let shared = SoundPlayer()

    private let engine = AVAudioEngine()
    private var buffers: [SampleId: AVAudioPCMBuffer] = [:]
    private var voices: [(player: AVAudioPlayerNode, pitch: AVAudioUnitVarispeed)] = []
    private var nextVoice = 0
    private var enabled = false
    private var gateKind: FeedbackKind?
    private var gateAtMs = -Double.infinity

    private init() {}

    /// Nur im Debug-Build: `ISIHUNT_MUTE=1` legt gar keine Audio-Engine an.
    ///
    /// Warum: Im Simulator bricht AudioToolbox die App per `abort()` ab, wenn
    /// der Audio-Dienst nicht rechtzeitig antwortet (`_ReportRPCTimeout` aus
    /// `engine.mainMixerNode` in `build()`). Das ist kein werfbarer Fehler und
    /// laesst sich hier nicht abfangen; am 2026-12-16 riss es zehn
    /// UI-Testlaeufe (0.1.453) beim Rundenstart ab. Die Tests brauchen keinen
    /// Ton, also fassen sie den Audio-Pfad gar nicht erst an.
    private static let mutedByEnvironment: Bool = {
        #if DEBUG
            ProcessInfo.processInfo.environment["ISIHUNT_MUTE"] == "1"
        #else
            false
        #endif
    }()

    /// Vor dem Countdown: Puffer laden, Stimmen verkabeln, Motor starten.
    /// `SaveData.soundEnabled` gilt fuer die ganze Runde - umgeschaltet wird
    /// erst mit den Einstellungen (Phase 3).
    func prepare(enabled: Bool) {
        self.enabled = enabled && !Self.mutedByEnvironment
        guard self.enabled else {
            suspend()
            return
        }
        if voices.isEmpty { build() }
        start()
    }

    private func build() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [])

        var format: AVAudioFormat?
        for id in SampleId.allCases {
            guard let url = Bundle.main.url(forResource: id.rawValue, withExtension: "wav"),
                  let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(
                      pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
            else { continue }
            do { try file.read(into: buffer) } catch { continue }
            // Alle Dateien kommen aus demselben Renderer (22,05 kHz, mono);
            // eine abweichende wuerde an einer Stimme mit anderem Format
            // scheitern und bleibt deshalb stumm statt das Spiel anzuhalten.
            if format == nil { format = buffer.format }
            guard buffer.format == format else { continue }
            buffers[id] = buffer
        }
        guard let format else { return }
        for _ in 0..<AudioConfig.voiceCount {
            let player = AVAudioPlayerNode()
            let pitch = AVAudioUnitVarispeed()
            engine.attach(player)
            engine.attach(pitch)
            engine.connect(player, to: pitch, format: format)
            engine.connect(pitch, to: engine.mainMixerNode, format: format)
            voices.append((player, pitch))
        }
        engine.mainMixerNode.outputVolume = Float(AudioConfig.masterVolume)
        engine.prepare()
    }

    private func start() {
        guard !voices.isEmpty, !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }

    /// Nach der Runde: Der Motor laeuft sonst im Leerlauf weiter und kostet
    /// Strom, obwohl die Menues (noch) keinen Ton haben.
    func suspend() {
        guard engine.isRunning else { return }
        engine.pause()
    }

    // MARK: Ereignisse (SoundSystem.ts)

    func countdown(step: Int) {
        // Die Ansage laeuft am Feedback-Gate vorbei: Die Stufen duerfen
        // einander nicht verdraengen.
        if let id = SampleId.countdown(step) { play(id) }
    }

    func collected(_ rarity: RarityId) {
        guard accept(FeedbackKind.of(rarity)) else { return }
        play(SampleId.collect(rarity))
    }

    /// `playComboTier`: Klang nur beim Erreichen einer Stufe; Stufe 0 ist
    /// "keine Serie".
    func comboChanged(_ combo: Int) {
        guard combo > 0 else { return }
        guard let tier = Balance.shared.comboTiers.firstIndex(where: { Int($0.minCombo) == combo }), tier >= 1
        else { return }
        guard accept(.combo) else { return }
        play(SampleId.comboTiers[min(tier, SampleId.comboTiers.count) - 1])
    }

    func obstacleHit(_ mode: ObstacleMode) {
        guard accept(.obstacle) else { return }
        play(mode == .penalty ? .obstaclePenalty : .obstacleBrake)
    }

    /// Ohne Gate: selten, leise, und nur ab "selten" (`MISSED_SOUND_RARITIES`).
    func missed(_ rarity: RarityId) {
        guard rarity.index >= AudioConfig.missedMinRarity.index else { return }
        play(.missed)
    }

    func runEnded(levelsGained: Int, achievements: Int) {
        guard accept(.runEnd) else { return }
        if achievements > 0 { play(.achievement) }
        play(levelsGained > 0 ? .runEndLevelUp : .runEnd)
    }

    /// Bei einer Unterbrechung schweigt die Pause - der Ton wuerde beim
    /// Zurueckkehren verspaetet nachklingen.
    func paused(manual: Bool) {
        if manual { play(.pause) }
    }

    func resumed() {
        play(.resume)
    }

    // MARK: Wiedergabe

    /// `acceptFeedback` aus FeedbackSystem.ts.
    private func accept(_ kind: FeedbackKind) -> Bool {
        let now = CACurrentMediaTime() * 1000
        let elapsed = now - gateAtMs
        if let last = gateKind {
            if last.priority > kind.priority && elapsed < FeedbackKind.priorityWindowMs { return false }
            if last == kind && elapsed < kind.cooldownMs { return false }
        }
        gateKind = kind
        gateAtMs = now
        return true
    }

    private func play(_ id: SampleId) {
        guard enabled, let buffer = buffers[id], !voices.isEmpty else { return }
        if !engine.isRunning {
            // Nach einer Unterbrechung (Anruf, Siri) haelt iOS den Motor an.
            start()
            guard engine.isRunning else { return }
        }
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        let spec = id.spec
        voice.player.stop()
        voice.player.volume = Float(spec.volume)
        let jitter = spec.pitchJitter > 0 ? Double.random(in: -spec.pitchJitter...spec.pitchJitter) : 0
        voice.pitch.rate = Float(pow(2, jitter / AudioConfig.semitonesPerOctave))
        voice.player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        if spec.delaySec > 0 {
            let start = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: spec.delaySec))
            voice.player.play(at: start)
        } else {
            voice.player.play()
        }
    }
}
