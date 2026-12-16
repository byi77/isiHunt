import IsiHuntCore
import SwiftUI

/// Profil nach dem Vorbild `ProfileScene.ts` (Phase 4c): Level, Bestwert,
/// Coins und Datensync, der Name samt Aenderung, Level-Fortschritt,
/// STATISTIKEN, "Sammlung ansehen" und der Kontoteil.
///
/// Abweichungen vom Web:
///
/// - Kontoteil: Das Web traegt "Profil abgleichen" und "Abmelden" hier. In der
///   App stehen sie seit Phase 4a/4b samt "Konto loeschen" in den Optionen
///   (ADR-0048); diese Seite verweist dorthin, statt sie doppelt zu fuehren.
/// - Vor dem Speichern eines neuen Namens eine Rueckfrage: Der Name ist
///   zugleich der Login (Phase 2.8/2.9). Das Web aendert ohne Rueckfrage.
/// - Kein Schiffsbild: Das Schiff zeichnet in der App SpriteKit; der
///   Level-Ring traegt hier dieselbe Information wie in der Kopfzeile.
/// - Ein Knopf zum Belohnungscode: `buildRewardCodeSection` ist im Web nicht
///   verdrahtet, die Einloeseseite (`RewardCodeScene.ts`) erreicht man dort
///   ueber "Code" im Menue. Hier fuehrt er zur eigenen Seite.
struct ProfilePage: View {
    let world: WorldDef
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void
    let onOpenCollection: () -> Void
    let onOpenSettings: () -> Void
    let onOpenRewardCode: () -> Void

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var account: AccountModel
    @State private var name = ""
    @State private var confirmRename = false
    @FocusState private var nameFocused: Bool

    private var save: SaveData { model.save }
    private var cleaned: String { PlayerName.sanitize(name) }

    var body: some View {
        ZStack {
            PageScaffold(title: "DEIN PROFIL", tint: tint, accent: accent, onBack: onBack) {
                EmptyView()
            } content: {
                ScrollView {
                    VStack(alignment: .leading, spacing: PageStyle.listSpacing) {
                        summaryCard
                        nameCard
                        statisticsCard
                        AccentButton(title: "Sammlung ansehen", icon: "circle.grid.cross.fill",
                                     accent: accent, tint: tint, wide: true, action: onOpenCollection)
                        AccentButton(title: "Belohnungscode einl\u{00F6}sen", icon: "gift.fill",
                                     accent: accent, tint: tint, wide: true, action: onOpenRewardCode)
                        accountCard
                    }
                    .padding(.bottom, PageStyle.listBottomInset)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
            if confirmRename {
                GlassConfirmation(
                    title: AccountText.renameConfirmTitle,
                    detail: AccountText.renameConfirmDetail(name: cleaned),
                    confirmTitle: "Speichern", accent: accent, tint: tint,
                    onCancel: { confirmRename = false },
                    onConfirm: {
                        confirmRename = false
                        submit()
                    }
                )
            }
        }
        .animation(.spring(duration: MenuStyle.pressSpring), value: confirmRename)
        .onAppear {
            name = PlayerName.sanitize(save.playerName)
            account.clearRenameStatus()
        }
    }

    // MARK: Profilkarte

    private var summaryCard: some View {
        let progress = ProgressionSystem.getLevelProgress(save)
        return HStack(spacing: MenuStyle.innerSpacing) {
            LevelRing(level: progress.level, ratio: progress.ratio, accent: accent)
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                Text(save.playerName.isEmpty ? "Level \(progress.level)" : save.playerName)
                    .font(.system(size: ProfileStyle.nameSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
                Text("LEVEL \(progress.level)")
                    .font(.system(size: ProfileStyle.levelSize, weight: .bold, design: .rounded))
                    .kerning(ProfileStyle.levelKern)
                    .foregroundStyle(Color(hex: PaletteHex.gold))
                Text("Bestwert \(GermanNumber.int(save.bestScore)) \u{00B7} \(GermanNumber.int(save.coins)) Coins")
                    .font(.system(size: ProfileStyle.summarySize, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                Text("Zuletzt: \(ArenaStage.name(worldId: world.id)) \u{00B7} \(account.syncStatus.label(outboxSaveFailed: account.outboxSaveFailed))")
                    .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .glassCard(tint: tint)
        .accessibilityElement(children: .combine)
    }

    // MARK: Name (ProfileScene.saveProfile)

    private var nameCard: some View {
        let progress = ProgressionSystem.getLevelProgress(save)
        return VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText("DEIN NAME", color: accent)
                .accessibilityAddTraits(.isHeader)
            GlassField(icon: "person.fill", placeholder: "Name eingeben", text: $name, secure: false,
                       focused: nameFocused, accent: accent, tint: tint)
                .focused($nameFocused)
                .textContentType(.nickname)
                .submitLabel(.done)
                .onSubmit(requestSave)
                // Wie das Web bei jeder Eingabe: nur Buchstaben und Ziffern,
                // hoechstens vier Ziffern, 16 Zeichen, Anfang gross.
                .onChange(of: name) { _, next in
                    let sanitized = PlayerName.sanitize(next)
                    if sanitized != next { name = sanitized }
                    if !sanitized.isEmpty, account.renameStatus?.tone == .warning { account.clearRenameStatus() }
                }
            Text(AccountText.nameRule)
                .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
            AccentButton(title: "Speichern", icon: "checkmark", accent: accent, tint: tint,
                         enabled: !cleaned.isEmpty && !account.busy && !account.pullBusy, wide: true,
                         action: requestSave)
                .overlay { if account.busy { ProgressView().tint(accent) } }
            if let line = statusLine {
                Label(line.text, systemImage: line.tone == .working ? "hourglass" : "exclamationmark.triangle.fill")
                    .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                    .foregroundStyle(line.tone == .warning ? Color(hex: PaletteHex.gold) : Color(hex: PaletteHex.inkDim))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            Divider().overlay(.white.opacity(MenuStyle.trackAlpha))
            Text(progress.xpNeeded == 0
                ? "Level \(progress.level)  \u{00B7}  MAX LEVEL"
                : "Level \(progress.level)  \u{00B7}  \(GermanNumber.int(progress.xpInLevel)) / \(GermanNumber.int(progress.xpNeeded)) XP")
                .font(.system(size: PageStyle.toggleDetailSize, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: PaletteHex.inkDim))
            GlowBar(ratio: progress.xpNeeded == 0 ? 1 : progress.ratio, accent: accent, height: PageStyle.progressHeight)
        }
        .glassCard(tint: tint)
    }

    /// Statuszeile: laufende Aenderung oder ihr Fehler; sonst ein Name, der
    /// noch auf den Server wartet oder dort abgelehnt wurde.
    private var statusLine: AccountStatus? {
        if let status = account.renameStatus { return status }
        if let notice = account.pendingNameNotice { return AccountStatus(text: notice, tone: .warning) }
        if save.pendingPlayerName != nil { return AccountStatus(text: AccountText.renamePending, tone: .warning) }
        return nil
    }

    private func requestSave() {
        guard !account.busy else { return }
        nameFocused = false
        guard !cleaned.isEmpty else {
            account.clearRenameStatus()
            return
        }
        account.clearPendingNameNotice()
        // Unveraenderter Name: keine Rueckfrage, die Aufrufe gehen trotzdem
        // raus wie im Web (sie gleichen Login und Anzeige erneut an).
        if cleaned == save.playerName {
            submit()
        } else {
            confirmRename = true
        }
    }

    private func submit() {
        let target = cleaned
        Task {
            if await account.rename(to: target) { onBack() }
        }
    }

    // MARK: Statistik (ProfileScene.ts, STATISTIKEN)

    private var statisticsCard: some View {
        let stats = ProfileStatistics(save)
        let rows: [(String, String)] = [
            ("RUNS GESAMT", GermanNumber.int(stats.totalRuns)),
            ("SPIELZEIT", stats.playTime),
            ("PUNKTE GESAMT", GermanNumber.int(stats.totalScore)),
            ("\u{00D8} PRO RUN", GermanNumber.int(stats.averageScore)),
            ("RELIKTE", GermanNumber.int(stats.totalRelics)),
            ("BESTE KETTE", GermanNumber.int(stats.bestCombo)),
            ("COINS VERDIENT", GermanNumber.int(stats.totalCoinsEarned)),
            ("COINS AUSGEGEBEN", GermanNumber.int(stats.coinsSpent)),
        ]
        let columns = Array(repeating: GridItem(.flexible(), alignment: .leading), count: ProfileStyle.statColumns)
        return VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText("STATISTIKEN", color: accent)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, alignment: .leading, spacing: ProfileStyle.statSpacing) {
                ForEach(rows, id: \.0) { label, value in
                    VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                        Text(label)
                            .font(.system(size: ProfileStyle.statLabelSize, weight: .bold, design: .rounded))
                            .kerning(ProfileStyle.statLabelKern)
                            .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        Text(value)
                            .font(.system(size: ProfileStyle.statValueSize, weight: .bold, design: .rounded).monospacedDigit())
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

    // MARK: Konto (ProfileScene.buildAccountSection)

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText("PROFIL & GER\u{00C4}TE", color: accent)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: MenuStyle.innerSpacing) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: MenuStyle.goalSymbolSize, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: MenuStyle.tabIconBox)
                VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                    Text(account.signedInAlias ?? "angemeldetes Profil")
                        .font(.system(size: AccountStyle.accountNameSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                        .lineLimit(1)
                    Text(SyncText.pendingChanges(account.pendingRuns))
                        .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            AccentButton(title: "Abgleichen und Abmelden", icon: "gearshape.fill",
                         accent: Color(hex: PaletteHex.inkDim), tint: tint, wide: true, action: onOpenSettings)
        }
        .glassCard(tint: tint)
    }
}
