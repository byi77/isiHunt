import IsiHuntCore
import SwiftUI

/// Ergebnis einer XP-Bonusrunde - ResultScene.ts `createBoostedResult` und
/// `showBoostedRetry`: Auftrag senden, Profilstand laden und uebernehmen,
/// dann die normale Ergebnisseite mit dem, was der Server gebucht hat.
/// Scheitert die Buchung, bleibt der Auftrag liegen ("Buchung ausstehend")
/// und laesst sich erneut senden - auch spaeter vom Menue aus
/// (`AccountModel.resendPendingBoostFinish`).
struct BoostedResultView: View {
    let outcome: BoostedRunOutcome
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var account: AccountModel

    private enum Phase: Equatable {
        case settling
        case pending(String)
        case lost(String)
    }

    @State private var phase = Phase.settling

    private var style: WorldStyle { WorldStyle.of(outcome.worldId) }
    private var accent: Color { Color(hex: style.deep.auroraA) }
    private var tint: UInt32 { style.deep.bottom }

    var body: some View {
        ResultLayout(worldId: outcome.worldId) { _ in
            ResultHeader(eyebrow: BoostedRunText.eyebrow, worldName: outcome.worldName, accent: accent)
        } hero: { compact in
            HeroScore(value: outcome.stats.score, caption: "PUNKTE", compact: compact)
        } cards: {
            statusCard
        } actions: {
            switch phase {
            case .settling:
                EmptyView()
            case .pending:
                AccentButton(title: BoostedRunText.toMenu, icon: "chevron.left", accent: accent, tint: tint,
                             wide: true) { model.backToMenu() }
                GoldButton(title: BoostedRunText.retry, icon: "arrow.clockwise") { settle() }
            case .lost:
                AccentButton(title: BoostedRunText.toMenu, icon: "chevron.left", accent: accent, tint: tint,
                             wide: true) { model.backToMenu() }
            }
        }
        .task { settle() }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: ResultStyle.sectionSpacing) {
            EyebrowText(BoostedRunText.eyebrow, color: Color(hex: PaletteHex.gold))
            switch phase {
            case .settling:
                HStack(spacing: MenuStyle.innerSpacing) {
                    ProgressView().tint(Color(hex: PaletteHex.ink))
                    statusText(BoostedRunText.settling)
                }
            case .pending(let reason):
                statusText(BoostedRunText.pendingBooking(reason))
            case .lost(let reason):
                statusText(reason)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(tint: tint)
    }

    private func statusText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: ResultStyle.rowLabelSize, weight: .medium, design: .rounded))
            .foregroundStyle(Color(hex: PaletteHex.ink))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func settle() {
        guard !settlingStarted else { return }
        settlingStarted = true
        phase = .settling
        Task {
            let result = await account.settleBoostedRun(fallback: outcome.persisted ? nil : outcome.pending)
            settlingStarted = false
            switch result {
            case .settled(let report):
                model.showResult(summary(report))
            case .pending(let reason):
                phase = .pending(reason)
            case .inProgress:
                phase = .pending(BoostedRunText.settling)
            case .lost(let reason):
                phase = .lost(reason)
            case .nothingPending:
                // Der Abschluss wurde inzwischen vom Menue aus gebucht.
                phase = .lost(BoostedRunText.resentSettled)
            }
        }
    }

    @State private var settlingStarted = false

    /// ResultScene.ts: Fortschritt als Differenz der Profilstaende; die XP
    /// sind die vom Server gebuchten samt Aufschlag.
    private func summary(_ report: BoostedFinishReport) -> RunSummary {
        var stats = outcome.stats
        stats.xpGained = report.settlement.baseXp + report.settlement.bonusXp
        var summary = RunSummary(
            worldName: outcome.worldName, stats: stats,
            progression: BoostedRunRules.progression(before: report.before, after: report.after, score: stats.score),
            bestScore: report.after.bestScore, levelProgress: ProgressionSystem.getLevelProgress(report.after),
            saved: !SaveSystem.shared.lastSaveFailed(), frameStats: outcome.frameStats)
        summary.boost = BoostedRunSettlementInfo(factor: report.factor, bonusXp: report.settlement.bonusXp)
        return summary
    }
}
