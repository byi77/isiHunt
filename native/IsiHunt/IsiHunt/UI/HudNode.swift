import IsiHuntCore
import SpriteKit

/// Das Run-HUD - die Teile von `src/scenes/HudScene.ts`, die die Runde
/// braucht: Punkte, Restzeit mit Linie, Serie mit Multiplikator und
/// Serienfenster.
///
/// Stil D: duenne, runde Systemschrift (SF Pro Rounded), Punkte links, Zeit
/// rechts, "SERIE n · ×m" mittig mit Schein in der Polarlichtfarbe der Welt,
/// darunter leuchtende Haarlinien statt Balken.
///
/// In TS ist das HUD eine eigene Scene und hoert auf den EventBus. Hier ruft
/// die GameScene die Methoden direkt: Es gibt genau einen Absender, und ein
/// Bus ohne zweiten Hoerer waere Umweg ohne Nutzen. Das gilt auch fuer die
/// Live-Zeilen des Online-Duells (Phase 5b): Die Szene liest sie aus der
/// Session und reicht sie hierher - wieder genau ein Absender.
@MainActor
final class HudNode: SKNode {
    private let scoreLabel = RoundedText.label()
    private let timerLabel = RoundedText.label()
    private let seriesLabel = RoundedText.label()
    private let seriesGlow = SKSpriteNode(texture: Textures.glow)
    private let timerLine: SKSpriteNode
    private let timerGlow = SKSpriteNode(texture: Textures.glow)
    private let comboLine: SKSpriteNode
    private let accent: UInt32
    private let ink = UIColor(hex: PaletteHex.ink, alpha: HudStyle.textAlpha)

    private var holdProgress = 0
    private var rescueReady = false
    private var combo = 0
    private var multiplier = 1.0
    private var comboWarning = false
    private var shownSeconds = -1
    private var timerCritical = false
    /// Online-Duell: eine Zeile je Gegner, erst sichtbar mit seinem ersten Stand.
    private var opponentLabels: [SKLabelNode] = []
    private var shownOpponentLines: [DuelHudLine] = []
    private let space: GameSpace

    /// - Parameters:
    ///   - accent: Polarlichtfarbe der Welt (Stil D) - Sternenweide ergibt das
    ///     abgenommene Tuerkis.
    ///   - caption: Modus-Zeile unter der Serie ("RUNDE 2 · ... · ZIEL 1.900",
    ///     "TAGESLAUF"); Solo zeigt keine.
    init(space: GameSpace, accent: UInt32, caption: String? = nil) {
        self.accent = accent
        self.space = space
        let playWidth = space.width - GameConfig.playfieldPaddingX * 2
        timerLine = SKSpriteNode(color: UIColor(hex: accent),
                                 size: CGSize(width: playWidth, height: HudStyle.lineHeight))
        comboLine = SKSpriteNode(color: UIColor(hex: accent),
                                 size: CGSize(width: HudLayout.comboBarWidth, height: HudStyle.lineHeight))
        super.init()

        let left = GameConfig.playfieldPaddingX
        let right = space.width - GameConfig.playfieldPaddingX

        scoreLabel.horizontalAlignmentMode = .left
        scoreLabel.position = space.scenePoint(left, HudLayout.scoreY)
        timerLabel.horizontalAlignmentMode = .right
        timerLabel.position = space.scenePoint(right, HudLayout.scoreY)

        // Zeitlinie ueber die ganze Spielfeldbreite, schrumpft zur Mitte.
        timerLine.position = space.scenePoint(space.width / 2, HudLayout.scoreY + HudLayout.timerBarOffsetY)
        timerGlow.size = CGSize(width: playWidth, height: HudStyle.lineGlowHeight)
        timerGlow.position = timerLine.position
        timerGlow.color = UIColor(hex: accent)
        timerGlow.colorBlendFactor = 1
        timerGlow.blendMode = .add
        timerGlow.alpha = HudStyle.lineGlowAlpha

        seriesLabel.position = space.scenePoint(space.width / 2, HudLayout.seriesY)
        seriesGlow.size = CGSize(width: HudStyle.seriesGlowWidth, height: HudStyle.seriesGlowHeight)
        seriesGlow.position = seriesLabel.position
        seriesGlow.color = UIColor(hex: accent)
        seriesGlow.colorBlendFactor = 1
        seriesGlow.blendMode = .add
        seriesGlow.alpha = HudStyle.seriesGlowAlpha

        comboLine.anchorPoint = CGPoint(x: 0, y: 0.5)
        comboLine.position = space.scenePoint(space.width / 2 - HudLayout.comboBarWidth / 2, HudLayout.barY)
        comboLine.alpha = 0

        for child in [timerGlow, seriesGlow, scoreLabel, timerLabel, seriesLabel, timerLine, comboLine] as [SKNode] {
            addChild(child)
        }
        if let caption {
            let label = RoundedText.label()
            RoundedText.set(label, caption, size: HudCaptionStyle.fontSize, weight: .medium,
                            color: UIColor(hex: PaletteHex.gold, alpha: HudCaptionStyle.alpha),
                            kern: HudCaptionStyle.kern)
            label.position = space.scenePoint(space.width / 2, HudCaptionStyle.y)
            addChild(label)
        }
        setScore(0)
        setCombo(combo: 0, multiplier: 1, holdProgress: 0, rescueReady: false)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("nur aus Code") }

    func setScore(_ score: Int) {
        RoundedText.set(scoreLabel, GermanNumber.int(score), size: HudLayout.scoreFontSize, weight: .light, color: ink)
    }

    /// HudScene.ts `onTimer`: ganze Sekunden aufgerundet, rot ab der Schlussphase.
    func setTimer(remainingMs: Double, totalMs: Double) {
        let seconds = Int((remainingMs / 1000).rounded(.up))
        let critical = remainingMs <= RunVisuals.finalSecondsMs
        if seconds != shownSeconds || critical != timerCritical {
            shownSeconds = seconds
            let color = critical ? UIColor(hex: PaletteHex.danger) : ink
            RoundedText.set(timerLabel, "\(seconds)s", size: HudLayout.timerFontSize, weight: .light, color: color)
        }
        let ratio = totalMs > 0 ? PhaserMath.clamp(remainingMs / totalMs, 0, 1) : 0
        timerLine.xScale = ratio
        timerGlow.xScale = ratio
        if critical != timerCritical {
            timerCritical = critical
            let color = UIColor(hex: critical ? PaletteHex.danger : accent)
            timerLine.color = color
            timerGlow.color = color
        }
    }

    /// HudScene.ts `onCombo`: Serie mit weissen Teilstufen als Nachkomma,
    /// Stern bei bereitstehender Wiedergeburt.
    func setCombo(combo: Int, multiplier: Double, holdProgress: Int, rescueReady: Bool) {
        self.combo = combo
        self.multiplier = multiplier
        self.holdProgress = holdProgress
        self.rescueReady = rescueReady
        drawSeries()
    }

    private func drawSeries() {
        let value = ScoreRules.seriesDisplayValue(combo: Swift.max(0, combo), holdProgress: holdProgress)
        let text = "SERIE \(GermanNumber.upToOne(value)) \u{00B7} \u{00D7}\(GermanNumber.upToTwo(multiplier))"
            + (rescueReady ? " \u{2605}" : "")
        let color = UIColor(hex: comboWarning ? PaletteHex.danger : accent)
        RoundedText.set(seriesLabel, text, size: HudLayout.seriesFontSize, weight: .regular, color: color,
                        kern: HudLayout.seriesKern)
    }

    /// HudScene.ts `renderOpponentLive`: links unter der Modus-Zeile, damit die
    /// Gegner nicht mit Serie und eigenem Punktestand konkurrieren. Aussteiger
    /// und Verbindungsverlust in Warnfarbe, alles andere gedaempft. Neu
    /// gesetzt wird nur, was sich geaendert hat - Text kostet hier mehr als
    /// der Vergleich.
    func setOpponentLines(_ lines: [DuelHudLine]) {
        guard lines != shownOpponentLines else { return }
        shownOpponentLines = lines
        while opponentLabels.count < lines.count {
            let label = RoundedText.label()
            label.horizontalAlignmentMode = .left
            label.position = space.scenePoint(
                GameConfig.playfieldPaddingX,
                DuelHudStyle.firstLineY + Double(opponentLabels.count) * DuelHudStyle.lineSpacing)
            addChild(label)
            opponentLabels.append(label)
        }
        for (index, label) in opponentLabels.enumerated() {
            guard lines.indices.contains(index) else {
                label.isHidden = true
                continue
            }
            let line = lines[index]
            let color = line.isWarning
                ? UIColor(hex: PaletteHex.danger) : UIColor(hex: PaletteHex.inkDim, alpha: DuelHudStyle.textAlpha)
            RoundedText.set(label, line.text, size: DuelHudStyle.fontSize, weight: .medium, color: color)
            label.isHidden = false
        }
    }

    /// Multiplikatorstufe erreicht: kurzer Puls der Serienzeile samt Schein.
    func pulseMultiplier() {
        let half = EffectStyle.multiplierPulseMs / 2000
        let up = SKAction.scale(to: EffectStyle.multiplierPulseScale, duration: half)
        up.timingMode = .easeOut
        let down = SKAction.scale(to: 1, duration: half)
        down.timingMode = .easeIn
        for node in [seriesLabel, seriesGlow] as [SKNode] {
            node.removeAllActions()
            node.setScale(1)
            node.run(.sequence([up, down]))
        }
    }

    /// HudScene.ts `onComboWindow`: Ohne laufendes Fenster verschwindet die
    /// Linie ganz; kurz vor dem Ablauf einer echten Serie wird sie rot.
    func setComboWindow(ratio: Double) {
        comboLine.xScale = PhaserMath.clamp(ratio, 0, 1)
        comboLine.alpha = ratio > 0 ? 1 : 0
        let warn = ratio > 0 && ratio <= RunVisuals.comboWarnRatio && combo >= RunVisuals.comboWarnMinSeries
        if warn == comboWarning { return }
        comboWarning = warn
        let color = UIColor(hex: warn ? PaletteHex.danger : accent)
        comboLine.color = color
        seriesGlow.color = color
        drawSeries()
    }
}

/// Zeichenreihenfolge (ARCHITECTURE.md 9.1, `src/ui/depth.ts` sinngemaess).
enum ZLayer {
    static let backdrop: CGFloat = -10
    static let obstacle: CGFloat = 5
    static let warning: CGFloat = 6
    static let collectible: CGFloat = 8
    static let player: CGFloat = 10
    static let floating: CGFloat = 50
    /// Dunkle Blende hinter dem HUD (Stil D) - ueber dem Spielfeld, unter der Schrift.
    static let hudFade: CGFloat = 99
    static let hud: CGFloat = 100
    static let overlay: CGFloat = 200
}
