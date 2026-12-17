import Foundation

/// Zahlen der Unterseiten des Hauptmenues (Talente, Shop, Sammlung, Erfolge,
/// Optionen) im Stil D.
///
/// Getrennt von `MenuStyle`, weil diese Seiten Listen tragen und eigene
/// Groessen brauchen - Glas, Farben und Schriftsprache kommen aber aus
/// `MenuStyle`, damit alles wie aus einem Guss wirkt (CLAUDE.md Regel 1).
enum PageStyle {
    // Kopfzeile jeder Unterseite
    static let headerHeight: Double = 52
    static let backButtonSize: Double = 44
    static let backIconSize: Double = 17
    static let titleSize: Double = 22
    static let titleKern: Double = 2
    static let headerSpacing: Double = 10

    // Liste
    static let listSpacing: Double = 10
    static let groupSpacing: Double = 18
    static let cardPadding: Double = 14
    static let cardCornerRadius: Double = 20
    /// Luft unter dem letzten Eintrag, damit er nicht an der Home-Leiste klebt.
    static let listBottomInset: Double = 24
    static let groupLabelSize: Double = 11
    static let groupLabelKern: Double = 2
    static let cardTitleSize: Double = 17
    static let cardBodySize: Double = 13.5
    static let cardMetaSize: Double = 11
    static let cardMetaKern: Double = 1

    /// Die Kulisse hinter Listen wird abgedunkelt - sonst verliert kleiner
    /// Text vor dem Polarlicht seinen Kontrast.
    static let listDimAlpha: Double = 0.45
    /// Seitenwechsel: nur Ueberblendung. Ein Schieben aenderte waehrend der
    /// Animation die gemeldete Planetenflaeche und liesse den Planeten zucken.
    static let pageFadeSec: Double = 0.22

    // Aktionsknoepfe in Karten
    static let actionHeight: Double = 44
    static let actionMinWidth: Double = 132
    static let actionTextSize: Double = 14
    static let actionCornerRadius: Double = 14
    static let actionFillAlpha: Double = 0.28
    static let actionStrokeAlpha: Double = 0.7
    static let wideActionHeight: Double = 54
    static let wideActionTextSize: Double = 16
    /// Gesperrte Handlung ("Maximum", "Ab Level 50"): lesbar, aber klar aus.
    static let disabledActionAlpha: Double = 0.55

    // Rangpunkte der Talente
    static let pipSize: Double = 9
    static let pipSpacing: Double = 4
    static let pipEmptyAlpha: Double = 0.18

    // Reiter (Sammlung, Erfolge, Shop)
    static let segmentHeight: Double = 44
    static let segmentTextSize: Double = 14
    static let segmentSelectedAlpha: Double = 0.32
    static let segmentInset: Double = 4

    // Fortschrittsbalken
    static let progressHeight: Double = 6

    // Abzeichen der Erfolge und Seltenheiten
    static let badgeSize: Double = 46
    static let badgeGlyphSize: Double = 20
    static let badgeRankSize: Double = 9
    static let lockedAlpha: Double = 0.45

    // Planeten- und Reliktbild in der Sammlung
    static let thumbSize: Double = 56
    static let orbSize: Double = 42
    static let orbGlowRadius: Double = 10
    static let rankDotSize: Double = 4
    static let rankDotSpacing: Double = 3

    // Bestaetigung (Talent-Reset)
    static let dialogBackdropAlpha: Double = 0.6
    static let dialogMaxWidth: Double = 340
    static let dialogPadding: Double = 22
    static let dialogTitleSize: Double = 18
    static let dialogSpacing: Double = 16

    // Rueckmeldung nach Kauf oder Fehler
    static let feedbackSec: Double = 2.2
    static let feedbackTextSize: Double = 13.5

    // Einstellungen
    static let toggleTitleSize: Double = 16
    static let toggleDetailSize: Double = 12.5
    static let rowSpacing: Double = 12

    // Versionsnummer (CLAUDE.md Regel 6) - dieselben Werte wie `#version`
    // in index.html: klein, graublau, halb durchsichtig. Lesbar fuer einen
    // Fehlerbericht, ohne neben den Knoepfen um Aufmerksamkeit zu werben.
    static let versionTextSize: Double = 11
    static let versionKern: Double = 0.66
    static let versionInk: UInt32 = 0x9aa3bd
    static let versionAlpha: Double = 0.55
    static let versionTopPadding: Double = 6

    // Konto loeschen: Namensfeld im Dialog
    static let dialogFieldHeight: Double = 48
    static let dialogFieldTextSize: Double = 16
}

/// Zahlen des Hangars (Shop): Vorschauflaeche und Bildleiste.
enum ShopStyle {
    /// Anteil der Seitenhoehe fuer Planet und Schiff. Darunter liegt die
    /// Auswahl - sie muss auch auf dem iPhone SE ohne Scrollen passen.
    static let heroFraction: Double = 0.34
    static let compactHeroFraction: Double = 0.26
    static let tileWidth: Double = 96
    static let tileHeight: Double = 104
    static let tileSpacing: Double = 8
    static let tileCornerRadius: Double = 16
    static let tileIconSize: Double = 26
    static let tileSwatchSize: Double = 34
    static let tileNameSize: Double = 12
    static let tileStateSize: Double = 9.5
    static let tileStateKern: Double = 0.8
    static let tileSelectedStroke: Double = 2
    static let lockedTileAlpha: Double = 0.55
    static let nameLineSize: Double = 15
    static let detailLineSize: Double = 12.5
    static let infoSpacing: Double = 4
    /// Farbkreis der Standardfarbe (`world`): ein Verlauf statt eines Grautons, wie im Web
    /// (`conic-gradient` in `HangarView.ts paintTile`).
    static let worldColorWheel: [UInt32] = [0xffd479, 0x35d6c3, 0xc084fc, 0xff4d5e, 0xffd479]
}
