import IsiHuntCore
import SwiftUI

/// Die einmalige Frage nach der Duell-Liste (Phase 2.79). Erst nach "Ja"
/// fragt iOS nach der Erlaubnis fuer Mitteilungen - im Zusammenhang, nicht
/// beim ersten Start.
///
/// Kein `GlassConfirmation`: Ein Tippen daneben darf hier nicht als "Nein"
/// zaehlen - die Frage kommt nur einmal.
struct DuelOptInCard: View {
    let accent: Color
    let tint: UInt32
    let busy: Bool
    let answer: (Bool) -> Void

    var body: some View {
        ZStack {
            Color(hex: MenuPalette.shadow).opacity(PageStyle.dialogBackdropAlpha)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: PageStyle.dialogSpacing) {
                Image(systemName: "person.2.wave.2.fill")
                    .font(.system(size: OnlineDuelStyle.invitationIconSize, weight: .semibold))
                    .foregroundStyle(Color(hex: PaletteHex.gold))
                EyebrowText(DuelPushText.promptTitle.uppercased(), color: accent)
                Text(DuelPushText.promptQuestion)
                    .font(.system(size: PageStyle.dialogTitleSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("duelOptInQuestion")
                Text(DuelPushText.promptDetail)
                    .font(.system(size: PageStyle.cardBodySize, weight: .regular, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: MenuStyle.chipSpacing) {
                    AccentButton(title: DuelPushText.promptNo, accent: Color(hex: PaletteHex.inkDim), tint: tint,
                                 enabled: !busy, wide: true) { answer(false) }
                        .accessibilityIdentifier("duelOptInNo")
                    AccentButton(title: DuelPushText.promptYes, accent: Color(hex: PaletteHex.gold), tint: tint,
                                 enabled: !busy, wide: true) { answer(true) }
                        .accessibilityIdentifier("duelOptInYes")
                }
            }
            .padding(PageStyle.dialogPadding)
            .frame(maxWidth: PageStyle.dialogMaxWidth)
            .glassPanel(tint: tint)
            .padding(.horizontal, MenuStyle.horizontalPadding)
        }
        .accessibilityAddTraits(.isModal)
    }
}
