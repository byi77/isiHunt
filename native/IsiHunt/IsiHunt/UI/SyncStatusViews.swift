import IsiHuntCore
import SwiftUI

/// Farbe und Symbol je Upload-Zustand - eine Stelle fuer Menue und Optionen.
extension DataSyncStatus {
    var symbol: String {
        switch self {
        case .upToDate: "checkmark.icloud"
        case .syncing: "arrow.triangle.2.circlepath"
        case .offline: "icloud.slash"
        case .pending: "clock.arrow.circlepath"
        case .localOnly: "iphone"
        }
    }

    func color(accent: Color) -> Color {
        switch self {
        case .upToDate, .syncing: accent
        case .offline: Color(hex: PaletteHex.gold)
        case .pending, .localOnly: Color(hex: PaletteHex.inkDim)
        }
    }
}

/// Kleine Kapsel im Menue: "Wird hochgeladen", "Offline · wird nachgereicht".
/// Ist alles beim Server, verschwindet sie.
struct SyncStatusBadge: View {
    let status: DataSyncStatus
    let outboxSaveFailed: Bool
    let accent: Color
    let tint: UInt32
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var text: String {
        outboxSaveFailed ? "Lauf nur im Arbeitsspeicher" : status.shortLabel
    }

    private var color: Color {
        outboxSaveFailed ? Color(hex: PaletteHex.danger) : status.color(accent: accent)
    }

    var body: some View {
        HStack(spacing: SyncStyle.badgeSpacing) {
            Image(systemName: outboxSaveFailed ? "exclamationmark.triangle.fill" : status.symbol)
                .font(.system(size: SyncStyle.badgeIconSize, weight: .bold))
                .foregroundStyle(color)
                // Pulsieren statt Drehen: `.rotate` gibt es erst ab iOS 18.
                .symbolEffect(.pulse, isActive: status == .syncing && !reduceMotion)
            Text(text)
                .font(.system(size: SyncStyle.badgeTextSize, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .lineLimit(1)
        }
        .padding(.horizontal, SyncStyle.badgePaddingH)
        .frame(height: SyncStyle.badgeHeight)
        .glassPanel(tint: tint, cornerRadius: SyncStyle.badgeHeight / 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Datensync: \(text)")
    }
}
