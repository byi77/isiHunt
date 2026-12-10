import IsiHuntCore

/// Klangdaten der Runde - Port von `src/config/audio.ts` (Dateien, Pegel,
/// Tonhoehenstreuung, Verzoegerung) und `src/systems/FeedbackSystem.ts`
/// (Prioritaet und Abklingzeit je Rueckmeldungsart).
///
/// Nur die Klaenge, die eine Runde braucht; Menueklaenge kommen mit den
/// Menues (Phase 3).
enum SampleId: String, CaseIterable {
    case collectPoor = "sfx-collect-poor"
    case collectCommon = "sfx-collect-common"
    case collectUncommon = "sfx-collect-uncommon"
    case collectRare = "sfx-collect-rare"
    case collectEpic = "sfx-collect-epic"
    case collectLegendary = "sfx-collect-legendary"
    case combo1 = "sfx-combo-1"
    case combo2 = "sfx-combo-2"
    case combo3 = "sfx-combo-3"
    case combo4 = "sfx-combo-4"
    case combo5 = "sfx-combo-5"
    case obstacleBrake = "sfx-obstacle-brake"
    case obstaclePenalty = "sfx-obstacle-penalty"
    case runEndLevelUp = "sfx-run-end-levelup"
    case runEnd = "sfx-run-end"
    case missed = "sfx-missed"
    case pause = "sfx-pause"
    case resume = "sfx-resume"
    case achievement = "sfx-achievement"
    case voice3 = "voice-3"
    case voice2 = "voice-2"
    case voice1 = "voice-1"
    case voiceGo = "voice-go"

    /// `SAMPLES[id]` aus audio.ts.
    var spec: SampleSpec {
        switch self {
        case .collectPoor: SampleSpec(volume: 0.3, pitchJitter: 0.5)
        case .collectCommon: SampleSpec(volume: 0.35, pitchJitter: 0.5)
        case .collectUncommon: SampleSpec(volume: 0.4)
        case .collectRare: SampleSpec(volume: 0.45)
        case .collectEpic: SampleSpec(volume: 0.5)
        case .collectLegendary: SampleSpec(volume: 0.6)
        case .combo1: SampleSpec(volume: 0.35)
        case .combo2: SampleSpec(volume: 0.37)
        case .combo3: SampleSpec(volume: 0.4)
        case .combo4: SampleSpec(volume: 0.42)
        case .combo5: SampleSpec(volume: 0.45)
        case .obstacleBrake, .obstaclePenalty: SampleSpec(volume: 0.45)
        case .runEndLevelUp: SampleSpec(volume: 0.55)
        case .runEnd: SampleSpec(volume: 0.45)
        case .missed: SampleSpec(volume: 0.2)
        case .pause, .resume: SampleSpec(volume: 0.3)
        // Folgt auf den Run-Ende-Klang, statt ihn zu ueberdecken.
        case .achievement: SampleSpec(volume: 0.45, delaySec: 1.2)
        case .voice3, .voice2, .voice1: SampleSpec(volume: 0.8)
        case .voiceGo: SampleSpec(volume: 0.85)
        }
    }

    static func collect(_ rarity: RarityId) -> SampleId {
        switch rarity {
        case .poor: .collectPoor
        case .common: .collectCommon
        case .uncommon: .collectUncommon
        case .rare: .collectRare
        case .epic: .collectEpic
        case .legendary: .collectLegendary
        }
    }

    /// `COMBO_SAMPLES` in SampleBank.ts: Stufen jenseits der fuenften nehmen
    /// den letzten Klang.
    static let comboTiers: [SampleId] = [.combo1, .combo2, .combo3, .combo4, .combo5]

    /// `COUNTDOWN_VOICE`: 3, 2, 1, 0 = "Los geht's!".
    static func countdown(_ step: Int) -> SampleId? {
        switch step {
        case 3: .voice3
        case 2: .voice2
        case 1: .voice1
        case 0: .voiceGo
        default: nil
        }
    }
}

struct SampleSpec {
    /// Lineare Verstaerkung vor dem Summenbus.
    let volume: Double
    /// Zufaellige Tonhoehen-Streuung in Halbtoenen (+-) gegen den
    /// Maschinengewehr-Effekt.
    var pitchJitter: Double = 0
    var delaySec: Double = 0
}

enum AudioConfig {
    /// `MASTER_VOLUME`.
    static let masterVolume: Double = 0.8
    /// Gleichzeitige Stimmen. Mehr als acht Klaenge zugleich hoert niemand
    /// heraus; jede Stimme ist ein fertig verkabelter Spieler, damit ein Fang
    /// nichts anlegen muss.
    static let voiceCount = 10
    /// `MISSED_SOUND_RARITIES`: Nur ab "selten" ist ein verpasstes Relikt hoerbar.
    static let missedMinRarity = RarityId.rare
    static let semitonesPerOctave: Double = 12
}

/// `FeedbackSystem.ts`: Hohe Ereignisse unterdruecken unmittelbar folgende
/// Kleinsignale, gleiche Ereignisse haben eine Abklingzeit.
enum FeedbackKind {
    case collectCommon, collectRare, combo, obstacle, runEnd, legendary

    var priority: Int {
        switch self {
        case .collectCommon: 2
        case .collectRare, .obstacle: 4
        case .combo: 5
        case .runEnd: 7
        case .legendary: 9
        }
    }

    var cooldownMs: Double {
        switch self {
        case .collectCommon: 55
        case .collectRare: 120
        case .combo, .obstacle: 160
        case .runEnd: 400
        case .legendary: 450
        }
    }

    /// `feedbackKindForRarity`.
    static func of(_ rarity: RarityId) -> FeedbackKind {
        switch rarity {
        case .legendary: .legendary
        case .rare, .epic: .collectRare
        default: .collectCommon
        }
    }

    /// `acceptFeedback`: Fenster, in dem ein hoeheres Ereignis niedrigere sperrt.
    static let priorityWindowMs: Double = 350
}
