import IsiHuntCore
import SwiftUI

/// Versionsnummer, dezent und dauerhaft - unten in den Optionen und auf dem
/// Konto-Bildschirm. Ein Fehlerbericht ohne sie ist wertlos (CLAUDE.md
/// Regel 6); `textSelection`, damit sie sich ohne Abtippen weitergeben laesst.
///
/// In den Optionen fragt dreimaliges Tippen still beim Server, ob das Konto
/// Admin ist, und oeffnet nur dann den Wartungsbereich (`MenuView`). Fuer alle
/// anderen bleibt die Geste ohne jede Wirkung. Auf dem Konto-Bildschirm gibt es das nicht: Ohne
/// Anmeldung koennte der Server ohnehin niemanden als Admin erkennen.
struct VersionLabel: View {
    var onMaintenance: (() -> Void)?

    var body: some View {
        if let onMaintenance {
            // Die ganze Zeile zaehlt, nicht nur die Glyphen: Die Nummer ist
            // winzig, getroffen werden soll sie mit dem Daumen.
            label
                .contentShape(Rectangle())
                .onTapGesture(count: AdminStyle.versionTapCount, perform: onMaintenance)
        } else {
            label
        }
    }

    private var label: some View {
        Text(AppVersion.label)
            .font(.system(size: PageStyle.versionTextSize, weight: .regular, design: .rounded))
            .monospacedDigit()
            .kerning(PageStyle.versionKern)
            .foregroundStyle(Color(hex: PageStyle.versionInk).opacity(PageStyle.versionAlpha))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity)
            .padding(.top, PageStyle.versionTopPadding)
            .accessibilityLabel("Version \(AppVersion.label)")
    }
}

/// Rueckfrage vor der Kontoloeschung - die Glasflaeche von
/// `GlassConfirmation`, dazu ein Namensfeld: Wer loeschen will, tippt den
/// eigenen Namen ein. Ein versehentlicher Doppeltipp auf "Konto loeschen"
/// reicht so nicht, um Fortschritt endgueltig zu verlieren.
///
/// Der Dialog bleibt offen, bis der Server geantwortet hat: Scheitert es,
/// steht der Grund hier, und nichts auf dem Geraet wurde angefasst.
struct DeleteAccountDialog: View {
    let alias: String?
    /// Mit Apple verbunden: vor dem Loeschen kommt das Apple-Blatt (TN3194).
    var appleConfirmation = false
    let busy: Bool
    let error: String?
    let tint: UInt32
    let onCancel: () -> Void
    let onConfirm: (String) -> Void

    @State private var typed = ""
    @FocusState private var focused: Bool

    private var confirmed: Bool { AccountRules.deletionConfirmed(typed, alias: alias) }
    private var danger: Color { Color(hex: PaletteHex.danger) }

    var body: some View {
        ZStack {
            Color(hex: MenuPalette.shadow).opacity(PageStyle.dialogBackdropAlpha)
                .ignoresSafeArea()
                .onTapGesture { if !busy { onCancel() } }
                .accessibilityHidden(true)
            VStack(spacing: PageStyle.dialogSpacing) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: MenuStyle.goalSymbolSize, weight: .semibold))
                    .foregroundStyle(danger)
                    .accessibilityHidden(true)
                Text(AccountText.deleteTitle)
                    .font(.system(size: PageStyle.dialogTitleSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .multilineTextAlignment(.center)
                Text(AccountText.deleteDetail)
                    .font(.system(size: PageStyle.cardBodySize, weight: .regular, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let alias, !alias.isEmpty {
                    nameField(alias: alias)
                }
                if appleConfirmation {
                    Text(SocialLoginText.deleteAppleHint)
                        .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.gold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: MenuStyle.chipSpacing) {
                    AccentButton(title: "Abbrechen", accent: Color(hex: PaletteHex.inkDim), tint: tint,
                                 enabled: !busy, wide: true, action: onCancel)
                    AccentButton(title: "L\u{00F6}schen", icon: "trash.fill", accent: danger, tint: tint,
                                 enabled: confirmed && !busy, wide: true) {
                        focused = false
                        onConfirm(typed)
                    }
                    .overlay {
                        if busy { ProgressView().tint(Color(hex: PaletteHex.ink)) }
                    }
                }
                if busy {
                    Text(AccountText.deleteWorking)
                        .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim))
                }
            }
            .padding(PageStyle.dialogPadding)
            .frame(maxWidth: PageStyle.dialogMaxWidth)
            .glassPanel(tint: tint)
            // Ein Tipp neben die Knoepfe darf nicht zum Hintergrund
            // durchfallen - der bricht ab. Gemessen: Ein Tipp auf den Rand
            // des Namensfelds schloss den Dialog.
            .contentShape(RoundedRectangle(cornerRadius: MenuStyle.panelCornerRadius, style: .continuous))
            .onTapGesture { focused = false }
            .overlay {
                RoundedRectangle(cornerRadius: MenuStyle.panelCornerRadius, style: .continuous)
                    .strokeBorder(danger.opacity(PageStyle.actionStrokeAlpha), lineWidth: MenuStyle.edgeWidth)
            }
            .padding(.horizontal, MenuStyle.horizontalPadding)
            .transition(.scale(scale: MenuStyle.toastStartScale).combined(with: .opacity))
        }
        .accessibilityAddTraits(.isModal)
    }

    private func nameField(alias: String) -> some View {
        VStack(alignment: .leading, spacing: MenuStyle.chipSpacing) {
            Text(AccountText.deletePrompt(alias: alias))
                .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim))
                .fixedSize(horizontal: false, vertical: true)
            TextField("", text: $typed,
                      prompt: Text(alias).foregroundStyle(Color(hex: PaletteHex.inkDim)
                          .opacity(AccountStyle.placeholderAlpha)))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                // Kein `.username`: Das blendete die Passwort-Leiste ein,
                // als ginge es um eine Anmeldung.
                .submitLabel(.done)
                .focused($focused)
                .disabled(busy)
                .font(.system(size: PageStyle.dialogFieldTextSize, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .tint(danger)
                .padding(.horizontal, MenuStyle.innerSpacing)
                .frame(height: PageStyle.dialogFieldHeight)
                .glassPanel(tint: tint, cornerRadius: AccountStyle.fieldCornerRadius)
                .contentShape(RoundedRectangle(cornerRadius: AccountStyle.fieldCornerRadius, style: .continuous))
                .onTapGesture { focused = true }
                .overlay {
                    RoundedRectangle(cornerRadius: AccountStyle.fieldCornerRadius, style: .continuous)
                        .strokeBorder(danger.opacity(focused ? AccountStyle.fieldFocusStrokeAlpha
                                                             : AccountStyle.fieldIdleStrokeAlpha),
                                      lineWidth: MenuStyle.edgeWidth)
                }
                .accessibilityLabel("Name zur Best\u{00E4}tigung")
        }
    }
}
