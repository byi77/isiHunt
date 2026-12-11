import Foundation
import IsiHuntCore

/// Zahlen der Modus-Seiten (Endlos, Tageslauf, Duell), des Checkpoints und
/// des Duellergebnisses im Stil D. Glas, Schrift und Abstaende kommen aus
/// `MenuStyle`/`PageStyle`; hier steht nur, was diese Seiten zusaetzlich
/// brauchen (CLAUDE.md Regel 1).
enum ModeStyle {
    /// GameScene.ts Checkpoint: Abdunklung 0x050914 mit 0,82.
    static let shadeAlpha: Double = 0.82
    static let checkpointMaxWidth: Double = 380
    /// Luft zwischen Talentwahl und "Serie beenden" - gegen den verrutschten Daumen.
    static let exitGap: Double = 10
    static let bulletSize: Double = 5

    // Talentvergabe vor dem Bot-Duell (talentDraft.ts)
    static let draftRowSpacing: Double = 8
    static let draftNameSize: Double = 15
    static let draftDetailSize: Double = 12
    static let draftRankSize: Double = 14
    static let draftRankWidth: Double = 54
    static let stepperSize: Double = 44
    static let stepperIconSize: Double = 16
    /// Takt der Restzeit-Anzeige (ChallengeScene.ts: 250-ms-Timer).
    static let draftTickSec: Double = 0.25

    // Gegnerwahl (DuelSelectScene.ts)
    static let opponentSpacing: Double = 6

    // Checkpoint (GameScene.ts `showEndlessCheckpoint`) im Stil D
    static let checkpointScoreSize: Double = 44
    static let checkpointSpacing: Double = 12
    static let talentTileIconSize: Double = 40
    static let talentTileSymbolSize: Double = 17
    static let talentTileSpacing: Double = 8
    static let talentTileNameSize: Double = 16
    static let talentTileDetailSize: Double = 12
    /// Der Rang-Zuwachs leuchtet in Gold - er ist das, was man waehlt.
    static let talentTileStrokeAlpha: Double = 0.45
    /// Sekundaerknopf "Serie beenden": leise und ohne Fuellung, damit er neben der
    /// Talentwahl nicht wie eine gleichwertige Wahl wirkt.
    static let quietActionHeight: Double = 44
    static let quietActionTextSize: Double = 13.5
    static let quietActionAlpha: Double = 0.8
}

/// Zahlen des Ergebnisbildschirms (Solo, Endlos, Tageslauf, Bot-Duell) und
/// der Pause im Stil D. Glas und Schrift wie in `MenuStyle`/`PageStyle`.
enum ResultStyle {
    /// Planet und Schiff der gespielten Welt ueber der Punktzahl.
    static let heroHeight: Double = 150
    static let compactHeroHeight: Double = 96
    /// Die Kulisse wird nach unten dunkler: oben soll der Planet leuchten,
    /// unten muss kleiner Text auf den Karten lesbar bleiben.
    static let stageDimTopAlpha: Double = 0.1
    static let stageDimBottomAlpha: Double = 0.6

    static let worldNameSize: Double = 24
    static let headerSpacing: Double = 4
    static let sectionSpacing: Double = 12

    /// Hero-Zahl: gross, golden, mit Schein - wie der Jagd-Knopf.
    static let scoreSize: Double = 64
    static let compactScoreSize: Double = 52
    static let scoreGlowRadius: Double = 18
    static let scoreGlowAlpha: Double = 0.55
    /// Dunkler Schatten unter der Zahl, damit sie vor dem Polarlicht steht.
    static let scoreShadowRadius: Double = 6
    static let scoreShadowAlpha: Double = 0.6
    static let scoreCaptionSize: Double = 11
    /// Sieg/Niederlage im Duell statt einer Zahl.
    static let verdictSize: Double = 50
    static let compactVerdictSize: Double = 42
    static let verdictKern: Double = 3

    /// Pille unter der Hero-Zahl ("NEUER BESTWERT").
    static let pillHeight: Double = 30
    static let pillPadding: Double = 14
    static let pillTextSize: Double = 13
    static let pillFillAlpha: Double = 0.18

    /// Kacheln in einer Karte (XP, Coins, Relikte ...).
    static let tileSpacing: Double = 8
    static let tilePadding: Double = 10
    static let tileCornerRadius: Double = 14
    static let tileFillAlpha: Double = 0.06
    static let tileValueSize: Double = 20
    static let tileLabelSize: Double = 10
    static let tileIconSize: Double = 13
    static let rowValueSize: Double = 14
    static let rowLabelSize: Double = 14
    static let rowDetailSize: Double = 11.5
    static let levelBadgeSize: Double = 34
    static let levelBarHeight: Double = 7
    static let iconBadgeSize: Double = 32
    static let iconBadgeSymbolSize: Double = 14
    static let frameStatsAlpha: Double = 0.5
    static let frameStatsSize: Double = 10

    /// Duell: Spalte des Siegers leuchtet.
    static let versusScoreSize: Double = 26
    static let versusLabelSize: Double = 12
    static let versusTextSize: Double = 12
    static let versusSpacing: Double = 6
    static let versusMarkSize: Double = 13
    static let winnerFillAlpha: Double = 0.14
    static let winnerStrokeAlpha: Double = 0.6
    static let winnerGlowRadius: Double = 10
    static let winnerGlowAlpha: Double = 0.35

    /// Goldener Hauptknopf der Ergebnisseite ("Nochmal", "Rematch").
    static let goldTextSize: Double = 18
    static let goldKern: Double = 2
    static let goldIconSize: Double = 15
    static let goldCornerRadius: Double = 18
    static let buttonSpacing: Double = 10
    /// Weicher Auslauf der Liste ueber den festen Knoepfen.
    static let scrollFadeHeight: Double = 24

    /// Abdunklung hinter Checkpoint und Pause: Unschaerfe durch das Material,
    /// darueber Schwarz - die Runde bleibt erkennbar, stoert aber nicht.
    static let overlayShadeAlpha: Double = 0.3
    static let overlayTitleSize: Double = 26
    static let overlayTitleKern: Double = 2
    static let overlayMaxWidth: Double = 380
    static let pauseTalentSize: Double = 12.5
}

/// SF-Symbol je Talent fuer Checkpoint und Pause. Reine Darstellung - der
/// Core kennt keine Symbole.
enum TalentGlyph {
    static func symbol(_ id: TalentId) -> String {
        switch id {
        case .reach: "circle.dashed"
        case .swiftness: "hare.fill"
        case .magnetism: "dot.radiowaves.left.and.right"
        case .endurance: "timer"
        case .focus: "scope"
        case .prospector: "diamond.fill"
        case .insight: "lightbulb.fill"
        case .fortune: "star.circle.fill"
        case .resonance: "waveform"
        case .shield: "shield.fill"
        case .luck: "dice.fill"
        }
    }
}
