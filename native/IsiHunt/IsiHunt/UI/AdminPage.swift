import IsiHuntCore
import SwiftUI

/// Wartungsbereich nach dem Vorbild der Web-Szenen `AdminStatsScene`,
/// `AdminUsersScene` und `AdminRewardCodesScene` (Entscheidung E4). Die drei
/// Web-Unterseiten sind hier Reiter einer Seite.
///
/// Erreichbar nur angemeldet (ohne Konto gibt es die App nicht, ADR-0026)
/// und versteckt: dreimal auf die Versionsnummer in den Optionen tippen. Die
/// Seite oeffnet sich erst, wenn der Server das Konto als Admin bestaetigt
/// hat (`MenuView.openAdminIfGranted`); die Werkzeuge pruefen hier noch
/// einmal (`AdminModel`), falls die Rechte mitten in der Sitzung entfallen; die PIN des Webs entfaellt - sie stand im Quelltext
/// und schuetzte nichts, was der Server nicht ohnehin prueft.
///
/// Bewusst nicht uebernommen aus dem Web-Wartungsbildschirm (`AdminScene`):
/// Update pruefen und Neuladen erzwingen (Web-Cache; die App kommt ueber den
/// App Store), Layout- und Ton-Diagnose, Pixel-Lineal und "Spielstand pruefen
/// & speichern" - alles Werkzeuge fuer Browser-Eigenheiten ohne Gegenstueck
/// in der App.
struct AdminPage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var account: AccountModel
    @StateObject private var admin = AdminModel()
    @State private var tab = Tab.stats
    @State private var alias = ""
    @State private var count = ""
    @FocusState private var focusedField: Field?

    enum Tab: Hashable {
        case stats, users, codes
    }

    enum Field: Hashable {
        case alias, count
    }

    var body: some View {
        PageScaffold(title: AdminText.title, tint: tint, accent: accent, onBack: onBack) {
            EmptyView()
        } content: {
            VStack(spacing: PageStyle.listSpacing) {
                if admin.access == .granted {
                    GlassSegments(options: [(Tab.stats, "Statistik"), (.users, "Profile"), (.codes, "Codes")],
                                  selection: $tab, accent: accent, tint: tint)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: PageStyle.listSpacing) {
                        switch admin.access {
                        case .checking: accessCard(AdminText.checking, icon: "hourglass", retry: false)
                        case .denied: accessCard(AdminText.notAdmin, icon: "lock.fill", retry: false)
                        case .failed(let message): accessCard(message, icon: "exclamationmark.triangle.fill", retry: true)
                        case .granted:
                            switch tab {
                            case .stats: statsTab
                            case .users: usersCard
                            case .codes: codesTab
                            }
                        }
                        Text("\(AppVersion.label) \u{00B7} Native App")
                            .font(.system(size: PageStyle.versionTextSize, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color(hex: PageStyle.versionInk).opacity(PageStyle.versionAlpha))
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.bottom, PageStyle.listBottomInset)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .onAppear { admin.attach(account.makeAdminService()) }
    }

    // MARK: Zugang

    private func accessCard(_ text: String, icon: String, retry: Bool) -> some View {
        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText("ZUGANG", color: accent)
                .accessibilityAddTraits(.isHeader)
            Label(text, systemImage: icon)
                .font(.system(size: PageStyle.cardBodySize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .fixedSize(horizontal: false, vertical: true)
            Text(AdminText.serverOnlyHint)
                .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
            if retry {
                AccentButton(title: "Erneut pr\u{00FC}fen", icon: "arrow.clockwise", accent: accent, tint: tint,
                             enabled: !admin.busy, wide: true) { Task { await admin.loadDashboard() } }
            }
        }
        .glassCard(tint: tint)
    }

    // MARK: Statistik (AdminStatsScene)

    @ViewBuilder
    private var statsTab: some View {
        if let dashboard = admin.dashboard {
            summaryCard(dashboard)
            EyebrowText("PROFILE \u{00B7} \(GermanNumber.int(dashboard.users.count))", color: accent)
                .accessibilityAddTraits(.isHeader)
            if dashboard.users.isEmpty {
                Text(AdminText.noProfiles)
                    .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
            }
            LazyVStack(spacing: PageStyle.listSpacing) {
                ForEach(Array(dashboard.users.enumerated()), id: \.offset) { _, user in userRow(user) }
            }
        }
        if let status = admin.statsStatus { statusLine(status) }
        AccentButton(title: "Aktualisieren", icon: "arrow.clockwise", accent: accent, tint: tint,
                     enabled: !admin.busy, wide: true) { Task { await admin.loadDashboard() } }
    }

    private func summaryCard(_ dashboard: AdminDashboard) -> some View {
        let rows: [(String, String)] = [
            ("PROFILE", GermanNumber.int(dashboard.profileCount)),
            ("GESPIELT", GermanNumber.int(dashboard.playedProfileCount)),
            ("RUNS", GermanNumber.int(dashboard.totalRuns)),
            ("SPIELZEIT", ProfileRules.formatPlayTime(dashboard.totalPlayTimeMs)),
            ("COINS", GermanNumber.int(dashboard.totalCoinsEarned)),
            ("IN TASCHEN", "\(GermanNumber.int(dashboard.totalCoinsHeld)) C"),
            ("DAILYS", GermanNumber.int(dashboard.totalDailyRuns)),
            ("EP", GermanNumber.int(dashboard.totalXp)),
            ("ERFOLGE", GermanNumber.int(dashboard.totalAchievements)),
            ("BESTWERT", GermanNumber.int(dashboard.highestScore)),
        ]
        let columns = Array(repeating: GridItem(.flexible(), alignment: .leading), count: AdminStyle.summaryColumns)
        return VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText(AdminText.statsTitle, color: accent)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, alignment: .leading, spacing: AdminStyle.summarySpacing) {
                ForEach(rows, id: \.0) { label, value in
                    VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                        Text(label)
                            .font(.system(size: AdminStyle.summaryLabelSize, weight: .bold, design: .rounded))
                            .kerning(AdminStyle.summaryLabelKern)
                            .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        Text(value)
                            .font(.system(size: AdminStyle.summaryValueSize, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color(hex: PaletteHex.ink))
                            .lineLimit(1)
                            .minimumScaleFactor(MenuStyle.minTextScale)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .glassCard(tint: tint)
    }

    /// Dieselben Angaben wie `AdminStatsScene.renderUser`, untereinander statt
    /// in zwei Spalten.
    private func userRow(_ user: AdminUserStats) -> some View {
        VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
            HStack(alignment: .firstTextBaseline) {
                Text(user.playerName)
                    .font(.system(size: AdminStyle.userNameSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .lineLimit(1)
                Spacer(minLength: MenuStyle.innerSpacing)
                Text("Verdient \(GermanNumber.int(user.totalCoinsEarned)) C")
                    .font(.system(size: AdminStyle.userDetailSize, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.gold))
            }
            detailLine("Level \(user.level) \u{00B7} \(GermanNumber.int(user.totalRuns)) Runs \u{00B7} Spielzeit \(ProfileRules.formatPlayTime(user.totalPlayTimeMs))")
            detailLine("Tasche \(GermanNumber.int(user.currentCoins)) C \u{00B7} \(GermanNumber.int(user.totalDailyRuns)) Dailys")
            detailLine("\(GermanNumber.int(user.totalXp)) EP \u{00B7} \(user.achievementCount) Erfolge \u{00B7} Bestwert \(GermanNumber.int(user.bestScore))")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(tint: tint)
        .accessibilityElement(children: .combine)
    }

    private func detailLine(_ text: String) -> some View {
        Text(text)
            .font(.system(size: AdminStyle.userDetailSize, design: .rounded).monospacedDigit())
            .foregroundStyle(Color(hex: PaletteHex.inkDim))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Profil-Werkzeuge (AdminUsersScene)

    private var usersCard: some View {
        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText(AdminText.usersTitle, color: accent)
                .accessibilityAddTraits(.isHeader)
            Text(AdminText.usersHint)
                .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim))
                .fixedSize(horizontal: false, vertical: true)
            // Wie im Web nicht automatisch fokussiert: Die Tastatur soll nicht
            // ungefragt die halbe Seite verdecken.
            GlassField(icon: "person.fill", placeholder: AdminText.aliasPlaceholder, text: $alias, secure: false,
                       focused: focusedField == .alias, accent: accent, tint: tint)
                .focused($focusedField, equals: .alias)
                .submitLabel(.done)
                .onChange(of: alias) { _, _ in admin.aliasChanged() }
            HStack(spacing: MenuStyle.chipSpacing) {
                AccentButton(title: AdminText.boostButton, icon: "arrow.up.circle.fill", accent: accent, tint: tint,
                             enabled: !admin.busy, wide: true) {
                    focusedField = nil
                    Task { await admin.boost(alias: alias) }
                }
                AccentButton(title: admin.resetArmed ? AdminText.resetConfirmButton : AdminText.resetButton,
                             icon: "arrow.counterclockwise", accent: Color(hex: PaletteHex.danger), tint: tint,
                             enabled: !admin.busy, wide: true) {
                    focusedField = nil
                    Task { await admin.reset(alias: alias) }
                }
            }
            if let status = admin.userStatus { statusLine(status) }
        }
        .glassCard(tint: tint)
    }

    // MARK: Belohnungscodes (AdminRewardCodesScene)

    @ViewBuilder
    private var codesTab: some View {
        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText(AdminText.codesTitle, color: accent)
                .accessibilityAddTraits(.isHeader)
            Text(AdminText.codesHint)
                .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(AdminConfig.presets) { preset in presetRow(preset) }
        }
        .glassCard(tint: tint)

        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            if let preset = admin.selectedPreset {
                Text("AUSGEW\u{00C4}HLT: \(preset.label)")
                    .font(.system(size: PageStyle.cardBodySize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.gold))
                Text(preset.package.grants.map(RewardCodeText.grantLine).joined(separator: ", "))
                    .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    .fixedSize(horizontal: false, vertical: true)
            }
            GlassField(icon: "number", placeholder: AdminText.countPlaceholder, text: $count, secure: false,
                       focused: focusedField == .count, accent: accent, tint: tint)
                .focused($focusedField, equals: .count)
                .keyboardType(.numberPad)
                .monospacedDigit()
                .onChange(of: count) { _, next in
                    let display = AdminRules.displayCount(next)
                    if display != next { count = display }
                }
            AccentButton(title: "Erzeugen", icon: "wand.and.stars", accent: accent, tint: tint,
                         enabled: !admin.busy && AdminRules.codeCount(count) != nil, wide: true) {
                focusedField = nil
                Task { await admin.generate(countText: count) }
            }
            .overlay { if admin.busy { ProgressView().tint(accent) } }
            if let status = admin.codesStatus { statusLine(status) }
        }
        .glassCard(tint: tint)

        if !admin.codes.isEmpty { codesCard }
    }

    private func presetRow(_ preset: AdminRewardPreset) -> some View {
        let selected = preset.id == admin.selectedPresetId
        return Button {
            admin.selectedPresetId = preset.id
        } label: {
            HStack(spacing: MenuStyle.innerSpacing) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: AdminStyle.presetIconSize, weight: .semibold))
                    .foregroundStyle(selected ? accent : Color(hex: PaletteHex.inkDim))
                VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                    Text(preset.label)
                        .font(.system(size: PageStyle.toggleTitleSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                    Text(preset.description)
                        .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: MenuStyle.minTouchTarget)
            .padding(.horizontal, MenuStyle.innerSpacing)
            .background {
                RoundedRectangle(cornerRadius: PageStyle.actionCornerRadius, style: .continuous)
                    .fill(accent.opacity(selected ? AdminStyle.presetSelectedAlpha : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .disabled(admin.busy)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var codesCard: some View {
        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText("CODES", color: accent)
                .accessibilityAddTraits(.isHeader)
            Label(AdminText.codesWarning, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.gold))
                .fixedSize(horizontal: false, vertical: true)
            AccentButton(title: "Alle kopieren", icon: "doc.on.doc.fill", accent: accent, tint: tint,
                         wide: true) { admin.copyCodes() }
            LazyVStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
                ForEach(Array(admin.codes.enumerated()), id: \.offset) { _, code in
                    Text(RewardCodeRules.format(code) ?? code)
                        .font(.system(size: AdminStyle.codeTextSize, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                }
            }
            .textSelection(.enabled)
        }
        .glassCard(tint: tint)
    }

    // MARK: Statuszeile

    private func statusLine(_ status: AdminStatus) -> some View {
        let color: Color
        let icon: String
        switch status.tone {
        case .working: (color, icon) = (Color(hex: PaletteHex.inkDim), "hourglass")
        case .success: (color, icon) = (Color(hex: PaletteHex.success), "checkmark.circle.fill")
        case .warning: (color, icon) = (Color(hex: PaletteHex.gold), "exclamationmark.triangle.fill")
        }
        return Label(status.text, systemImage: icon)
            .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.updatesFrequently)
    }
}
