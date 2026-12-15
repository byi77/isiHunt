import Foundation

/// Zahlen der Runde, die (noch) nicht in IsiHuntCore stehen.
///
/// Zwei Sorten, bewusst getrennt:
/// - `EntityRules` sind Regeln - sie stehen in TS in den Entities statt in
///   `config/`, deshalb hat Phase 1 sie nicht mitportiert. Sie gehoeren
///   spaeter ins Paket (Luecke im Bericht zu Phase 2a).
/// - `RunVisuals` ist reine Darstellung und bleibt in der App, wie es
///   `GameConfig.swift` im Paket vorsieht.
///
/// Jede Zahl nennt ihre Quelle in der Web-Version (CLAUDE.md Regel 1).
enum EntityRules {
    /// Obstacle.ts `radius = 34`.
    static let obstacleRadius: Double = 34
    /// Collectible.ts: Der Sog setzt am Rand weich ein und wird zur Figur hin
    /// staerker - `Math.pow(1 - distance / magnetRadius, 0.7)`.
    static let magnetInfluenceExponent: Double = 0.7
    /// Collectible.ts: Unter einem Pixel Abstand gibt es keine Richtung mehr.
    static let magnetMinDistance: Double = 1
    /// Player.ts `applySlow`: Ein Bremsfeld bremst hoechstens auf 30 %.
    static let slowFactorMin: Double = 0.3
    /// Player.ts `setWorldInertia`: Traegheit darf die Steuerung nie ganz nehmen.
    static let inertiaFactorMin: Double = 0.35
    /// Player.ts `move`: Exponent der Serien-Beweglichkeitsblende
    /// (`1 - exp(-dt * 5 / SERIES_AGILITY_BLEND_MS)`).
    static let agilityBlendRate: Double = 5
    /// GameScene.ts `startRun`/`countdown`: Schlusswort des Countdowns.
    static let countdownGoLabel = "LOS GEHT'S!"
    /// GameScene.ts `runCountdown`: Hinweis beim allerersten Run.
    static let firstHuntHint = "ZIEH ZUM RELIKT"
}

/// Phasers Delta-Glaettung (`TimeStep.smoothDelta`, Vorgaben ohne `fps`-Block
/// in der Spielkonfiguration). Nachgebaut, damit dieselbe Bildfolge in beiden
/// Engines dasselbe Delta an die Regeln gibt (ARCHITECTURE.md 7).
enum FrameClockConfig {
    /// `fps.min` = 5: laengere Frames gelten als Kontextverlust.
    static let maxSaneDeltaMs: Double = 1000 / 5
    /// `fps.target` = 60: Startwert des Verlaufs.
    static let targetDeltaMs: Double = 1000 / 60
    /// `fps.deltaHistory` = 10.
    static let historyLength = 10
}

enum RunVisuals {
    /// SpriteView-Ziel; iOS liefert 120 Hz nur mit
    /// `CADisableMinimumFrameDurationOnPhone` in der Info.plist.
    static let preferredFramesPerSecond = 120

    // MARK: Relikte (Collectible.ts, effectVisuals.ts)

    /// Collectible.ts `FADE_OUT_MS`.
    static let collectibleFadeOutMs: Double = 700
    /// Collectible.ts: Beim Verblassen schrumpft das Relikt auf 75 %.
    static let collectibleFadeMinScale: Double = 0.75
    /// Collectible.ts: Einblend-Tween 220 ms, `Back.Out`.
    static let collectibleSpawnPopMs: Double = 220
    /// Collectible.ts: Nullsektor-Blinken, 720-ms-Takt, unsichtbar zwischen 62 und 78 %.
    static let blinkPeriodMs: Double = 720
    static let blinkHiddenFrom: Double = 0.62
    static let blinkHiddenTo: Double = 0.78
    static let blinkHiddenAlpha: Double = 0.12
    /// `RELIC_LIFETIME_ARC`.
    static let lifetimeArcGap: Double = 15
    static let lifetimeArcWidth: Double = 2
    static let lifetimeArcAlpha: Double = 0.55
    static let lifetimeArcUrgentRatio: Double = 0.25
    static let lifetimeArcUrgentWidth: Double = 3
    static let lifetimeArcUrgentAlpha: Double = 0.9
    static let lifetimeArcRedrawStep: Double = 0.01
    /// Fang-Ausklang (Collectible.ts `collect`): 160 ms auf 1,6-fach.
    static let collectAnimMs: Double = 160
    static let collectAnimScale: Double = 1.6

    // MARK: Vorwarnung (effectVisuals.ts RARE_SPAWN_WARNING)

    static let rareWarningLeadMs: Double = 420
    /// Nahe am Rundenende bleibt wenigstens ein kurzer Fangmoment.
    static let rareWarningMinimumVisibleMs: Double = 120
    static let rareWarningStartScale: Double = 0.4
    /// Stil D: vierstrahliger Stern (die Textur laeuft weich aus, daher
    /// groesser als der fruehere Punkt mit 12).
    static let rareWarningStarSize: Double = 36
    static let rareWarningRingAlpha: Double = 0.7

    // MARK: Figur

    static let playerRadiusRingAlpha: Double = 0.3
    /// Player.ts: Fokusring `collectRadius + 16`, Farbe 0xffd479.
    static let comboRingOffset: Double = 16
    static let comboRingColor: UInt32 = 0xffd479
    static let comboRingWidth: Double = 4
    static let comboRingAlpha: Double = 0.75

    // MARK: Text und HUD

    /// GameScene.ts Countdown-Tween: von 1,6-fach in 260 ms auf 1.
    static let countdownPopScale: Double = 1.6
    static let countdownPopMs: Double = 260
    static let countdownFadeDelayMs: Double = 200
    static let countdownFadeMs: Double = 300
    /// `SERIES_HOLD_VISUALS.labelOffsetY` - unter dem Punkte-Label.
    static let seriesHoldLabelOffsetY: Double = 28
    static let floatingRise: Double = 60
    static let floatingMs: Double = 600
    /// `FINAL_SECONDS.thresholdMs` - ab hier ist der Timer rot.
    static let finalSecondsMs: Double = 10_000
    /// HudScene.ts: Warnung, wenn das Serienfenster unter ein Viertel faellt.
    static let comboWarnRatio: Double = 0.25
    static let comboWarnMinSeries = 4
    /// `SCENE_TRANSITION.runEndLingerMs` - der letzte Fang klingt aus.
    static let runEndLingerMs: Double = 450

    // MARK: Messung

    /// Ruckler = Frame laenger als das 1,5-Fache des Medians (FrameRateMeter.ts).
    static let hitchFactor: Double = 1.5
    static let p95Quantile: Double = 0.95
}

/// Lage der HUD-Zeilen in Spielkoordinaten (y nach unten, wie in TS). Der
/// HUD-Streifen ist `GameConfig.playfieldPaddingTop` hoch; darunter beginnt
/// das Spielfeld.
enum HudLayout {
    static let scoreY: Double = 58
    static let seriesY: Double = 118
    static let barY: Double = 146
    /// Zeitlinie unter der Kopfzeile; tief genug, dass der Pausenknopf
    /// (oben mittig) sie nicht verdeckt.
    static let timerBarOffsetY: Double = 38
    static let comboBarWidth: Double = 220
    static let scoreFontSize: Double = 44
    static let timerFontSize: Double = 40
    static let seriesFontSize: Double = 26
    static let countdownFontSize: Double = 120
    static let countdownGoFontSize: Double = 80
    static let hintFontSize: Double = 28
    /// GameScene.ts: Erstlauf-Hinweis 66 px unter der Countdown-Zahl, blendet in 450 ms aus.
    static let hintOffsetY: Double = 66
    static let hintFadeMs: Double = 450
    static let floatingFontSize: Double = 32
    static let floatingCritFontSize: Double = 44
    static let floatingSmallFontSize: Double = 24
    /// Stil D: leichte Sperrung der Serienzeile.
    static let seriesKern: Double = 1.5
}

/// `SERIES_SHIELD_VISUALS` (effectVisuals.ts): Ring um die Figur, solange die
/// aus der Endlos-Vorrunde mitgenommene Serie geschuetzt ist.
enum SeriesShieldStyle {
    /// Ringradius relativ zum Fangradius, am Anfang und am Ende des Schutzes.
    static let radiusStart: Double = 1.35
    static let radiusEnd: Double = 1.05
    static let lineWidth: Double = 4
    static let alphaMin: Double = 0.35
    static let alphaMax: Double = 0.9
    /// Letzte Sekunde: der Ring flackert, damit sein Ende nicht ueberrascht.
    static let blinkBelowRatio: Double = 0.34
    static let blinkPeriodMs: Double = 160
    static let fillAlpha: Double = 0.08
}

/// Zeile unter der Serie: Runde und Ziel (Endlos), Tageslauf, Duell -
/// HudScene.ts `worldText`/`targetText` in einer Zeile.
enum HudCaptionStyle {
    static let y: Double = 162
    static let fontSize: Double = 17
    static let kern: Double = 1.5
    static let alpha: Double = 0.85
}

/// Schalter, die nur der Debug-Build fuer Tests im Simulator kennt.
enum DebugTuning {
    /// Obergrenze fuer `ISIHUNT_TIMESCALE`. Jeder Faktor kostet so viele
    /// Regelschritte je Frame; bei 20 dauert eine 90-Sekunden-Runde rund
    /// 4,5 Sekunden Wanduhr.
    static let maxTimeScale = 20
}
