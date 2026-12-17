import IsiHuntCore
import SwiftUI

/// Rangliste nach dem Vorbild `LeaderboardScene.ts`: getrennte Wertungen
/// (Heute, Alle Zeiten, Endlos, Duelle), eigene Eintraege in Gold, dazu
/// Laden, Leerzustand und Fehler mit "Wiederholen".
///
/// Regeln, Texte und Auswertung liegen in `LeaderboardRules` (Core,
/// getestet); hier bleibt nur die Darstellung.
///
/// Abweichungen vom Web: kein Stufenfilter mehr (Arena-Umbau Schritt 4 -
/// `scores` haelt nur den Allzeit-Bestwert je Spieler, ein Filter zeigte nur,
/// wessen Bestwert zufaellig auf der Stufe lag); die Stufe des Laufs steht
/// stattdessen als Marke in der Zeile. Die Liste laesst sich zum Neuladen
/// herunterziehen.
struct LeaderboardPage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var account: AccountModel
    @State private var mode = LeaderboardMode.today
    /// `nil`, solange geladen wird.
    @State private var content: LeaderboardContent?
    @State private var loadingText = LeaderboardText.loading
    /// Zaehlt Ladevorgaenge, damit eine veraltete Antwort nichts ueberschreibt
    /// (`requestId` im Web).
    @State private var requestId = 0
    @State private var attempt = 0

    private struct LoadKey: Hashable {
        let query: LeaderboardQuery
        let attempt: Int
    }

    /// "Heute" fragt den Berlin-Tag nach der Uhr des Geraets an, damit
    /// Kopfzeile und Liste denselben Tag nennen. Der Tag eines Laufs selbst
    /// steht auf dem Server fest (Buchungszeitpunkt, Phase 2.76).
    private var query: LeaderboardQuery {
        LeaderboardQuery(mode: mode, day: mode == .today ? DailyLeaderboardDay.key(at: Date()) : nil)
    }

    var body: some View {
        PageScaffold(title: LeaderboardText.title, tint: tint, accent: accent, onBack: onBack) {
            EmptyView()
        } content: {
            VStack(spacing: PageStyle.listSpacing) {
                GlassSegments(options: LeaderboardMode.allCases.map { ($0, LeaderboardText.tab($0)) },
                              selection: $mode, accent: accent, tint: tint)
                header
                ScrollView {
                    LazyVStack(spacing: LeaderboardStyle.rowSpacing) {
                        body(for: content)
                    }
                    .padding(.bottom, PageStyle.listBottomInset)
                }
                .scrollIndicators(.hidden)
                .refreshable { await load() }
            }
        }
        .task(id: LoadKey(query: query, attempt: attempt)) { await load() }
    }

    // MARK: Laden (`LeaderboardScene.loadList`)

    private func load() async {
        let query = self.query
        requestId += 1
        let id = requestId
        content = nil
        loadingText = LeaderboardText.loading
        guard let service = account.leaderboard else {
            content = .failed(LeaderboardFailure(.notConfigured))
            return
        }
        // Wie im Web: Wartende Laeufe erst hochladen, sonst fehlt der eigene
        // letzte Lauf in der Liste.
        if query.mode != .duel, account.pendingLeaderboardCount(query.mode) > 0 {
            loadingText = LeaderboardText.syncing
            await account.flushBeforeLeaderboard()
            guard id == requestId, !Task.isCancelled else { return }
        }
        let pending = account.pendingLeaderboardCount(query.mode)
        let result = await service.load(query, accessToken: account.leaderboardAccessToken)
        // Zwischenzeitlich Wertung oder Welt gewechselt - diese Antwort ist
        // nicht mehr die aktuelle.
        guard id == requestId, !Task.isCancelled else { return }
        content = LeaderboardRules.content(result, pending: pending)
    }

    // MARK: Kopf je Wertung

    @ViewBuilder
    private var header: some View {
        switch mode {
        case .hunt:
            intro(LeaderboardText.allTimeTitle, LeaderboardText.allTimeSubtitle)
        case .today:
            intro(LeaderboardText.todayTitle(day: query.day ?? DailyLeaderboardDay.key(at: Date())),
                  LeaderboardText.todaySubtitle)
        case .endless:
            intro(LeaderboardText.endlessTitle, LeaderboardText.endlessSubtitle)
        case .duel:
            intro(LeaderboardText.duelTitle, LeaderboardText.duelSubtitle)
        }
    }

    private func intro(_ title: String, _ subtitle: String) -> some View {
        VStack(spacing: MenuStyle.lineSpacing) {
            Text(title)
                .font(.system(size: LeaderboardStyle.introTitleSize, weight: .heavy, design: .rounded))
                .kerning(PageStyle.cardMetaKern)
                .foregroundStyle(Color(hex: PaletteHex.ink))
            Text(subtitle)
                .font(.system(size: LeaderboardStyle.introHintSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Inhalt

    @ViewBuilder
    private func body(for content: LeaderboardContent?) -> some View {
        switch content {
        case nil:
            StateCard(planet: nil, tint: tint) {
                ProgressView().tint(Color(hex: PaletteHex.ink))
                message(loadingText, color: Color(hex: PaletteHex.inkDim))
            }
        case .empty(let text)?:
            StateCard(planet: ArenaStyle.arena.deep.planet, tint: tint) {
                message(text, color: Color(hex: PaletteHex.inkDim))
            }
        case .failed(let failure)?:
            StateCard(planet: ArenaStyle.arena.deep.planet, tint: tint) {
                message(failure.text, color: Color(hex: PaletteHex.danger))
                if failure.isRetryable {
                    AccentButton(title: LeaderboardText.retry, icon: "arrow.clockwise", accent: accent, tint: tint) {
                        attempt += 1
                    }
                }
            }
        case .rows(let rows, let status)?:
            if let status {
                Text(status)
                    .font(.system(size: LeaderboardStyle.statusTextSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.danger))
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
            ForEach(rows) { row in
                LeaderboardRowView(row: row, accent: accent, tint: tint)
            }
        }
    }

    private func message(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: LeaderboardStyle.stateTextSize, weight: .medium, design: .rounded))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: Bausteine

private struct PlanetIcon: View {
    let planet: PlanetImage
    let glow: UInt32
    let size: Double

    var body: some View {
        Group {
            if let image = PlanetThumbnailCache.image(planet) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Circle().fill(Color(hex: glow))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Stufe als Marke "S3" - ersetzt die Planeten, seit der Spieler Stufen
/// statt Welten waehlt. Die Farbe bleibt die der Welt hinter der Stufe, so
/// unterscheiden sich die Marken auch ohne Lesen.
/// Stufenmarke ("S4") in der Kennfarbe der Stufe - auch in der Sammlung.
struct StageBadge: View {
    let stage: Int
    let color: UInt32
    let size: Double

    var body: some View {
        Text(ArenaStage.shortName(stage))
            .font(.system(size: size * LeaderboardStyle.stageBadgeTextRatio, weight: .heavy, design: .rounded)
                .monospacedDigit())
            .foregroundStyle(Color(hex: PaletteHex.ink))
            .lineLimit(1)
            .frame(width: size, height: size)
            .background(Circle().fill(Color(hex: color).opacity(LeaderboardStyle.stageBadgeFillAlpha)))
            .overlay(Circle().stroke(Color(hex: color).opacity(LeaderboardStyle.stageBadgeStrokeAlpha),
                                     lineWidth: LeaderboardStyle.stageBadgeStrokeWidth))
    }
}

private struct StateCard<Content: View>: View {
    let planet: PlanetImage?
    let tint: UInt32
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: LeaderboardStyle.stateSpacing) {
            if let planet {
                PlanetIcon(planet: planet, glow: tint, size: LeaderboardStyle.stateIconSize)
            }
            content()
        }
        .frame(maxWidth: .infinity, minHeight: LeaderboardStyle.stateMinHeight)
        .glassCard(tint: tint)
    }
}

private struct LeaderboardRowView: View {
    let row: LeaderboardRow
    let accent: Color
    let tint: UInt32

    private var gold: Color { Color(hex: PaletteHex.gold) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PageStyle.cardCornerRadius, style: .continuous)
        HStack(spacing: MenuStyle.innerSpacing) {
            // Eigene Platzierung ist die gesuchte Information - deshalb heller
            // Standardton fuer alle Raenge, Gold nur fuer das Podium (Web).
            Text(row.rank)
                .font(.system(size: LeaderboardStyle.rankSize, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(row.isPodium ? gold : Color(hex: PaletteHex.ink))
                .frame(width: LeaderboardStyle.rankWidth, alignment: .leading)
                .minimumScaleFactor(MenuStyle.minTextScale)
                .lineLimit(1)
            if let worldId = row.worldId {
                StageBadge(stage: ArenaStage.stage(of: worldId), color: ArenaStyle.stageAccent(worldId: worldId),
                           size: LeaderboardStyle.worldIconSize)
                    .accessibilityLabel(ArenaStage.name(worldId: worldId))
            }
            VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
                Text(row.name)
                    .font(.system(size: LeaderboardStyle.nameSize, weight: .bold, design: .rounded))
                    .foregroundStyle(row.isOwn ? gold : Color(hex: PaletteHex.ink))
                    .lineLimit(1)
                Text(row.detail)
                    .font(.system(size: LeaderboardStyle.detailSize, weight: .semibold, design: .rounded).monospacedDigit())
                    .kerning(LeaderboardStyle.detailKern)
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .lineLimit(2)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            Spacer(minLength: 0)
            if let value = row.value {
                Text(value)
                    .font(.system(size: LeaderboardStyle.valueSize, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .lineLimit(1)
            }
        }
        .padding(LeaderboardStyle.rowPadding)
        .frame(maxWidth: .infinity, minHeight: LeaderboardStyle.rowMinHeight, alignment: .leading)
        .background {
            if row.isOwn { shape.fill(gold.opacity(LeaderboardStyle.ownFillAlpha)) }
        }
        .glassPanel(tint: tint, cornerRadius: PageStyle.cardCornerRadius)
        .overlay {
            if row.isOwn { shape.strokeBorder(gold.opacity(LeaderboardStyle.ownStrokeAlpha), lineWidth: MenuStyle.edgeWidth) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = ["Platz \(row.rank)", row.name]
        if let value = row.value { parts.append("\(value) Punkte") }
        // Dieses Label ersetzt das der Kinder, also auch das der
        // Stufenmarke - ohne diesen Teil fehlte die Stufe.
        if let worldId = row.worldId { parts.append(ArenaStage.name(worldId: worldId)) }
        parts.append(row.detail)
        if row.isOwn { parts.append("dein Eintrag") }
        return parts.joined(separator: ", ")
    }
}
