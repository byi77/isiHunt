import IsiHuntCore
import SwiftUI

/// Optionen nach dem Vorbild `SettingsView.ts` - nur, was die App heute
/// tatsaechlich auswertet:
///
/// - Ton: `RunSetup` reicht `soundEnabled` an `SoundPlayer` weiter.
/// - Haptik: `RunSetup` an `Haptics`, das Menue an `sensoryFeedback`.
///
/// Effektstufe und "Bildrate anzeigen" stehen im Spielstand, aber keine
/// native Stelle liest sie bisher - ein Schalter ohne Wirkung waere eine
/// Behauptung. Sie stehen deshalb sichtbar als "kommt" da, ebenso Profil,
/// Konto und Abgleich (Phase 4).
struct SettingsPage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var model: AppModel
    @StateObject private var feedback = FeedbackModel()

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
                        section("GRAFIK") {
                            pendingRow(title: "Effektstufe", detail: "Voll, Mittel, Sparsam - folgt, sobald die App Effekte abstuft.",
                                       icon: "wand.and.stars")
                            Divider().overlay(.white.opacity(MenuStyle.trackAlpha))
                            pendingRow(title: "Bildrate anzeigen",
                                       detail: "Die Messung steht vorerst immer auf der Ergebnisseite.",
                                       icon: "speedometer")
                        }
                        section("PROFIL & GER\u{00C4}TE") {
                            pendingRow(title: "Profil, Konto und Abgleich",
                                       detail: "Name, Anmeldung und Mehrger\u{00E4}te-Abgleich kommen mit Phase 4.",
                                       icon: "person.crop.circle")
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
                            Text("Dein Spielstand wird automatisch lokal gespeichert.")
                                .font(.system(size: PageStyle.cardMetaSize, design: .rounded))
                                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        }
                    }
                    .padding(.bottom, PageStyle.listBottomInset)
                }
                .scrollIndicators(.hidden)
            }
            FeedbackOverlay(model: feedback, tint: tint)
        }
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
