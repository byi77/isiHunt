import IsiHuntCore
import SwiftUI

/// Gemeinsame Bausteine des Menues im Stil D: Glasflaechen, Chips, Knoepfe,
/// Reiter. Hauptmenue und Unterseiten bauen aus denselben Teilen - so sehen
/// Talente, Shop und Co. aus wie aus einem Guss mit dem Hauptmenue, und eine
/// Aenderung an der Flaechensprache wirkt ueberall zugleich.

// MARK: Glas

/// Dunkles Glas mit feiner Lichtkante - die Flaechensprache des Menues.
struct GlassPanel: ViewModifier {
    let tint: UInt32
    let cornerRadius: Double

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    // Das Material allein waere grau-hell; die Weltfarbe darunter
                    // haelt es in der Tiefsee.
                    shape.fill(Color(hex: tint).opacity(MenuStyle.panelTintAlpha))
                    shape.fill(LinearGradient(colors: [.white.opacity(MenuStyle.sheenAlpha), .clear],
                                              startPoint: .top, endPoint: .center))
                }
                .shadow(color: Color(hex: MenuPalette.shadow).opacity(MenuStyle.panelShadowAlpha),
                        radius: MenuStyle.panelShadowRadius, y: MenuStyle.panelShadowY)
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(MenuStyle.edgeTopAlpha),
                                            .white.opacity(MenuStyle.edgeBottomAlpha)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: MenuStyle.edgeWidth
                )
            )
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    func glassPanel(tint: UInt32, cornerRadius: Double = MenuStyle.panelCornerRadius) -> some View {
        modifier(GlassPanel(tint: tint, cornerRadius: cornerRadius))
    }

    /// Karte einer Liste: Glas mit Innenabstand, volle Breite.
    func glassCard(tint: UInt32) -> some View {
        padding(PageStyle.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(tint: tint, cornerRadius: PageStyle.cardCornerRadius)
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? MenuStyle.huntPressedScale : 1)
            .brightness(configuration.isPressed ? MenuStyle.pressedDarken : 0)
            .animation(.spring(duration: MenuStyle.pressSpring), value: configuration.isPressed)
    }
}

// MARK: Anzeigen

struct StatChip: View {
    let icon: String
    let value: String
    let color: Color
    let tint: UInt32
    var highlighted = false

    /// Zwei Chips uebereinander fuellen die Hoehe der Profilkarte.
    private var chipHeight: Double { (MenuStyle.headerHeight - MenuStyle.chipStackSpacing) / 2 }

    var body: some View {
        HStack(spacing: MenuStyle.chipStackSpacing) {
            Image(systemName: icon)
                .font(.system(size: MenuStyle.chipIconSize, weight: .bold))
                .foregroundStyle(color)
                .shadow(color: color.opacity(highlighted ? MenuStyle.accentGlowAlpha : 0), radius: MenuStyle.smallGlowRadius)
            Text(value)
                .font(.system(size: MenuStyle.chipTextSize, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .contentTransition(.numericText())
        }
        .padding(.horizontal, MenuStyle.profileTrailingPadding)
        .frame(minWidth: MenuStyle.chipMinWidth, minHeight: chipHeight, alignment: .leading)
        .glassPanel(tint: tint, cornerRadius: chipHeight / 2)
        .overlay {
            if highlighted {
                Capsule().strokeBorder(color.opacity(MenuStyle.accentGlowAlpha), lineWidth: MenuStyle.edgeWidth)
            }
        }
    }
}

/// Muenzen und Talentpunkte - dieselben Chips wie in der Kopfzeile des Menues.
struct WalletChips: View {
    let save: SaveData
    let tint: UInt32
    var showsTalentPoints = true
    var showsCoins = true

    var body: some View {
        HStack(spacing: MenuStyle.chipStackSpacing) {
            if showsTalentPoints {
                StatChip(icon: "sparkles", value: "\(save.talentPoints)",
                         color: Color(hex: MenuPalette.talent), tint: tint,
                         highlighted: save.talentPoints > 0)
                    .accessibilityLabel("\(save.talentPoints) Talentpunkte")
            }
            if showsCoins {
                StatChip(icon: "circle.hexagongrid.fill", value: GermanNumber.int(save.coins),
                         color: Color(hex: MenuPalette.coin), tint: tint)
                    .accessibilityLabel("\(GermanNumber.int(save.coins)) Coins")
            }
        }
        .fixedSize()
    }
}

struct StarRow: View {
    let count: Int
    var size = MenuStyle.starSize

    var body: some View {
        HStack(spacing: MenuStyle.tightSpacing) {
            ForEach(0..<WorldStars.starsPerWorld, id: \.self) { index in
                let filled = index < count
                Image(systemName: filled ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(Color(hex: filled ? MenuPalette.star : MenuPalette.starEmpty))
                    .shadow(color: Color(hex: MenuPalette.star).opacity(filled ? MenuStyle.accentGlowAlpha : 0), radius: MenuStyle.smallGlowRadius)
            }
        }
    }
}

/// Leuchtender Fortschrittsbalken - XP im Menue, Erfolge, Sammlung.
struct GlowBar: View {
    let ratio: Double
    let accent: Color
    var height = MenuStyle.xpBarHeight

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(MenuStyle.trackAlpha))
                if ratio > 0 {
                    Capsule()
                        .fill(LinearGradient(colors: [accent.opacity(MenuStyle.dimTextAlpha), accent],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(height, geo.size.width * min(1, ratio)))
                        .shadow(color: accent.opacity(MenuStyle.accentGlowAlpha), radius: MenuStyle.smallGlowRadius)
                }
            }
        }
        .frame(height: height)
    }
}

/// Kleine Grossbuchstaben-Zeile ueber einem Abschnitt ("NAECHSTES ZIEL").
struct EyebrowText: View {
    let text: String
    let color: Color

    init(_ text: String, color: Color) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.system(size: MenuStyle.eyebrowSize, weight: .bold, design: .rounded))
            .kerning(MenuStyle.eyebrowKern)
            .foregroundStyle(color)
    }
}

// MARK: Knoepfe

/// Glasknopf mit Akzentfuellung - die Handlung einer Karte ("Lernen",
/// "Kaufen"). Der goldene Jagd-Knopf bleibt dem Hauptmenue vorbehalten.
struct AccentButton: View {
    let title: String
    var icon: String?
    let accent: Color
    let tint: UInt32
    var enabled = true
    var wide = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: MenuStyle.chipStackSpacing) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: MenuStyle.secondaryIconSize, weight: .bold))
                }
                Text(title)
                    .font(.system(size: wide ? PageStyle.wideActionTextSize : PageStyle.actionTextSize,
                                  weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            .foregroundStyle(Color(hex: PaletteHex.ink))
            .padding(.horizontal, MenuStyle.innerSpacing)
            .frame(minWidth: PageStyle.actionMinWidth, maxWidth: wide ? .infinity : nil,
                   minHeight: wide ? PageStyle.wideActionHeight : PageStyle.actionHeight)
            .background {
                RoundedRectangle(cornerRadius: PageStyle.actionCornerRadius, style: .continuous)
                    .fill(accent.opacity(enabled ? PageStyle.actionFillAlpha : 0))
            }
            .glassPanel(tint: tint, cornerRadius: PageStyle.actionCornerRadius)
            .overlay {
                if enabled {
                    RoundedRectangle(cornerRadius: PageStyle.actionCornerRadius, style: .continuous)
                        .strokeBorder(accent.opacity(PageStyle.actionStrokeAlpha), lineWidth: MenuStyle.edgeWidth)
                }
            }
        }
        .buttonStyle(PressScale())
        .opacity(enabled ? 1 : PageStyle.disabledActionAlpha)
        .disabled(!enabled)
    }
}

/// Goldener Hauptknopf ausserhalb des Hauptmenues ("Nochmal", "Rematch",
/// "Weiter") - dieselben Farben wie JAGD, damit die naechste Handlung immer
/// gleich aussieht. Ohne Pulsieren: Das bleibt dem Menue vorbehalten.
struct GoldButton: View {
    let title: String
    var icon: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: MenuStyle.chipStackSpacing) {
                if let icon {
                    Image(systemName: icon).font(.system(size: ResultStyle.goldIconSize, weight: .bold))
                }
                Text(title)
                    .font(.system(size: ResultStyle.goldTextSize, weight: .black, design: .rounded))
                    .kerning(ResultStyle.goldKern)
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            .foregroundStyle(Color(hex: MenuPalette.huntInk))
            .padding(.horizontal, MenuStyle.innerSpacing)
            .frame(maxWidth: .infinity, minHeight: PageStyle.wideActionHeight)
            .background {
                let shape = RoundedRectangle(cornerRadius: ResultStyle.goldCornerRadius, style: .continuous)
                shape
                    .fill(LinearGradient(
                        colors: [Color(hex: MenuPalette.huntTop), Color(hex: MenuPalette.huntMid),
                                 Color(hex: MenuPalette.huntBottom)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .overlay(
                        shape.strokeBorder(LinearGradient(colors: [.white.opacity(MenuStyle.huntEdgeTopAlpha),
                                                                   .white.opacity(MenuStyle.huntEdgeBottomAlpha)],
                                                          startPoint: .top, endPoint: .bottom),
                                           lineWidth: MenuStyle.huntEdgeWidth)
                    )
                    .shadow(color: Color(hex: MenuPalette.huntGlow).opacity(MenuStyle.huntGlowMinAlpha),
                            radius: MenuStyle.huntGlowRadius)
            }
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(title)
    }
}

/// Leiser Glasknopf fuer den Ausstieg ("Serie beenden", "Run verlassen"):
/// schmaler und ohne Fuellung, damit er neben der Hauptwahl zurueckweicht.
struct QuietButton: View {
    let title: String
    var icon: String?
    var color = Color(hex: PaletteHex.inkDim)
    let tint: UInt32
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: MenuStyle.chipStackSpacing) {
                if let icon {
                    Image(systemName: icon).font(.system(size: MenuStyle.secondaryIconSize, weight: .bold))
                }
                Text(title)
                    .font(.system(size: ModeStyle.quietActionTextSize, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            .foregroundStyle(color.opacity(ModeStyle.quietActionAlpha))
            .padding(.horizontal, MenuStyle.toastPadding)
            .frame(minHeight: ModeStyle.quietActionHeight)
            .glassPanel(tint: tint, cornerRadius: ModeStyle.quietActionHeight / 2)
        }
        .buttonStyle(PressScale())
    }
}

/// Runder Glasknopf links oben jeder Unterseite - der Weg zurueck steht
/// immer an derselben Stelle.
struct BackButton: View {
    let tint: UInt32
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: PageStyle.backIconSize, weight: .bold))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .frame(width: PageStyle.backButtonSize, height: PageStyle.backButtonSize)
                .glassPanel(tint: tint, cornerRadius: PageStyle.backButtonSize / 2)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel("Zur\u{00FC}ck zum Men\u{00FC}")
    }
}

/// Reiter als Glasleiste, die Auswahl leuchtet in der Weltfarbe.
struct GlassSegments<ID: Hashable>: View {
    let options: [(id: ID, label: String)]
    @Binding var selection: ID
    let accent: Color
    let tint: UInt32

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.id) { option in
                let selected = option.id == selection
                Button {
                    withAnimation(.spring(duration: MenuStyle.pressSpring)) { selection = option.id }
                } label: {
                    Text(option.label)
                        .font(.system(size: PageStyle.segmentTextSize, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(MenuStyle.minTextScale)
                        .foregroundStyle(Color(hex: PaletteHex.ink).opacity(selected ? 1 : MenuStyle.dimTextAlpha))
                        .frame(maxWidth: .infinity, minHeight: PageStyle.segmentHeight - PageStyle.segmentInset * 2)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(accent.opacity(PageStyle.segmentSelectedAlpha))
                                    .overlay(Capsule().strokeBorder(accent.opacity(PageStyle.actionStrokeAlpha),
                                                                    lineWidth: MenuStyle.edgeWidth))
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScale())
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(PageStyle.segmentInset)
        .frame(height: PageStyle.segmentHeight)
        .glassPanel(tint: tint, cornerRadius: PageStyle.segmentHeight / 2)
    }
}

// MARK: Seitenrahmen

/// Kopfzeile und Inhalt einer Unterseite: Zurueck, Titel, rechts die Chips.
struct PageScaffold<Trailing: View, Content: View>: View {
    let title: String
    let tint: UInt32
    let accent: Color
    let onBack: () -> Void
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: MenuStyle.sectionSpacing) {
            HStack(spacing: PageStyle.headerSpacing) {
                BackButton(tint: tint, action: onBack)
                Text(title)
                    .font(.system(size: PageStyle.titleSize, weight: .heavy, design: .rounded))
                    .kerning(PageStyle.titleKern)
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .shadow(color: accent.opacity(MenuStyle.worldNameGlowAlpha), radius: MenuStyle.worldNameGlowRadius)
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                trailing()
            }
            .frame(minHeight: PageStyle.headerHeight)
            content()
        }
        .padding(.horizontal, MenuStyle.horizontalPadding)
        .padding(.top, MenuStyle.topPadding)
    }
}

// MARK: Rueckmeldung und Bestaetigung

/// Kurzer Hinweis oben - dieselbe Glaspille wie "kommt bald" im Menue.
struct GlassToast: View {
    let text: String
    let icon: String
    let color: Color
    let tint: UInt32

    var body: some View {
        HStack(spacing: MenuStyle.chipSpacing) {
            Image(systemName: icon)
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: MenuStyle.toastTextSize, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, MenuStyle.toastPadding)
        .frame(minHeight: MenuStyle.toastHeight)
        .glassPanel(tint: tint, cornerRadius: MenuStyle.toastHeight / 2)
        .transition(.scale(scale: MenuStyle.toastStartScale).combined(with: .opacity))
        .accessibilityAddTraits(.isStaticText)
    }
}

/// Kurze Rueckmeldung nach einer Handlung (Kauf, Reset, Fehler).
struct Feedback {
    let text: String
    let icon: String
    let color: Color

    static let unsaved = Feedback(text: "Gebucht, aber nicht gespeichert", icon: "exclamationmark.triangle",
                                  color: Color(hex: PaletteHex.danger))
}

/// Haelt die gerade sichtbare Rueckmeldung und blendet sie nach
/// `PageStyle.feedbackSec` aus. Eine neuere ersetzt eine aeltere sofort.
@MainActor
final class FeedbackModel: ObservableObject {
    @Published private(set) var current: Feedback?
    @Published private(set) var token = 0

    func show(_ next: Feedback) {
        token += 1
        let mine = token
        withAnimation(.spring(duration: MenuStyle.pressSpring)) { current = next }
        DispatchQueue.main.asyncAfter(deadline: .now() + PageStyle.feedbackSec) { [weak self] in
            guard let self, mine == self.token else { return }
            withAnimation(.easeOut(duration: MenuStyle.pressSpring)) { self.current = nil }
        }
    }
}

/// Zeigt die Rueckmeldung unter der Kopfzeile, wo dunkle Kulisse liegt.
struct FeedbackOverlay: View {
    @ObservedObject var model: FeedbackModel
    let tint: UInt32

    var body: some View {
        VStack {
            if let feedback = model.current {
                GlassToast(text: feedback.text, icon: feedback.icon, color: feedback.color, tint: tint)
                    .id(model.token)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, MenuStyle.toastTopOffset)
        .padding(.horizontal, MenuStyle.horizontalPadding)
        .allowsHitTesting(false)
    }
}

/// Rueckfrage als Glaskarte ueber abgedunkelter Kulisse - kein weisses
/// Systemfenster mitten in der Tiefsee.
struct GlassConfirmation: View {
    let title: String
    let detail: String
    let confirmTitle: String
    let accent: Color
    let tint: UInt32
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        ZStack {
            Color(hex: MenuPalette.shadow).opacity(PageStyle.dialogBackdropAlpha)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)
            VStack(spacing: PageStyle.dialogSpacing) {
                Text(title)
                    .font(.system(size: PageStyle.dialogTitleSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .multilineTextAlignment(.center)
                Text(detail)
                    .font(.system(size: PageStyle.cardBodySize, weight: .regular, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: MenuStyle.chipSpacing) {
                    AccentButton(title: "Abbrechen", accent: Color(hex: PaletteHex.inkDim), tint: tint,
                                 wide: true, action: onCancel)
                    AccentButton(title: confirmTitle, accent: accent, tint: tint, wide: true, action: onConfirm)
                }
            }
            .padding(PageStyle.dialogPadding)
            .frame(maxWidth: PageStyle.dialogMaxWidth)
            .glassPanel(tint: tint)
            .padding(.horizontal, MenuStyle.horizontalPadding)
            .transition(.scale(scale: MenuStyle.toastStartScale).combined(with: .opacity))
        }
        .accessibilityAddTraits(.isModal)
    }
}

// MARK: Texte, die mehrere Seiten teilen

/// Regel einer Runde (`ArenaRule`) - Menue, Pause, Duell.
enum RuleText {
    /// Name in wenigen Worten. Frueher hiess `.none` "Keine Hindernisse",
    /// weil nur die Startwelt ohne Eigenheit war und dort auch keine
    /// Hindernisse standen; als Tagesregel sagt das nichts mehr ueber die Stufe.
    static func name(_ rule: WorldModifier) -> String {
        switch rule {
        case .none: "Keine Besonderheit"
        case .inertia: "Tr\u{00E4}gheit"
        case .shortLived: "Kurze Fangzeit"
        case .blink: "Relikte blinken"
        case .rareBonus: "Seltene Funde"
        }
    }

    /// Ein Satz, wie die Regel in der Runde wirkt (`SpawnSystem`,
    /// `RunSetup.inertiaFactor`). Ohne Zahlen, damit der Text bei einer
    /// Balance-Aenderung nicht luegt.
    static func detail(_ rule: WorldModifier) -> String {
        switch rule {
        case .none: "Die Runde l\u{00E4}uft ohne Zusatzregel."
        case .inertia: "Du lenkst tr\u{00E4}ger, Relikte treiben schneller."
        case .shortLived: "Relikte verblassen schneller."
        case .blink: "Relikte blinken und sind zeitweise kaum zu sehen."
        case .rareBonus: "Mehr seltene Relikte, aber sie verblassen schneller."
        }
    }

    /// "HEUTE: SELTENE FUNDE" - Menue.
    static func today(_ rule: WorldModifier) -> String {
        "HEUTE: \(name(rule).uppercased())"
    }

    /// "REGEL: BLINKEN" - Pause und Duell, wo die Regel nicht am Tag haengt.
    static func round(_ rule: WorldModifier) -> String {
        "REGEL: \(name(rule).uppercased())"
    }
}

enum WorldText {

    /// Hindernis einer Stufe in wenigen Worten - so, wie es in der Runde
    /// wirkt (`GameScene+Rules`: Bremse verlangsamt, Strafe kostet Zeit).
    static func obstacle(_ mode: ObstacleMode) -> String {
        switch mode {
        case .none: "Keine Hindernisse"
        case .brake: "Hindernisse bremsen"
        case .penalty: "Hindernisse kosten Zeit"
        }
    }

    /// Punkte- und XP-Bonus in ganzen Prozent, wie `Math.round` in TS.
    static func bonusPercent(_ world: WorldDef) -> (score: Int, xp: Int) {
        let percent = 100.0
        return (Int(((world.scoreMultiplier - 1) * percent).rounded()),
                Int(((world.xpMultiplier - 1) * percent).rounded()))
    }
}
