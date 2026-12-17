import IsiHuntCore

/// Zahlen des nativen Stils D "Tiefsee mit echten Planeten" (ART_STYLE.md,
/// Abschnitt "Nativer Stil D", ADR-0044).
///
/// Reine Darstellung - deshalb in der App und nicht im Paket. Die Regeln
/// (Radien, Lebensdauer, Serie) kommen weiter aus IsiHuntCore; hier steht nur,
/// wie sie aussehen. Jede Zahl, die man am Geraet nachstimmen will, steht
/// hier statt in den Nodes (CLAUDE.md Regel 1).

// MARK: Planetenbilder

/// Die gemalten Planeten aus `Resources/Planets/planet-*.webp`. Glutnebel
/// zeigte nur eine Weltkulisse und entfiel mit der Arena (ADR-0052).
enum PlanetImage: String, CaseIterable {
    case sternenweide, eisring, nullsektor, sonnenkrone

    var fileName: String { "planet-\(rawValue)" }

    /// Lage der Planetenscheibe im Bild, in Texturkoordinaten (y nach oben).
    /// Gemessen am Alphakanal (Deckkraft > 250 auf der Mittelachse, 256er
    /// Bilder): Ringe und Schein liegen ausserhalb und werden vom Shader
    /// abgeschnitten - sonst liefe der gemalte Ring mit der Oberflaeche um.
    var disc: (centerX: Double, centerY: Double, radius: Double) {
        switch self {
        case .sternenweide: (0.502, 0.516, 0.86)
        case .eisring: (0.498, 0.52, 0.78)
        case .nullsektor: (0.512, 0.506, 0.86)
        case .sonnenkrone: (0.494, 0.506, 0.85)
        }
    }
}

/// Farbabstufung eines Planetenbilds, einmal beim Laden gerechnet (CoreImage),
/// nie pro Frame.
struct PlanetGrade: Equatable {
    let saturation: Double
    let brightness: Double
    let contrast: Double
    /// Farbtondrehung in Bogenmass.
    let hueShift: Double

    static let none = PlanetGrade(saturation: 1, brightness: 0, contrast: 1, hueShift: 0)
}

/// Seltenheit -> Planetentyp (ADR-0044). Die drei unteren Stufen teilen sich
/// das Sternenweide-Bild und unterscheiden sich durch die Abstufung, die drei
/// oberen sind eigene Welten - Seltenheit ist damit an der Form lesbar, nicht
/// nur an der Farbe (Design-Review 28.10.2026, "Seltenheit ohne Farbe").
enum RelicPlanets {
    static func image(_ rarity: RarityId) -> PlanetImage {
        switch rarity {
        case .poor, .common, .uncommon: .sternenweide
        case .rare: .eisring
        case .epic: .nullsektor
        case .legendary: .sonnenkrone
        }
    }

    static func grade(_ rarity: RarityId) -> PlanetGrade {
        switch rarity {
        // Entsaettigt, flau und abgedunkelt: "schlicht" soll wie Geroell wirken
        // und neben dem hellen "gewoehnlich" sichtbar zuruecktreten.
        case .poor: PlanetGrade(saturation: 0.05, brightness: -0.1, contrast: 0.7, hueShift: 0)
        // Hell und fast weiss - passend zur weissen Seltenheitsfarbe.
        case .common: PlanetGrade(saturation: 0.15, brightness: 0.24, contrast: 0.95, hueShift: 0)
        // Ins Gruene gedreht und gesaettigt.
        case .uncommon: PlanetGrade(saturation: 1.6, brightness: 0.02, contrast: 1.05, hueShift: -0.75)
        case .rare, .epic, .legendary: .none
        }
    }
}

// MARK: Seltenheitsfarben

/// Anzeigefarben des Stils D fuer Schein, Ringe, Monde und Boegen.
///
/// Weicher und leuchtender als die kanonischen WoW-Farben in IsiHuntCore
/// (`RarityDef.color`): So stand es in der Vorschau D, und so hat der Nutzer
/// sie am 2026-12-10 abgenommen (ADR-0044). Die Kerndaten bleiben unberuehrt -
/// das Web und die Regeln sprechen weiter mit den kanonischen Werten.
enum RarityDisplay {
    static func color(_ rarity: RarityId) -> UInt32 {
        switch rarity {
        case .poor: 0xb8c2cc
        case .common: 0xffffff
        case .uncommon: 0x3dffa0
        case .rare: 0x3aa8ff
        case .epic: 0xb45cff
        case .legendary: 0xffa02e
        }
    }

    /// Schlicht und gewoehnlich liegen farblich nah beieinander (Grau gegen
    /// Weiss). Der gedaempfte Schein haelt "schlicht" zusaetzlich zur dunklen
    /// Planetenabstufung sichtbar zurueck.
    static func glowFactor(_ rarity: RarityId) -> Double {
        rarity == .poor ? 0.55 : 1
    }
}

// MARK: Relikte

enum RelicStyle {
    /// Durchmesser des Atmosphaerenscheins als Vielfaches des Radius.
    static let glowScale: Double = 3.1
    static let glowAlpha: Double = 0.55
    /// Orbitring: Halbachse als Vielfaches des Radius, Stauchung und Neigung.
    static let orbitRadiusScale: Double = 1.42
    static let orbitSquash: Double = 0.32
    static let orbitTiltRad: Double = -0.38
    static let orbitAlpha: Double = 0.75
    /// Linienstaerke des Rings in Texturpixeln bei 256er Ringtextur.
    static let orbitLineFraction: Double = 0.018
    /// Monde: Durchmesser und Umlaufzeit; jede Stufe ein Mond mehr
    /// (Anzahl = Seltenheitsindex, schlicht hat keinen).
    static let moonDiameter: Double = 9
    static let moonGlowDiameter: Double = 22
    static let moonOrbitPeriodMs: Double = 2600
    /// Oberflaechenumlauf: Kachelbreiten je Sekunde (1 = einmal ganz herum).
    static let surfaceSpinPerSecond: Double = 0.05
    /// Seltenere Planeten drehen schneller - sie sind auch schneller unterwegs.
    static let surfaceSpinPerRarityStep: Double = 0.015
    /// Legendaer: Strahlenkranz.
    static let coronaScale: Double = 3.6
    static let coronaAlpha: Double = 0.55
    static let coronaSpinRadPerSecond: Double = 0.35
    static let coronaRayCount = 12
    /// Restzeitbogen als Textur: Radius-Abstand und Linienstaerken wie
    /// `RELIC_LIFETIME_ARC` (RunVisuals), hier nur die Texturaufloesung.
    static let arcTextureSize: Double = 256
}

/// Planetenshader: Licht von links oben, Terminator, Randlicht.
enum PlanetShading {
    /// Lichtrichtung (normiert im Shader).
    static let lightX: Double = -0.55
    static let lightY: Double = 0.55
    static let lightZ: Double = 0.62
    /// Helligkeit auf der Nachtseite und im vollen Licht.
    static let nightLevel: Double = 0.22
    static let dayLevel: Double = 1.18
    /// Breite des Terminators (smoothstep-Grenzen ueber dem Lichtwinkel).
    static let terminatorFrom: Double = -0.12
    static let terminatorTo: Double = 0.55
    static let rimPower: Double = 3
    static let rimStrength: Double = 0.55
    /// Weiche Kante der Scheibe (Anteil des Radius).
    static let edgeSoftness: Double = 0.035
    /// Randlicht auf der Nachtseite (Anteil); der Rest waechst zur Lichtseite.
    static let rimNightShare: Double = 0.35
    /// Anteil der Oberflaechenkachel, den die sichtbare Halbkugel zeigt.
    static let visibleSpan: Double = 0.55
}

/// Kachelbare Oberflaeche je Planetenbild, einmal beim Laden gebaut
/// (`Textures.planetSurface`).
enum PlanetSurface {
    /// Abgewickelte Breite und Hoehe in Pixeln, vor dem Ueberblenden.
    static let unwrapWidth = 512
    static let height = 256
    /// Rechter Anteil, der ueber den linken Rand geblendet wird - danach ist
    /// die Kachel um diesen Anteil schmaler und laeuft nahtlos um.
    static let crossfadeFraction: Double = 0.25
    /// Abtastung bleibt innerhalb der Scheibe: Am Rand ist die Malerei schon
    /// abgedunkelt (Randverlauf, Atmosphaere) und wuerde als Band umlaufen.
    static let longitudeInset: Double = 0.8
    static let latitudeInset: Double = 0.94
}

// MARK: Kulisse

enum BackdropStyle {
    /// Weltplanet unten rechts: Breite als Anteil der Bildbreite, Mitte als
    /// Anteil von Breite/Hoehe (SpriteKit-Koordinaten, y nach oben).
    static let planetWidthFraction: Double = 0.55
    static let planetCenterX: Double = 0.84
    static let planetCenterY: Double = 0.16
    static let planetAlpha: Double = 0.35
    static let planetSpinPerSecond: Double = 0.004
    static let atmosphereScale: Double = 1.45
    static let atmosphereAlpha: Double = 0.28
    /// Zwei Polarlicht-Baender: Groesse als Anteil der Bildbreite, Lage,
    /// Deckkraft, Drift.
    static let auroraWidthFraction: Double = 1.7
    static let auroraHeightFraction: Double = 0.36
    static let auroraAlpha: Double = 0.2
    static let auroraBaseY: [Double] = [0.72, 0.5]
    static let auroraTiltRad: [Double] = [0.32, -0.22]
    static let auroraDriftAmplitude: Double = 60
    static let auroraDriftPeriodMs: [Double] = [17_000, 23_000]
    static let auroraBreathAmplitude: Double = 0.06
    /// Leuchtstaub.
    static let moteCount = 46
    static let moteMinSize: Double = 3
    static let moteMaxSize: Double = 9
    static let moteMinAlpha: Double = 0.25
    static let moteMaxAlpha: Double = 0.85
    /// Steiggeschwindigkeit in Spielpixeln je Sekunde, klein bis gross.
    static let moteMinSpeed: Double = 6
    static let moteMaxSpeed: Double = 26
    static let moteSwayAmplitude: Double = 10
    static let moteTwinklePeriodMs: Double = 3200
    /// Funkeln: Deckkraft schwankt zwischen diesem Anteil und 1.
    static let moteTwinkleFloor: Double = 0.6
    /// Seitliches Pendeln laeuft halb so schnell wie das Funkeln.
    static let moteSwayRate: Double = 0.5
    /// Parallaxe: Anteil der Figurenauslenkung, um den die groessten Motes
    /// gegenlaeufig wandern.
    static let moteParallax: Double = 0.04
    /// Dunkle Blende hinter dem HUD.
    static let hudFadeHeight: Double = 300
    static let hudFadeAlpha: Double = 0.78
    /// Feste Aufloesung der Verlaufstextur - sie wird gestreckt.
    static let gradientTextureWidth: Double = 180
    static let gradientTextureHeight: Double = 320
    /// Mittelstop des radialen Verlaufs.
    static let gradientMidStop: Double = 0.45
}

// MARK: Schiff

enum ShipStyle {
    /// Kantenlaenge der SK3DNode in Spielpixeln - wie der 132er Ausschnitt der
    /// Web-Version (`Player.ts`, ThreeDShipPreview).
    static let viewSize: Double = 132
    /// Orthografischer Ausschnitt (halbe Hoehe) in Modelleinheiten. Das Web
    /// zeigt 1,5 Einheiten Schiff in 2,2 Einheiten Bild; bei 2,4 Einheiten
    /// Schiff hier also 2,4 * 2,2 / 1,5 / 2 = 1,76 - das Schiff misst damit wie
    /// im Web 132 * 1,5 / 2,2 = 90 Spielpixel.
    static let orthographicScale: Double = 1.76
    static let cameraHeight: Double = 10
    /// Renderaufloesung je Spielpixel. Ein Spielpixel sind auf dem iPhone
    /// 18 Pro 1206 / 720 = 1,68 Geraetepixel; 2 laesst Reserve.
    static let renderOversample: Double = 2
    /// Fallback, wenn die gewaehlte Form kein 3D-Modell hat (`arrow` u. a.).
    static let fallbackModel = 1
    /// Duell: ungefaerbter Rumpf wie `0xffffff` in GameScene.ts - gekaufte
    /// Farben duerfen die Spieler nicht unterscheidbar machen.
    static let neutralHullTint: UInt32 = 0xffffff
    static let modelCount = 9
    /// Rollen: Bogenmass je (Seitengeschwindigkeit / Grundtempo), gedeckelt.
    static let bankPerLateral: Double = 1.4
    static let bankMax: Double = 0.75
    /// Nicken mit dem Vorwaertstempo.
    static let pitchPerForward: Double = 0.22
    /// Glaettungsraten (1/s) fuer Kurs, Rollen, Nicken.
    static let headingRate: Double = 9
    static let attitudeRate: Double = 7
    /// Unter diesem Tempo (Spielpixel/s) behaelt das Schiff seinen Kurs.
    static let headingMinSpeed: Double = 40
    /// Leuchten unter dem Schiff.
    static let glowDiameter: Double = 150
    static let glowAlpha: Double = 0.55
    /// Triebwerksflamme: Bildfolge, Groesse, Abstand hinter der Mitte.
    static let flameFrameMs: Double = 90
    static let flameWidth: Double = 30
    static let flameLength: Double = 58
    static let flameOffset: Double = 38
    static let flameIdleScale: Double = 0.45
    static let flameAlpha: Double = 0.9
    static let flameColor: UInt32 = 0x9ff6ff
    /// Spur: Grundfarbe ohne Serie, Partikelgroesse, Mindesttempo.
    static let trailBaseColor: UInt32 = 0x2fd6a8
    static let trailBaseLifespanMs: Double = 420
    static let trailBaseFrequencyMs: Double = 26
    static let trailBaseAlpha: Double = 0.55
    static let trailParticleSize: Double = 40
    static let trailMinSpeed: Double = 60
    /// Licht der 3D-Szene. Positionen in Kamera-Koordinaten (x rechts, y zur
    /// Kamera, -z Bildschirm-oben); das Licht zeigt von dort auf das Schiff.
    static let ambientLevel: Double = 0.24
    static let keyLightLevel: Double = 1.7
    static let keyLightColor: UInt32 = 0xf4f8ff
    static let keyLightPosition: [Double] = [-4, 2.5, -2.5]
    static let fillLightLevel: Double = 0.6
    static let fillLightColor: UInt32 = 0x9fb8d8
    static let fillLightPosition: [Double] = [3, 1.5, 2]
    /// Randlicht flach von hinten rechts, in Arenafarbe.
    static let rimLightLevel: Double = 2.2
    static let rimLightPosition: [Double] = [3, 0.3, 3]
    /// Wie stark die Shop-Farbe den MTL-Lack faerbt (0 = reiner Lack).
    static let hullTintMix: Double = 0.35
    /// Ersatzlack, wenn die MTL-Datei keine Farbe liefert; Glanz (Blinn).
    static let hullGrey: Double = 0.64
    static let hullSpecular: Double = 0.9
    static let hullShininess: Double = 0.3
    /// Modellaenge nach dem Normieren (Modelleinheiten).
    static let modelLength: Double = 2.4
    /// Nur falls Normalen fehlen: ab diesem Knickwinkel (Kosinus-Mass von
    /// ModelIO) bleibt eine Kante hart.
    static let normalCreaseThreshold: Double = 0.5
    /// SceneKit misst Lichtstaerke in Lumen; 1000 ist sein Normalwert.
    static let lightIntensityUnit: Double = 1000
    static let cameraNear: Double = 0.1
    /// Streuung der Spurpartikel als Anteil ihrer Groesse.
    static let trailSpreadFraction: Double = 0.25
}

// MARK: Rueckmeldungen

enum EffectStyle {
    /// Fangexplosion: Partikel je Stufe (Grundwert + je Seltenheitsstufe).
    static let burstBaseParticles = 10
    static let burstParticlesPerRarity = 5
    static let burstSpeed: Double = 260
    static let burstSpeedRange: Double = 140
    static let burstLifetimeMs: Double = 480
    static let burstParticleSize: Double = 14
    static let burstPoolSize = 6
    /// Ringblitz: Startdurchmesser = Radius x Faktor, Ende = Start x Wachstum.
    static let ringFlashStartScale: Double = 2.2
    static let ringFlashGrowth: Double = 2.4
    static let ringFlashMs: Double = 420
    static let ringFlashEpicGrowth: Double = 3.4
    static let ringFlashPoolSize = 8
    /// Kamerawackeln ab episch: Ausschlag in Spielpixeln, Abklingrate (1/s),
    /// Frequenz.
    static let shakeAmplitude: Double = 9
    static let shakeLegendaryAmplitude: Double = 14
    static let shakeDecayRate: Double = 9
    static let shakeFrequencyHz: Double = 38
    static let shakeStopBelow: Double = 0.3
    /// Schwebezahl: Schein hinter der Zahl.
    static let floatingGlowWidthPerChar: Double = 22
    static let floatingGlowHeight: Double = 64
    static let floatingGlowAlpha: Double = 0.42
    static let floatingPoolSize = 14
    /// Schwebezahl haelt erst still, dann verblasst sie (Anteil der Dauer).
    static let floatingHoldShare: Double = 0.35
    /// Wackeln: senkrecht leicht verstimmt, damit kein Kreis entsteht.
    static let shakeVerticalDetune: Double = 1.3
    static let critColor: UInt32 = 0xffd479
    /// Multiplikatorstufe: HUD-Puls.
    static let multiplierPulseScale: Double = 1.35
    static let multiplierPulseMs: Double = 260
    /// Wiedergeburt: Sternblitz.
    static let rescueFlashAlpha: Double = 0.32
    static let rescueFlashMs: Double = 520
    static let rescueStarDiameter: Double = 220
    static let rescueStarStartScale: Double = 0.3
    static let rescueStarSpinRad: Double = 1.5708
    static let rescueColor: UInt32 = 0xffe59b
    /// Schlussphase: pulsierende rote Vignette.
    static let finalVignetteColor: UInt32 = 0xff3b4a
    static let finalVignetteMinAlpha: Double = 0.18
    static let finalVignetteMaxAlpha: Double = 0.5
    static let finalVignettePeriodMs: Double = 1000
    /// Hindernistreffer: Ring und Randblitz.
    static let obstacleFlashAlpha: Double = 0.38
    static let obstacleFlashMs: Double = 360
}

// MARK: Hindernisse

enum ObstacleStyle {
    /// Glut je Art: Strafe rot, Bremse bernstein (Nutzerauftrag Stil D).
    static let penaltyGlow: UInt32 = 0xff4d5e
    static let brakeGlow: UInt32 = 0xffb347
    static let bodyColor: UInt32 = 0x0b1118
    static let spikeCount = 9
    static let spikeInnerFraction: Double = 0.62
    static let glowScale: Double = 3.2
    static let glowAlpha: Double = 0.5
    static let spinRadPerSecond: Double = 0.45
    static let pulsePeriodMs: Double = 1400
    static let pulseAmplitude: Double = 0.18
    /// Texturaufloesung der vorgezeichneten Mine.
    static let textureSize: Double = 160
}

// MARK: HUD

enum HudStyle {
    /// Dezenter Tuerkiston fuer Serie und Zeitlinie (Referenz Sternenweide);
    /// andere Welten nehmen ihre Polarlichtfarbe.
    static let lineHeight: Double = 2
    static let lineGlowHeight: Double = 16
    static let lineGlowAlpha: Double = 0.5
    static let seriesGlowWidth: Double = 300
    static let seriesGlowHeight: Double = 70
    static let seriesGlowAlpha: Double = 0.35
    /// Schein hinter der Countdown-Zahl, als Vielfaches der Schriftgroesse.
    static let countdownGlowWidthScale: Double = 3
    static let countdownGlowHeightScale: Double = 2
    static let textAlpha: Double = 0.95
    /// Pausenknopf: Durchmesser und Deckkraft des Glases.
    static let pauseButtonSize: Double = 46
    static let pauseButtonStrokeAlpha: Double = 0.35
}
