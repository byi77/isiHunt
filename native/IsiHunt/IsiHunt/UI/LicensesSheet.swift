import SwiftUI

/// Lizenzhinweise der Open-Source-Pakete. MIT und Apache-2.0 verlangen, dass
/// ihr Text mit der App ausgeliefert wird; ein Blatt statt eigener Menueseite,
/// weil es nur gelesen und wieder geschlossen wird.
struct LicensesSheet: View {
    let accent: Color
    @Environment(\.dismiss) private var dismiss
    private let text = LicenseNotice.text()

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(.system(size: PageStyle.cardMetaSize, design: .monospaced))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .background(Color(hex: PaletteHex.panel).ignoresSafeArea())
            .navigationTitle("Lizenzen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }.tint(accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
