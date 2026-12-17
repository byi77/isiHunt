import AuthenticationServices
import GoogleSignInSwift
import IsiHuntCore
import SpriteKit
import SwiftUI

/// Konto-Bildschirm vor dem Menue (Phase 4a) nach dem Vorbild
/// `AccountScene.ts` im Erststart. Zuerst Apple und Google
/// (SOCIAL_LOGIN_PLAN.md, E1); Name und PIN stehen nachrangig hinter einem
/// Link - fuer das Admin-Konto, das Review-Konto und Spieler ohne Apple- oder
/// Google-Konto. Dort: anmelden oder ein neues Profil anlegen. Es gibt keinen Zurueck-Knopf - seit ADR-0026 fuehrt kein
/// Weg am Konto vorbei ins Menue. Hierher fuehrt auch die Kontoloeschung;
/// die Statuszeile bestaetigt sie dann. Unten steht die Versionsnummer.
///
/// Dieselbe Tiefsee-Kulisse wie das Menue, damit die Anmeldung wie dessen
/// Vorraum wirkt und nicht wie ein fremdes Formular.
struct AccountView: View {
    @EnvironmentObject private var account: AccountModel
    @StateObject private var stage = MenuStage()

    @State private var alias = ""
    @State private var pin = ""
    @State private var confirmation = ""
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case alias, pin, confirmation
    }

    private var world: ArenaStyle { .arena }
    private var accent: Color { Color(hex: world.deep.auroraA) }
    private var tint: UInt32 { world.deep.bottom }
    private var isSignUp: Bool { account.mode == .signUp }

    var body: some View {
        ZStack {
            stageLayer
            GeometryReader { geo in
                let compact = Double(geo.size.height) < MenuStyle.compactHeight
                ScrollView {
                    VStack(spacing: compact ? MenuStyle.compactSectionSpacing : MenuStyle.sectionSpacing) {
                        wordmark(compact: compact)
                        hero(height: Double(geo.size.height)
                            * (compact ? AccountStyle.compactHeroFraction : AccountStyle.heroFraction))
                        welcome
                        if account.showsPinForm { card } else { socialCard }
                        statusLine
                        // Auch vor der Anmeldung: Gerade ein Fehler beim
                        // Einloggen braucht die Nummer im Bericht.
                        VersionLabel()
                    }
                    .padding(.horizontal, MenuStyle.horizontalPadding)
                    .padding(.top, MenuStyle.topPadding)
                    .padding(.bottom, PageStyle.listBottomInset)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .animation(.spring(duration: MenuStyle.pressSpring), value: account.mode)
        .animation(.spring(duration: MenuStyle.pressSpring), value: account.showsPinForm)
        .animation(.spring(duration: MenuStyle.pressSpring), value: account.status)
        .onChange(of: account.mode) { _, _ in
            pin = ""
            confirmation = ""
        }
    }

    // MARK: Kulisse

    private var stageLayer: some View {
        MenuStageLayer(stage: stage, look: ShipLook.of(save: SaveData()))
    }

    // MARK: Kopf

    private func wordmark(compact: Bool) -> some View {
        VStack(spacing: MenuStyle.tightSpacing) {
            Text("isiHunt")
                .font(.system(size: compact ? MenuStyle.compactTitleSize : MenuStyle.titleSize,
                              weight: .heavy, design: .rounded))
                .kerning(MenuStyle.titleKern)
                .foregroundStyle(LinearGradient(colors: [.white, Color(hex: world.deep.mote)],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: accent.opacity(MenuStyle.titleGlowAlpha), radius: MenuStyle.titleGlowRadius)
            Text("JAGE DAS LICHT")
                .font(.system(size: MenuStyle.taglineSize, weight: .semibold, design: .rounded))
                .kerning(MenuStyle.taglineKern)
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.taglineAlpha))
        }
        .accessibilityAddTraits(.isHeader)
    }

    /// Freie Flaeche fuer Planet und Schiff - gezeichnet wird in der Szene.
    private func hero(height: Double) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage.layoutHero($0) }
    }

    private var welcome: some View {
        Text(!account.showsPinForm ? SocialLoginText.welcome
            : isSignUp ? AccountText.signUpWelcome : AccountText.signInWelcome)
            .font(.system(size: AccountStyle.welcomeSize, weight: .medium, design: .rounded))
            .foregroundStyle(Color(hex: PaletteHex.ink))
            .multilineTextAlignment(.center)
            .frame(maxWidth: AccountStyle.welcomeMaxWidth)
            .fixedSize(horizontal: false, vertical: true)
            .id("\(account.mode)-\(account.showsPinForm)")
            .transition(.opacity)
    }

    // MARK: Apple und Google

    private var socialCard: some View {
        VStack(alignment: .leading, spacing: AccountStyle.cardSpacing) {
            EyebrowText("ANMELDEN", color: accent)
                .accessibilityAddTraits(.isHeader)
            AppleSignInButton { Task { await account.signIn(with: .apple) } }
                .frame(height: AccountStyle.socialButtonHeight)
                .opacity(account.busy ? AccountStyle.busyContentAlpha : 1)
                .disabled(account.busy)
                .accessibilityIdentifier("appleSignIn")
            if account.isAvailable(.google) {
                GoogleSignInButton(scheme: .light, style: .wide) { Task { await account.signIn(with: .google) } }
                    .opacity(account.busy ? AccountStyle.busyContentAlpha : 1)
                    .disabled(account.busy)
                    .accessibilityIdentifier("googleSignIn")
                    .accessibilityLabel("Mit Google anmelden")
            }
            if account.busy {
                ProgressView().tint(accent).frame(maxWidth: .infinity)
            }
            QuietButton(title: SocialLoginText.pinLink, icon: "person.badge.key", tint: tint) {
                account.showPinForm(true)
            }
            .frame(maxWidth: .infinity)
            .disabled(account.busy)
        }
        .glassCard(tint: tint)
        .frame(maxWidth: AccountStyle.cardMaxWidth)
        .transition(.opacity)
    }

    // MARK: Formular

    private var card: some View {
        VStack(alignment: .leading, spacing: AccountStyle.cardSpacing) {
            EyebrowText(isSignUp ? "NEUES PROFIL" : "ANMELDEN", color: accent)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: AccountStyle.fieldSpacing) {
                GlassField(icon: "person.fill", placeholder: "Dein Name (Alias)", text: $alias,
                           secure: false, focused: focus == .alias, accent: accent, tint: tint)
                    .focused($focus, equals: .alias)
                    .textContentType(.username)
                    .submitLabel(.next)
                    .onSubmit { focus = .pin }
                GlassField(icon: "lock.fill", placeholder: isSignUp ? "6-stellige PIN" : "Deine PIN", text: $pin,
                           secure: true, focused: focus == .pin, accent: accent, tint: tint)
                    .focused($focus, equals: .pin)
                    // Anmelden: alte Konten haben teils noch ein Passwort statt
                    // einer PIN (AuthSystem.signIn) - deshalb dort die volle Tastatur.
                    .keyboardType(isSignUp ? .numberPad : .default)
                    .textContentType(isSignUp ? nil : .password)
                    .submitLabel(isSignUp ? .next : .go)
                    .onSubmit { isSignUp ? (focus = .confirmation) : submit() }
                if isSignUp {
                    GlassField(icon: "lock.rotation", placeholder: "PIN wiederholen", text: $confirmation,
                               secure: true, focused: focus == .confirmation, accent: accent, tint: tint)
                        .focused($focus, equals: .confirmation)
                        .keyboardType(.numberPad)
                        .submitLabel(.go)
                        .onSubmit(submit)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            if isSignUp {
                Text("\(AccountConfig.aliasMinLength)\u{2013}\(AccountConfig.aliasMaxLength) Zeichen, nur Buchstaben und Zahlen (h\u{00F6}chstens \(PlayerName.maxDigits) Zahlen). Die PIN hat \(AccountConfig.pinLength) Ziffern.")
                    .font(.system(size: AccountStyle.ruleTextSize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                    .fixedSize(horizontal: false, vertical: true)
            }
            primaryButton
            QuietButton(title: isSignUp ? "Ich habe schon ein Profil" : "Noch kein Profil? Neues anlegen",
                        icon: isSignUp ? "person.crop.circle" : "person.crop.circle.badge.plus", tint: tint) {
                account.switchMode(isSignUp ? .signIn : .signUp)
            }
            .frame(maxWidth: .infinity)
            .disabled(account.busy)
            QuietButton(title: SocialLoginText.backToSocial, icon: "chevron.left", tint: tint) {
                account.showPinForm(false)
            }
            .frame(maxWidth: .infinity)
            .disabled(account.busy)
        }
        .glassCard(tint: tint)
        .frame(maxWidth: AccountStyle.cardMaxWidth)
        .transition(.opacity)
        .onChange(of: alias) { _, value in
            // Wie `maxLength` im Web-Feld: laenger als erlaubt geht nicht.
            if value.count > AccountConfig.aliasMaxLength { alias = String(value.prefix(AccountConfig.aliasMaxLength)) }
        }
        .onChange(of: pin) { _, value in
            if isSignUp { pin = Self.pinDigits(value) }
        }
        .onChange(of: confirmation) { _, value in
            confirmation = Self.pinDigits(value)
        }
    }

    /// Registrieren: nur Ziffern, hoechstens sechs - wie das numerische
    /// Web-Feld mit `maxLength`.
    private static func pinDigits(_ value: String) -> String {
        String(value.filter { $0.isASCII && $0.isNumber }.prefix(AccountConfig.pinLength))
    }

    private var primaryButton: some View {
        GoldButton(title: isSignUp ? "Profil jetzt anlegen" : "Einloggen",
                   icon: isSignUp ? "sparkles" : "arrow.right.circle.fill", action: submit)
            .opacity(account.busy ? AccountStyle.busyContentAlpha : 1)
            .overlay {
                if account.busy {
                    ProgressView().tint(Color(hex: MenuPalette.huntInk))
                }
            }
            .disabled(account.busy)
            .accessibilityHint(account.busy ? "Bitte warten" : "")
    }

    private func submit() {
        guard !account.busy else { return }
        focus = nil
        Task {
            if isSignUp {
                await account.signUp(alias: alias, pin: pin, confirmation: confirmation)
            } else {
                await account.signIn(alias: alias, pin: pin)
            }
        }
    }

    // MARK: Rueckmeldung

    private var statusLine: some View {
        let status = account.hint
        let color: Color = switch status.tone {
        case .hint, .working: Color(hex: PaletteHex.inkDim)
        case .warning: Color(hex: PaletteHex.gold)
        }
        let icon: String = switch status.tone {
        case .hint: "info.circle"
        case .working: "hourglass"
        case .warning: "exclamationmark.triangle.fill"
        }
        return HStack(alignment: .top, spacing: MenuStyle.chipSpacing) {
            Image(systemName: icon)
                .font(.system(size: AccountStyle.statusIconSize, weight: .semibold))
                .foregroundStyle(color)
            Text(status.text)
                .font(.system(size: AccountStyle.statusTextSize, weight: .medium, design: .rounded))
                .foregroundStyle(status.tone == .warning ? Color(hex: PaletteHex.ink) : color)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(AccountStyle.statusPadding)
        .frame(maxWidth: AccountStyle.cardMaxWidth)
        .glassPanel(tint: tint, cornerRadius: AccountStyle.statusCornerRadius)
        .overlay {
            if status.tone == .warning {
                RoundedRectangle(cornerRadius: AccountStyle.statusCornerRadius, style: .continuous)
                    .strokeBorder(color.opacity(PageStyle.actionStrokeAlpha), lineWidth: MenuStyle.edgeWidth)
            }
        }
        .id(status)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(status.tone == .warning ? [.updatesFrequently] : [])
    }
}

/// Eingabefeld als Glasflaeche - Symbol links, Lichtkante in der Arenafarbe,
/// solange das Feld den Fokus hat. Auch das Namensfeld der Profilseite.
struct GlassField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    let secure: Bool
    let focused: Bool
    let accent: Color
    let tint: UInt32

    var body: some View {
        HStack(spacing: MenuStyle.innerSpacing) {
            Image(systemName: icon)
                .font(.system(size: AccountStyle.fieldIconSize, weight: .semibold))
                .foregroundStyle(focused ? accent : Color(hex: PaletteHex.inkDim))
                .frame(width: AccountStyle.fieldIconBox)
            Group {
                if secure {
                    SecureField("", text: $text, prompt: prompt)
                        .kerning(text.isEmpty ? 0 : AccountStyle.pinKerning)
                } else {
                    TextField("", text: $text, prompt: prompt)
                        .textInputAutocapitalization(.never)
                }
            }
            .autocorrectionDisabled()
            .font(.system(size: AccountStyle.fieldTextSize, weight: .semibold, design: .rounded))
            .foregroundStyle(Color(hex: PaletteHex.ink))
            .tint(accent)
        }
        .padding(.horizontal, MenuStyle.innerSpacing)
        .frame(height: AccountStyle.fieldHeight)
        .glassPanel(tint: tint, cornerRadius: AccountStyle.fieldCornerRadius)
        .overlay {
            RoundedRectangle(cornerRadius: AccountStyle.fieldCornerRadius, style: .continuous)
                .strokeBorder(accent.opacity(focused ? AccountStyle.fieldFocusStrokeAlpha : AccountStyle.fieldIdleStrokeAlpha),
                              lineWidth: MenuStyle.edgeWidth)
        }
        .animation(.easeOut(duration: MenuStyle.pressSpring), value: focused)
        .accessibilityLabel(placeholder)
    }

    private var prompt: Text {
        Text(placeholder).foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(AccountStyle.placeholderAlpha))
    }
}

/// Der Knopf von Apple selbst (`ASAuthorizationAppleIDButton`) - Apple
/// verlangt sein Aussehen (HIG "Sign in with Apple"). Kein
/// `SignInWithAppleButton`: Der oeffnet das Blatt selbst, die App braucht den
/// Tipp aber als Handlung, damit die Vorfuehrung ihn mit einem Schein-Token
/// beantworten kann.
struct AppleSignInButton: UIViewRepresentable {
    let action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .continue, style: .white)
        button.cornerRadius = CGFloat(AccountStyle.socialButtonCornerRadius)
        button.addTarget(context.coordinator, action: #selector(Coordinator.tapped), for: .touchUpInside)
        return button
    }

    func updateUIView(_ uiView: ASAuthorizationAppleIDButton, context: Context) {
        context.coordinator.action = action
    }

    final class Coordinator: NSObject {
        var action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
        }

        @objc func tapped() { action() }
    }
}

/// Namensschritt nach der ersten Anmeldung mit Apple oder Google: Der
/// Spielername bleibt Pflicht und der einzige sichtbare Name. Abbrechen
/// meldet ab und fuehrt zurueck zur Anmeldung (E9).
struct PlayerNameStepView: View {
    @EnvironmentObject private var account: AccountModel
    @StateObject private var stage = MenuStage()
    @State private var name = ""
    @FocusState private var focused: Bool

    private var world: ArenaStyle { .arena }
    private var accent: Color { Color(hex: world.deep.auroraA) }
    private var tint: UInt32 { world.deep.bottom }

    var body: some View {
        ZStack {
            MenuStageLayer(stage: stage, look: ShipLook.of(save: SaveData()))
            ScrollView {
                VStack(spacing: MenuStyle.sectionSpacing) {
                    Color.clear.frame(height: AccountStyle.nameStepTopSpace)
                    card
                    status
                    VersionLabel()
                }
                .padding(.horizontal, MenuStyle.horizontalPadding)
                .padding(.top, MenuStyle.topPadding)
                .padding(.bottom, PageStyle.listBottomInset)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .animation(.spring(duration: MenuStyle.pressSpring), value: account.nameStatus)
        .onAppear { focused = true }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: AccountStyle.cardSpacing) {
            EyebrowText(SocialLoginText.nameTitle, color: accent)
                .accessibilityAddTraits(.isHeader)
            Text(SocialLoginText.nameDetail)
                .font(.system(size: AccountStyle.welcomeSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .fixedSize(horizontal: false, vertical: true)
            GlassField(icon: "person.fill", placeholder: "Dein Spielername", text: $name,
                       secure: false, focused: focused, accent: accent, tint: tint)
                .focused($focused)
                .textContentType(.nickname)
                .submitLabel(.go)
                .onSubmit(submit)
                .accessibilityIdentifier("playerNameField")
            Text(AccountText.nameRule)
                .font(.system(size: AccountStyle.ruleTextSize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
            GoldButton(title: SocialLoginText.nameConfirm, icon: "sparkles", action: submit)
                .opacity(account.busy ? AccountStyle.busyContentAlpha : 1)
                .overlay {
                    if account.busy { ProgressView().tint(Color(hex: MenuPalette.huntInk)) }
                }
                .disabled(account.busy)
            QuietButton(title: SocialLoginText.nameCancel, icon: "xmark", tint: tint) {
                focused = false
                Task { await account.cancelPlayerName() }
            }
            .frame(maxWidth: .infinity)
            .disabled(account.busy)
        }
        .glassCard(tint: tint)
        .frame(maxWidth: AccountStyle.cardMaxWidth)
        .onChange(of: name) { _, value in
            // Wie das Namensfeld der Profilseite: nur, was der Server annimmt.
            let clean = PlayerName.sanitize(value)
            if clean != value { name = clean }
        }
    }

    @ViewBuilder
    private var status: some View {
        if let status = account.nameStatus {
            Label(status.text, systemImage: status.tone == .warning ? "exclamationmark.triangle.fill" : "hourglass")
                .font(.system(size: AccountStyle.statusTextSize, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: status.tone == .warning ? PaletteHex.gold : PaletteHex.inkDim))
                .fixedSize(horizontal: false, vertical: true)
                .padding(AccountStyle.statusPadding)
                .frame(maxWidth: AccountStyle.cardMaxWidth, alignment: .leading)
                .glassPanel(tint: tint, cornerRadius: AccountStyle.statusCornerRadius)
                .transition(.opacity)
        }
    }

    private func submit() {
        guard !account.busy else { return }
        focused = false
        Task { await account.choosePlayerName(name) }
    }
}
