import IsiHuntCore
import SwiftUI

/// Optionen nach dem Vorbild `SettingsView.ts` - nur, was die App heute
/// tatsaechlich auswertet:
///
/// - Ton: `RunSetup` reicht `soundEnabled` an `SoundPlayer` weiter.
/// - Haptik: `RunSetup` an `Haptics`, das Menue an `sensoryFeedback`.
/// - Tageslauf-Erinnerung: `DailyReminderModel` plant lokale Mitteilungen.
///
/// Effektstufe und "Bildrate anzeigen" stehen im Spielstand, aber keine
/// native Stelle liest sie bisher - ein Schalter ohne Wirkung waere eine
/// Behauptung. Sie stehen deshalb sichtbar als "kommt" da.
///
/// Konto: angemeldet als <Name>, Stand des Uploads mit "Profil abgleichen"
/// und Abmelden - wie der Kontoteil von `ProfileScene.ts`. Dazu, nur nativ,
/// "Konto loeschen" (Apple 5.1.1(v)). Ganz unten die Versionsnummer.
struct SettingsPage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void
    /// Wie im Web (`SettingsView.ts`, "Profil \u{00F6}ffnen").
    let onOpenProfile: () -> Void
    /// Im Web der Knopf "Code" im Kopf des Menues (`MenuView.ts`).
    let onOpenRewardCode: () -> Void
    /// Wartungsbereich - dreimal auf die Versionsnummer (`AdminStyle`).
    let onOpenAdmin: () -> Void

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var account: AccountModel
    @EnvironmentObject private var reminders: DailyReminderModel
    @EnvironmentObject private var push: DuelPushModel
    @StateObject private var feedback = FeedbackModel()
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var showLicenses = false

    private var save: SaveData { model.save }

    var body: some View {
        ZStack {
            PageScaffold(title: "OPTIONEN", tint: tint, accent: accent, onBack: onBack) {
                EmptyView()
            } content: {
                ScrollView {
                    VStack(alignment: .leading, spacing: PageStyle.listSpacing) {
                        section("FEEDBACK") {
                            toggleRow(title: "Ton", detail: "Spielt\u{00F6}ne und Effekte in der Jagd",
                                      icon: "speaker.wave.2.fill", isOn: save.soundEnabled) { $0.soundEnabled.toggle() }
                            Divider().overlay(.white.opacity(MenuStyle.trackAlpha))
                            toggleRow(title: "Haptik", detail: "Vibration bei Treffern und Aktionen",
                                      icon: "iphone.radiowaves.left.and.right", isOn: save.hapticsEnabled) { $0.hapticsEnabled.toggle() }
                        }
                        section("MITTEILUNGEN") {
                            reminderRow
                            Divider().overlay(.white.opacity(MenuStyle.trackAlpha))
                            duelListRow
                        }
                        section("GRAFIK") {
                            pendingRow(title: "Effektstufe", detail: "Voll, Mittel, Sparsam - folgt, sobald die App Effekte abstuft.",
                                       icon: "wand.and.stars")
                            Divider().overlay(.white.opacity(MenuStyle.trackAlpha))
                            pendingRow(title: "Bildrate anzeigen",
                                       detail: "Die Messung steht vorerst immer auf der Ergebnisseite.",
                                       icon: "speedometer")
                        }
                        section("KONTO") {
                            accountRow
                            connectionsRow
                            AccentButton(title: "Profil \u{00F6}ffnen", icon: "person.crop.circle",
                                         accent: accent, tint: tint, enabled: !account.busy, wide: true,
                                         action: onOpenProfile)
                            AccentButton(title: "Belohnungscode einl\u{00F6}sen", icon: "gift.fill",
                                         accent: accent, tint: tint, enabled: !account.busy, wide: true,
                                         action: onOpenRewardCode)
                            Divider().overlay(.white.opacity(MenuStyle.trackAlpha))
                            if let note = account.signOutNote {
                                Label(note, systemImage: "arrow.triangle.2.circlepath")
                                    .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if let error = account.signOutError {
                                Label(error, systemImage: "exclamationmark.triangle.fill")
                                    .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                                    .foregroundStyle(Color(hex: PaletteHex.gold))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            AccentButton(title: "Abmelden", icon: "rectangle.portrait.and.arrow.right",
                                         accent: Color(hex: PaletteHex.inkDim), tint: tint,
                                         enabled: !account.busy, wide: true) { confirmSignOut = true }
                            Divider().overlay(.white.opacity(MenuStyle.trackAlpha))
                            syncRow
                            AccentButton(title: "Profil abgleichen", icon: "arrow.triangle.2.circlepath",
                                         accent: accent, tint: tint,
                                         enabled: !account.busy && account.syncStatus != .syncing, wide: true) {
                                account.requestUpload()
                                account.pullIfDue(force: true)
                            }
                            Divider().overlay(.white.opacity(MenuStyle.trackAlpha))
                            // Bewusst zuletzt und in Warnfarbe: die einzige
                            // Handlung hier, die sich nicht zuruecknehmen laesst.
                            AccentButton(title: "Konto l\u{00F6}schen", icon: "trash",
                                         accent: Color(hex: PaletteHex.danger), tint: tint,
                                         enabled: !account.busy, wide: true) {
                                account.clearDeleteError()
                                confirmDelete = true
                            }
                        }
                        section("IMPRESSUM") {
                            VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
                                Text("PROGRAMMIERT VON BYI77")
                                Text("BESONDERER DANK AN MEINE TESTER")
                            }
                            .font(.system(size: PageStyle.cardMetaSize, weight: .bold, design: .rounded))
                            .kerning(PageStyle.cardMetaKern)
                            .foregroundStyle(Color(hex: PaletteHex.ink))
                            Text("F\u{00FC}r eure aussergew\u{00F6}hnliche Unterst\u{00FC}tzung bei der Planung, mit Vorschl\u{00E4}gen und Ideen, beim Testen und Bugfixen. Eure Neugier und ehrlichen R\u{00FC}ckmeldungen machen isiHunt mutiger, sch\u{00F6}ner und immer ein bisschen besser.")
                                .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                                .fixedSize(horizontal: false, vertical: true)
                            Link(destination: LegalLinks.privacyPolicy) {
                                Label("Datenschutzerkl\u{00E4}rung", systemImage: "hand.raised.fill")
                                    .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded))
                                    .foregroundStyle(accent)
                                    .frame(minHeight: MenuStyle.minTouchTarget, alignment: .leading)
                            }
                            Button { showLicenses = true } label: {
                                Label("Lizenzen", systemImage: "doc.text.fill")
                                    .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded))
                                    .foregroundStyle(accent)
                                    .frame(minHeight: MenuStyle.minTouchTarget, alignment: .leading)
                            }
                            .sheet(isPresented: $showLicenses) { LicensesSheet(accent: accent) }
                            Text("Dein Spielstand wird automatisch auf diesem Ger\u{00E4}t gespeichert.")
                                .font(.system(size: PageStyle.cardMetaSize, design: .rounded))
                                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        }
                        VersionLabel(onMaintenance: onOpenAdmin)
                    }
                    .padding(.bottom, PageStyle.listBottomInset)
                }
                .scrollIndicators(.hidden)
            }
            FeedbackOverlay(model: feedback, tint: tint)
            if confirmSignOut {
                GlassConfirmation(
                    title: "Abmelden?",
                    detail: "Dein Profil bleibt auf dem Server. Noch wartende L\u{00E4}ufe werden vorher hochgeladen - klappt das nicht, bleibst du angemeldet.",
                    confirmTitle: "Abmelden", accent: Color(hex: PaletteHex.danger), tint: tint,
                    onCancel: { confirmSignOut = false },
                    onConfirm: {
                        confirmSignOut = false
                        Task { await account.signOut() }
                    }
                )
            }
            if confirmDelete {
                DeleteAccountDialog(
                    alias: account.signedInAlias,
                    appleConfirmation: account.currentSession?.isLinked(to: .apple) ?? false, busy: account.busy, error: account.deleteError, tint: tint,
                    onCancel: { confirmDelete = false },
                    onConfirm: { typed in
                        Task {
                            // Bei Erfolg wechselt die App ohnehin zum
                            // Konto-Bildschirm; bei Fehler bleibt der Dialog
                            // mit dem Grund offen.
                            if await account.deleteAccount(confirmation: typed) { confirmDelete = false }
                        }
                    }
                )
            }
        }
        .animation(.spring(duration: MenuStyle.pressSpring), value: confirmSignOut)
        .animation(.spring(duration: MenuStyle.pressSpring), value: confirmDelete)
    }

    /// Tageslauf-Erinnerung (`DailyReminderModel`). Kein `toggleRow`: Das
    /// Einschalten wartet auf die Erlaubnis von iOS und kann scheitern -
    /// der Schalter zeigt deshalb immer den gespeicherten Stand, nie den
    /// gewuenschten.
    private var reminderRow: some View {
        let enabled = save.dailyReminderEnabled
        var detail = DailyReminderCopy.detail
        if enabled, let next = reminders.nextReminder { detail += "\n" + DailyReminderCopy.next(next) }
        return VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
            Toggle(isOn: Binding(
                get: { enabled },
                set: { wanted in Task { await reminders.setEnabled(wanted, model: model) } }
            )) {
                rowLabel(title: DailyReminderCopy.title, detail: detail, icon: "bell.badge.fill", dimmed: false)
            }
            .tint(accent)
            .disabled(reminders.requesting)
            .frame(minHeight: MenuStyle.minTouchTarget)
            .accessibilityIdentifier("dailyReminderToggle")
            if let hint = reminders.permissionHint {
                Label(hint, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.gold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("dailyReminderHint")
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    Link(destination: url) {
                        Label(DailyReminderCopy.openSettings, systemImage: "gearshape.fill")
                            .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded))
                            .foregroundStyle(accent)
                            .frame(minHeight: MenuStyle.minTouchTarget, alignment: .leading)
                    }
                }
            }
        }
    }

    /// Duell-Liste (Phase 2.79). Wie `reminderRow` zeigt der Schalter den
    /// Stand des Servers, nicht den Wunsch: Einschalten kann am Netz oder an
    /// der Erlaubnis von iOS scheitern.
    private var duelListRow: some View {
        let listed = push.membership?.optedIn ?? false
        return VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
            Toggle(isOn: Binding(
                get: { listed },
                set: { wanted in Task { await push.setListed(wanted) } }
            )) {
                rowLabel(title: DuelPushText.toggleTitle, detail: DuelPushText.toggleDetail,
                         icon: "person.2.wave.2.fill", dimmed: false)
            }
            .tint(accent)
            .disabled(push.busy || push.membership == nil)
            .frame(minHeight: MenuStyle.minTouchTarget)
            .accessibilityIdentifier("duelListToggle")
            if let hint = push.hint {
                Label(hint, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.gold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("duelListHint")
            }
        }
    }

    /// "Angemeldet als <Name>" - der Name wie in `ProfileScene.ts`
    /// (`AuthSystem.currentAlias()`).
    private var accountRow: some View {
        HStack(spacing: MenuStyle.innerSpacing) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: MenuStyle.goalSymbolSize, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: MenuStyle.tabIconBox)
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                Text("Angemeldet als")
                    .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                Text(account.signedInAlias ?? "angemeldetes Profil")
                    .font(.system(size: AccountStyle.accountNameSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .lineLimit(1)
                    .minimumScaleFactor(MenuStyle.minTextScale)
            }
            Spacer(minLength: 0)
            if account.busy { ProgressView().tint(accent) }
        }
        .frame(minHeight: MenuStyle.minTouchTarget)
        .accessibilityElement(children: .combine)
    }

    /// "Anmelden mit": welche Wege zu diesem Konto fuehren, und Knoepfe zum
    /// Verbinden (SOCIAL_LOGIN_PLAN.md Schritt 5). Trennen gibt es bewusst
    /// nicht: Supabase verlangt zwei Identitaeten, und ein Fehlgriff saehe aus
    /// wie ein verlorenes Konto.
    @ViewBuilder
    private var connectionsRow: some View {
        if let session = account.currentSession {
            let names = (session.isPinAccount ? [SocialLoginText.pinName] : [])
                + SocialProvider.allCases.filter { session.isLinked(to: $0) }.map(\.displayName)
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                rowLabel(title: SocialLoginText.connectedTitle, detail: names.joined(separator: " \u{00B7} "),
                         icon: "link", dimmed: false)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("accountConnections")
                ForEach(SocialProvider.allCases.filter { !session.isLinked(to: $0) && account.isAvailable($0) },
                        id: \.self) { provider in
                    AccentButton(title: SocialLoginText.connect(provider),
                                 icon: provider == .apple ? "apple.logo" : "g.circle.fill",
                                 accent: accent, tint: tint, enabled: !account.busy, wide: true) {
                        Task { await account.link(provider) }
                    }
                }
                if let status = account.linkStatus {
                    Label(status.text, systemImage: status.tone == .warning ? "exclamationmark.triangle.fill"
                        : status.tone == .working ? "hourglass" : "checkmark.circle.fill")
                        .font(.system(size: PageStyle.toggleDetailSize, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(hex: status.tone == .warning ? PaletteHex.gold : PaletteHex.inkDim))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// ProfileScene.ts: Datensync-Zeile und "N ausstehende Aenderungen".
    private var syncRow: some View {
        let status = account.syncStatus
        let label = status.label(outboxSaveFailed: account.outboxSaveFailed)
        let detail = account.pendingRuns > 0 ? "\(label)\n\(SyncText.pendingChanges(account.pendingRuns))" : label
        return HStack(spacing: MenuStyle.innerSpacing) {
            Image(systemName: status.symbol)
                .font(.system(size: MenuStyle.goalSymbolSize, weight: .semibold))
                .foregroundStyle(status.color(accent: accent))
                .symbolEffect(.pulse, isActive: status == .syncing)
                .frame(width: MenuStyle.tabIconBox)
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                Text("Fortschritt hochladen")
                    .font(.system(size: PageStyle.toggleTitleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                Text(detail)
                    .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: MenuStyle.minTouchTarget)
        .accessibilityElement(children: .combine)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: PageStyle.rowSpacing) {
            EyebrowText(title, color: accent)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .glassCard(tint: tint)
    }

    private func toggleRow(title: String, detail: String, icon: String, isOn: Bool,
                           flip: @escaping (inout SaveData) -> Void) -> some View {
        Toggle(isOn: Binding(
            get: { isOn },
            set: { _ in
                // Ein Tippen = ein Schreibvorgang.
                if model.change({ flip(&$0); return true }) == .unsaved { feedback.show(.unsaved) }
            }
        )) {
            rowLabel(title: title, detail: detail, icon: icon, dimmed: false)
        }
        .tint(accent)
        .frame(minHeight: MenuStyle.minTouchTarget)
    }

    private func pendingRow(title: String, detail: String, icon: String) -> some View {
        HStack(alignment: .center, spacing: MenuStyle.innerSpacing) {
            rowLabel(title: title, detail: detail, icon: icon, dimmed: true)
            Spacer(minLength: 0)
            Text("BALD")
                .font(.system(size: MenuStyle.soonTagSize, weight: .bold, design: .rounded))
                .kerning(MenuStyle.soonTagKern)
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
        }
        .frame(minHeight: MenuStyle.minTouchTarget)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), kommt bald. \(detail)")
    }

    private func rowLabel(title: String, detail: String, icon: String, dimmed: Bool) -> some View {
        HStack(spacing: MenuStyle.innerSpacing) {
            Image(systemName: icon)
                .font(.system(size: MenuStyle.goalSymbolSize, weight: .semibold))
                .foregroundStyle(dimmed ? Color(hex: PaletteHex.inkDim) : accent)
                .frame(width: MenuStyle.tabIconBox)
            VStack(alignment: .leading, spacing: MenuStyle.tightSpacing) {
                Text(title)
                    .font(.system(size: PageStyle.toggleTitleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink).opacity(dimmed ? MenuStyle.pendingAlpha : 1))
                Text(detail)
                    .font(.system(size: PageStyle.toggleDetailSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
