import Foundation

/// Zahlen des Hauptmenues im Stil D (ADR-0044, Phase 3 aus ADR-0043).
///
/// Reine Darstellung wie `DeepSeaStyle.swift`: Abstaende, Groessen, Farben
/// und Zeiten des Menues stehen hier und nicht in der View, damit man sie am
/// Geraet nachstimmen kann, ohne Layoutcode zu lesen (CLAUDE.md Regel 1).

// MARK: Szene hinter dem Menue

enum MenuSceneStyle {
    /// Das Menue braucht keine 120 Hz - die Kulisse treibt nur langsam.
    static let preferredFramesPerSecond = 60
    /// Weltplanet im Blickfeld: Durchmesser als Anteil der kleineren Seite des
    /// freien Bereichs, den SwiftUI dafuer laesst.
    static let planetFillFraction: Double = 0.86
    /// Obergrenze als Anteil der Szenenbreite - auf hohen Geraeten soll der
    /// Planet nicht seitlich aus dem Bild ragen.
    static let planetMaxWidthFraction: Double = 0.74
    static let planetAlpha: Double = 0.96
    static let planetSpinPerSecond: Double = 0.012
    /// Atmosphaerenschein und weiter, schwacher Hof um den Planeten.
    static let atmosphereScale: Double = 1.5
    static let atmosphereAlpha: Double = 0.42
    static let haloScale: Double = 2.6
    static let haloAlpha: Double = 0.16
    /// Geneigter Orbitring um den Planeten (wie bei den Relikten, nur gross).
    static let orbitScale: Double = 1.32
    static let orbitSquash: Double = 0.24
    static let orbitTiltRad: Double = -0.26
    static let orbitAlpha: Double = 0.5
    /// Schiff: Vergroesserung gegenueber der Runde und Renderaufloesung, damit
    /// es trotz Vergroesserung scharf bleibt (ShipStyle.renderOversample).
    static let shipScale: Double = 1.7
    static let shipRenderOversample: Double = 4
    /// Lage des Schiffs relativ zur Planetenmitte, Anteil des Durchmessers
    /// (positiv = unterhalb, Spielkoordinaten).
    static let shipOffsetY: Double = 0.2
    /// Gedachter Flug: Vorwaertstempo und seitliches Weben in Spielpixeln/s -
    /// nur damit Kurs, Flamme und Spur arbeiten; das Schiff selbst bleibt fast
    /// am Platz.
    static let shipCruiseSpeed: Double = 340
    static let shipWeaveSpeed: Double = 150
    static let shipWeavePeriodMs: Double = 5200
    /// Tatsaechliche Auslenkung des Schiffs (Spielpixel).
    static let shipSwayDistance: Double = 16
    static let shipBobDistance: Double = 7
    static let shipBobPeriodMs: Double = 3100
    /// Die Spur treibt mit diesem Anteil des Vorwaertstempos nach unten.
    static let trailDriftFactor: Double = 1
    /// Dunkler Bildrand, damit die Glasflaechen am Rand nicht im Polarlicht
    /// verschwimmen.
    static let vignetteAlpha: Double = 0.55
    /// Weltwechsel: Ueberblendung und Einwachsen des neuen Planeten.
    static let worldFadeSec: Double = 0.45
    static let worldPlanetStartScale: Double = 0.92
    /// Planet und Schiff beim Seitenwechsel aus- und wieder einblenden.
    static let heroFadeSec: Double = 0.3
    /// Ab dieser Verschiebung (Szenenpunkte) gilt eine neue Planetenflaeche
    /// als Ortswechsel und wird eingeblendet - kleinere Aenderungen (Drehung
    /// der Statusleiste, Rundungen) folgen still.
    static let heroRelayoutThreshold: Double = 12
}

// MARK: SwiftUI-Flaechen

enum MenuStyle {
    /// Unter dieser Hoehe (Punkte) rueckt das Menue enger zusammen - iPhone SE
    /// und mini.
    static let compactHeight: Double = 720

    static let horizontalPadding: Double = 18
    static let sectionSpacing: Double = 14
    static let compactSectionSpacing: Double = 9
    static let topPadding: Double = 6
    static let bottomPadding: Double = 6

    /// Glasflaechen: Ecken, Abdunklung ueber dem Material, Lichtkante.
    static let panelCornerRadius: Double = 22
    static let panelTintAlpha: Double = 0.42
    static let edgeTopAlpha: Double = 0.34
    static let edgeBottomAlpha: Double = 0.05
    static let edgeWidth: Double = 1
    /// Schwacher Glanz in der oberen Haelfte der Glasflaeche.
    static let sheenAlpha: Double = 0.07
    static let panelShadowAlpha: Double = 0.45
    static let panelShadowRadius: Double = 18
    static let panelShadowY: Double = 8

    /// Mindestgroesse jedes Tippziels (Apple HIG).
    static let minTouchTarget: Double = 44

    // Kopfzeile
    static let headerHeight: Double = 58
    static let levelRingSize: Double = 40
    static let levelRingWidth: Double = 3.5
    static let xpBarHeight: Double = 5
    static let chipHeight: Double = 44
    static let chipSpacing: Double = 8

    // Wortmarke
    static let titleSize: Double = 46
    static let compactTitleSize: Double = 36
    static let titleKern: Double = -0.5
    static let taglineSize: Double = 11
    static let taglineKern: Double = 4
    static let titleGlowRadius: Double = 16
    static let titleGlowAlpha: Double = 0.55

    // Arena mit Stufenwahl
    static let arrowSize: Double = 46
    static let arrowIconSize: Double = 17
    static let worldNameSize: Double = 26
    static let compactWorldNameSize: Double = 22
    static let worldDetailSize: Double = 13
    /// Eigenheit, Bonus und Hindernis passen auf schmalen Geraeten nicht in
    /// eine Zeile; abgeschnitten waere schlimmer als zwei Zeilen.
    static let worldDetailLines = 2
    static let lockIconSize: Double = 11
    static let minHeroHeight: Double = 150

    // Tagesauftraege
    static let missionCheckSize: Double = 15
    static let missionRowSpacing: Double = 6
    static let missionTextSize: Double = 12.5
    static let missionCoinSize: Double = 11.5

    // Zielkarten (Endlos, Talente, Tageslauf)
    static let goalIconSize: Double = 38
    static let goalTitleSize: Double = 15
    static let goalDetailSize: Double = 12.5
    static let goalPadding: Double = 13

    // JAGD
    static let huntHeight: Double = 66
    static let compactHuntHeight: Double = 58
    static let huntCornerRadius: Double = 24
    static let huntTextSize: Double = 25
    static let huntKern: Double = 5
    static let huntGlowRadius: Double = 22
    static let huntGlowMinAlpha: Double = 0.35
    static let huntGlowMaxAlpha: Double = 0.7
    static let huntPulseSec: Double = 1.8
    static let huntPressedScale: Double = 0.97

    // Zweite Reihe und Leiste
    static let secondaryHeight: Double = 50
    static let secondaryTextSize: Double = 15
    static let tabBarHeight: Double = 62
    static let tabIconSize: Double = 19
    static let tabTextSize: Double = 10.5
    static let badgeSize: Double = 17
    static let badgeTextSize: Double = 10
    /// Knoepfe ohne Ziel ("kommt bald", Einstellungen): noch lesbar, aber
    /// sichtbar zurueckgenommen.
    static let pendingAlpha: Double = 0.78
    static let soonTagSize: Double = 9
    static let soonTagKern: Double = 1.2

    // Glaspille fuer kurze Hinweise
    static let toastTextSize: Double = 14
    static let toastHeight: Double = 44

    // Schrift und Feinheiten
    static let profileNameSize: Double = 15
    static let xpTextSize: Double = 10.5
    static let chipIconSize: Double = 12
    static let chipTextSize: Double = 14
    static let chipMinWidth: Double = 74
    static let eyebrowSize: Double = 9.5
    static let eyebrowKern: Double = 1.6
    static let goalSymbolSize: Double = 16
    static let goalSpacing: Double = 12
    static let huntIconSize: Double = 20
    static let huntEdgeTopAlpha: Double = 0.9
    static let huntEdgeBottomAlpha: Double = 0.1
    static let huntEdgeWidth: Double = 1.2
    static let secondaryIconSize: Double = 13
    static let secondaryCornerRadius: Double = 16
    static let tabIconBox: Double = 22
    static let badgeOffsetX: Double = 0.7
    static let badgeOffsetY: Double = 0.45
    static let toastPadding: Double = 18
    /// Abstand des Hinweises vom oberen Rand der sicheren Zone - knapp unter
    /// der Profilkarte.
    static let toastTopOffset: Double = 78
    static let toastStartScale: Double = 0.9
    static let worldNameGlowAlpha: Double = 0.5
    static let worldNameGlowRadius: Double = 10

    // Abstaende und Deckkraft, die sich mehrere Bausteine teilen
    static let tightSpacing: Double = 2
    static let lineSpacing: Double = 4
    static let chipStackSpacing: Double = 6
    static let innerSpacing: Double = 10
    static let profileLeadingPadding: Double = 8
    static let profileTrailingPadding: Double = 12
    static let dimTextAlpha: Double = 0.75
    static let subtitleAlpha: Double = 0.85
    static let taglineAlpha: Double = 0.7
    static let trackAlpha: Double = 0.12
    static let accentFillAlpha: Double = 0.14
    static let accentStrokeAlpha: Double = 0.35
    static let accentGlowAlpha: Double = 0.7
    static let disabledAlpha: Double = 0.25
    static let smallGlowRadius: Double = 4
    static let minTextScale: Double = 0.8
    static let ringTextMinScale: Double = 0.6
    /// Ring beginnt oben (12 Uhr).
    static let ringStartDegrees: Double = -90
    static let pressedDarken: Double = -0.04

    /// Uebergaenge in SwiftUI.
    static let pressSpring: Double = 0.25
    static let worldChangeSec: Double = 0.3
}

/// Farben des Menues, soweit sie nicht aus der Welt kommen.
enum MenuPalette {
    /// Goldener Hauptknopf: Verlauf oben/unten, Schrift, Lichtkante.
    static let huntTop: UInt32 = 0xfff3c8
    static let huntMid: UInt32 = 0xffd46b
    static let huntBottom: UInt32 = 0xf0a63a
    static let huntInk: UInt32 = 0x2a1a04
    static let huntGlow: UInt32 = 0xffc35a
    /// Muenzen und Talentpunkte in der Kopfzeile.
    static let coin: UInt32 = 0xffd479
    static let talent: UInt32 = 0xb98cff
    static let star: UInt32 = 0xffd479
    static let starEmpty: UInt32 = 0x8a96b0
    static let shadow: UInt32 = 0x000000
}
