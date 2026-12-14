import IsiHuntCore
import SwiftUI

/// Belohnungscode einloesen nach dem Vorbild `RewardCodeScene.ts` (Phase 4c):
/// zwoelfstelliger Code, formatiert in Vierergruppen, ein Knopf, eine
/// Statuszeile. Die Regeln stehen in `RewardCodeRedemption` (Core).
///
/// Abweichungen vom Web:
///
/// - Kein Zweig "erst anmelden": Ohne Konto gibt es die App nicht (ADR-0026).
/// - Ein abgelegter, unbestaetigter Code steht beim Oeffnen wieder im Feld -
///   nach einem Funkloch muss niemand ihn neu tippen. Das Web legt ihn auch
///   ab, setzt ihn aber nicht ein.
/// - Die Gutschrift steht lesbar da ("500 Coins") statt mit Typnamen, dazu
///   ein Hinweis, wenn Bonusrunden oder Laufeffekte dabei sind: Die App
///   wendet sie noch nicht an, sie bleiben auf dem Konto.
/// - Erreichbar ueber Optionen und Profil statt ueber den Kopf des Menues -
///   dort ist neben Profilkarte und Coins kein Platz fuer einen dritten Knopf.
struct RewardCodePage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var account: AccountModel
    @State private var code = ""
    @FocusState private var focused: Bool

    private var ready: Bool { RewardCodeRules.normalize(code) != nil }

    var body: some View {
        PageScaffold(title: RewardCodeText.title, tint: tint, accent: accent, onBack: onBack) {
            EmptyView()
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: PageStyle.listSpacing) {
                    entryCard
                    if let receipt = account.rewardReceipt { receiptCard(receipt) }
                }
                .padding(.bottom, PageStyle.listBottomInset)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            account.clearRewardStatus()
            code = account.pendingRewardCode.flatMap(RewardCodeRules.format) ?? ""
        }
    }

    // MARK: Eingabe

    private var entryCard: some View {
        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText("CODE EINL\u{00D6}SEN", color: accent)
                .accessibilityAddTraits(.isHeader)
            Text(RewardCodeText.intro)
                .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .fixedSize(horizontal: false, vertical: true)
            GlassField(icon: "gift.fill", placeholder: RewardCodeText.placeholder, text: $code, secure: false,
                       focused: focused, accent: accent, tint: tint)
                .focused($focused)
                .keyboardType(.numberPad)
                .monospacedDigit()
                // Wie der input-Handler im Web: nur Ziffern, Vierergruppen.
                .onChange(of: code) { _, next in
                    let display = RewardCodeRules.displayInput(next)
                    if display != next { code = display }
                    if account.rewardStatus?.tone == .warning { account.clearRewardStatus() }
                }
            if let pending = account.pendingRewardCode, RewardCodeRules.normalize(code) == pending,
                account.rewardStatus == nil
            {
                Label(RewardCodeText.pendingNotice, systemImage: "tray.and.arrow.up.fill")
                    .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    .fixedSize(horizontal: false, vertical: true)
            }
            AccentButton(title: "Code einl\u{00F6}sen", icon: "checkmark.seal.fill", accent: accent, tint: tint,
                         enabled: ready && !account.busy, wide: true, action: submit)
                .overlay { if account.busy { ProgressView().tint(accent) } }
            if let status = account.rewardStatus {
                Label(status.text, systemImage: status.tone == .working ? "hourglass" : "exclamationmark.triangle.fill")
                    .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                    .foregroundStyle(status.tone == .warning ? Color(hex: PaletteHex.gold) : Color(hex: PaletteHex.inkDim))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .glassCard(tint: tint)
    }

    private func submit() {
        focused = false
        guard ready, !account.busy else { return }
        let entered = code
        Task {
            // Wie im Web: Nach dem Erfolg wird das Feld geleert.
            if await account.redeemRewardCode(entered) { code = "" }
        }
    }

    // MARK: Gutschrift

    private func receiptCard(_ receipt: RewardRedemptionReceipt) -> some View {
        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText("GUTGESCHRIEBEN", color: accent)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(receipt.grants.enumerated()), id: \.offset) { _, grant in
                Label(RewardCodeText.grantLine(grant), systemImage: Self.icon(grant))
                    .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
            }
            if receipt.containsRunBoosts {
                Divider().overlay(.white.opacity(MenuStyle.trackAlpha))
                Label(RewardCodeText.boostsNotNative, systemImage: "info.circle.fill")
                    .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard(tint: tint)
        .accessibilityElement(children: .combine)
    }

    private static func icon(_ grant: RewardGrant) -> String {
        switch grant {
        case .coins: "circle.hexagongrid.fill"
        case .cosmeticGrant: "paintpalette.fill"
        case .minimumLevel: "arrow.up.circle.fill"
        case .xpRunBoost: "sparkles"
        case .runEffectBoost: "bolt.fill"
        case .shopGodMode: "bag.fill"
        }
    }
}
