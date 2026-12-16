import IsiHuntCore
import SwiftUI

/// Rangliste nach dem Vorbild `LeaderboardScene.ts`: drei getrennte
/// Wertungen (Jagd, Endlos, Duelle), fuer die Jagd ein Weltfilter mit "alle
/// Welten" als Voreinstellung, eigene Eintraege in Gold, dazu Laden,
/// Leerzustand und Fehler mit "Wiederholen".
///
/// Regeln, Texte und Auswertung liegen in `LeaderboardRules` (Core,
/// getestet); hier bleibt nur die Darstellung.
///
/// Abweichungen vom Web: Der Hintergrund wechselt beim Stufenfilter nicht mit
/// (die Kulisse ist die eine Menue-Szene), und die Liste laesst sich zum
/// Neuladen herunterziehen. Gefiltert wird weiter nach Welt-ID; der Spieler
/// sieht sie als Stufe (Arena, N-16).
struct LeaderboardPage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var account: AccountModel
    @State private var mode = LeaderboardMode.hunt
    /// `nil` heisst: alle Stufen zusammen - der Normalfall im Web.
    @State private var filter: String?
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

    private var query: LeaderboardQuery { LeaderboardQuery(mode: mode, worldId: filter) }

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
        .onChange(of: mode) { _, _ in filter = nil }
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
        content = LeaderboardRules.content(result, filtered: query.worldId != nil, pending: pending)
    }

    // MARK: Kopf je Wertung

    @ViewBuilder
    private var header: some View {
        switch mode {
        case .hunt:
            WorldFilter(filter: $filter, level: model.save.level, accent: accent, tint: tint)
        case .endless:
            intro(LeaderboardText.endlessTitle, LeaderboardText.endlessSubtitle)
        case .duel:
            intro(LeaderboardText.duelTitle, LeaderboardText.duelSubtitle)
        }
    }

    private func intro(_ title: String, _ subtitle: String) -> some View {
        VStack(spacing: MenuStyle.lineSpacing) {
            Text(title)
                .font(.system(size: LeaderboardStyle.filterTitleSize, weight: .heavy, design: .rounded))
                .kerning(PageStyle.cardMetaKern)
                .foregroundStyle(Color(hex: PaletteHex.ink))
            Text(subtitle)
                .font(.system(size: LeaderboardStyle.filterHintSize, weight: .medium, design: .rounded))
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
            StateCard(planet: WorldStyle.arena.deep.planet, tint: tint) {
                message(text, color: Color(hex: PaletteHex.inkDim))
            }
        case .failed(let failure)?:
            StateCard(planet: WorldStyle.arena.deep.planet, tint: tint) {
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

// MARK: Stufenfilter

/// Stern fuer "alle Stufen", danach je Stufe eine Marke - wie `buildWorldTabs`.
/// Nur freigeschaltete Stufen sind waehlbar; gesperrte stehen blass da,
/// damit man sieht, was noch kommt.
private struct WorldFilter: View {
    @Binding var filter: String?
    let level: Int
    let accent: Color
    let tint: UInt32

    var body: some View {
        let selected = filter.map(Worlds.get)
        VStack(spacing: MenuStyle.lineSpacing) {
            ScrollView(.horizontal) {
                HStack(spacing: LeaderboardStyle.filterSpacing) {
                    allButton
                    ForEach(Worlds.all, id: \.id) { world in
                        worldButton(world)
                    }
                }
                .padding(.horizontal, PageStyle.segmentInset)
            }
            .scrollIndicators(.hidden)
            .frame(height: LeaderboardStyle.filterHitSize + PageStyle.segmentInset * 2)
            .glassPanel(tint: tint, cornerRadius: (LeaderboardStyle.filterHitSize + PageStyle.segmentInset * 2) / 2)
            Text(selected.map { ArenaStage.label(worldId: $0.id) } ?? LeaderboardText.allWorlds)
                .font(.system(size: LeaderboardStyle.filterTitleSize, weight: .heavy, design: .rounded))
                .kerning(PageStyle.cardMetaKern)
                .foregroundStyle(selected.map { Color(hex: WorldStyle.of($0.id).deep.auroraA) } ?? Color(hex: PaletteHex.ink))
            Text(selected == nil ? LeaderboardText.filterHintAll : LeaderboardText.filterHintFiltered)
                .font(.system(size: LeaderboardStyle.filterHintSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
        }
    }

    private var allButton: some View {
        let active = filter == nil
        return Button {
            filter = nil
        } label: {
            Image(systemName: "star.fill")
                .font(.system(size: active ? LeaderboardStyle.filterStarSelectedSize : LeaderboardStyle.filterStarSize,
                              weight: .bold))
                .foregroundStyle(Color(hex: PaletteHex.gold))
                .opacity(active ? 1 : LeaderboardStyle.filterUnselectedAlpha)
                .frame(width: LeaderboardStyle.filterHitSize, height: LeaderboardStyle.filterHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel("Alle Stufen")
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }

    private func worldButton(_ world: WorldDef) -> some View {
        let open = world.unlockLevel <= level
        let active = world.id == filter
        let style = WorldStyle.of(world.id)
        let size = active ? LeaderboardStyle.filterSelectedIconSize : LeaderboardStyle.filterIconSize
        return Button {
            filter = world.id
        } label: {
            StageBadge(stage: ArenaStage.stage(of: world.id), color: style.deep.auroraA, size: size)
                .opacity(open ? (active ? 1 : LeaderboardStyle.filterUnselectedAlpha) : LeaderboardStyle.filterLockedAlpha)
                .saturation(open ? 1 : 0)
                .frame(width: LeaderboardStyle.filterHitSize, height: LeaderboardStyle.filterHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .disabled(!open)
        .accessibilityLabel(open ? ArenaStage.name(worldId: world.id)
            : "\(ArenaStage.name(worldId: world.id)), ab Level \(world.unlockLevel)")
        .accessibilityAddTraits(active ? [.isSelected] : [])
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
private struct StageBadge: View {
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
                StageBadge(stage: ArenaStage.stage(of: worldId), color: WorldStyle.of(worldId).deep.auroraA,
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
        parts.append(row.detail)
        if row.isOwn { parts.append("dein Eintrag") }
        return parts.joined(separator: ", ")
    }
}
