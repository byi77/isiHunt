import IsiHuntCore
import SwiftUI

/// Minimaler Starter fuer Phase 2a: Welt waehlen und los. Die echten Menues
/// kommen in Phase 3 (ADR-0043).
struct LauncherView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selectedWorldId: String?

    private var unlocked: [WorldDef] { Worlds.unlocked(level: model.save.level) }

    /// Zuletzt gespielte Welt vorauswaehlen - wie `GameScene.ts`, das ohne
    /// Angabe `save.lastWorldId` nimmt. Gesperrte Welten nie.
    private var effectiveWorldId: String {
        if let selectedWorldId, unlocked.contains(where: { $0.id == selectedWorldId }) { return selectedWorldId }
        if unlocked.contains(where: { $0.id == model.save.lastWorldId }) { return model.save.lastWorldId }
        return unlocked.first?.id ?? Worlds.defaultWorldId
    }

    var body: some View {
        VStack(spacing: 20) {
            Text("isiHunt")
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .padding(.top, 40)
            Text("Level \(model.save.level) \u{00B7} \(GermanNumber.int(model.save.coins)) Coins")
                .font(.headline)
                .foregroundStyle(Color(hex: PaletteHex.inkDim))

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(unlocked, id: \.id) { world in
                        worldRow(world)
                    }
                }
                .padding(.horizontal, 24)
            }

            Button {
                model.startRun(worldId: effectiveWorldId)
            } label: {
                Text("Jagd")
                    .font(.title2.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(hex: PaletteHex.gold))
            .foregroundStyle(Color.black)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private func worldRow(_ world: WorldDef) -> some View {
        let selected = world.id == effectiveWorldId
        let accent = Color(hex: WorldStyle.of(world.id).accent)
        return Button {
            selectedWorldId = world.id
        } label: {
            HStack {
                Circle().fill(accent).frame(width: 14, height: 14)
                Text(world.name)
                    .font(.headline)
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                Spacer()
                Text("\u{00D7}\(GermanNumber.upToTwo(world.scoreMultiplier)) Punkte")
                    .font(.subheadline)
                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(hex: PaletteHex.buttonSurface))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(selected ? accent : Color.clear, lineWidth: 2)
            )
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
