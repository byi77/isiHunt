import IsiHuntCore
import SwiftUI
import UIKit

/// Sammlung nach dem Vorbild `CollectionScene.ts`: Relikte je Seltenheit und
/// Stufen mit Sternen (frueher Welten; Arena-Umbau N-16). Dazu ein dritter Reiter fuer die Kosmetik aus
/// `CosmeticCollectionSystem` - im Web steht diese Uebersicht im Hangar
/// ("Meine Sammlung"), hier gehoert sie zur Sammlung.
struct CollectionPage: View {
    let accent: Color
    let tint: UInt32
    let onBack: () -> Void

    @EnvironmentObject private var model: AppModel
    @State private var tab = Tab.relics

    private enum Tab: Hashable { case relics, worlds, cosmetics }

    private var save: SaveData { model.save }

    var body: some View {
        PageScaffold(title: "SAMMLUNG", tint: tint, accent: accent, onBack: onBack) {
            EmptyView()
        } content: {
            VStack(spacing: PageStyle.listSpacing) {
                GlassSegments(options: [(Tab.relics, "Relikte"), (.worlds, "Stufen"), (.cosmetics, "Kosmetik")],
                              selection: $tab, accent: accent, tint: tint)
                Text(summary)
                    .font(.system(size: MenuStyle.worldDetailSize, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                ScrollView {
                    LazyVStack(spacing: PageStyle.listSpacing) {
                        switch tab {
                        case .relics:
                            ForEach(Rarities.all, id: \.id) { relicCard($0) }
                        case .worlds:
                            ForEach(Worlds.all, id: \.id) { worldCard($0) }
                        case .cosmetics:
                            ForEach(CosmeticCollectionSystem.allSummaries(save), id: \.category) { cosmeticCard($0) }
                        }
                    }
                    .padding(.bottom, PageStyle.listBottomInset)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var summary: String {
        switch tab {
        case .relics:
            return "\(GermanNumber.int(save.collected.total)) Relikte gesammelt"
        case .worlds:
            let open = Worlds.all.filter { $0.unlockLevel <= save.level }.count
            let stars = Worlds.all.reduce(0) { $0 + WorldStars.count(unlockedAchievements: save.unlockedAchievements, worldId: $1.id) }
            return "\(open) von \(Worlds.all.count) Stufen \u{00B7} \(stars) von \(Worlds.all.count * WorldStars.starsPerWorld) \u{2605}"
        case .cosmetics:
            let summaries = CosmeticCollectionSystem.allSummaries(save)
            let owned = summaries.reduce(0) { $0 + $1.owned }
            let total = summaries.reduce(0) { $0 + $1.total }
            return "\(owned) von \(total) St\u{00FC}cken im Besitz"
        }
    }

    // MARK: Relikte

    private func relicCard(_ rarity: RarityDef) -> some View {
        let count = save.collected[rarity.id]
        let found = count > 0
        let color = Color(hex: found ? rarity.color : MenuPalette.starEmpty)
        return HStack(spacing: MenuStyle.goalSpacing) {
            VStack(spacing: MenuStyle.chipStackSpacing) {
                Circle()
                    .fill(RadialGradient(colors: [.white, color], center: .center, startRadius: 0,
                                         endRadius: PageStyle.orbSize / 2))
                    .frame(width: PageStyle.orbSize, height: PageStyle.orbSize)
                    .shadow(color: color.opacity(found ? MenuStyle.accentGlowAlpha : 0), radius: PageStyle.orbGlowRadius)
                    .opacity(found ? 1 : PageStyle.lockedAlpha)
                // Ein Punkt mehr je Stufe - wie die Rangmarken im Web.
                HStack(spacing: PageStyle.rankDotSpacing) {
                    ForEach(0...rarity.id.index, id: \.self) { _ in
                        Circle().fill(color).frame(width: PageStyle.rankDotSize, height: PageStyle.rankDotSize)
                    }
                }
            }
            .frame(width: PageStyle.thumbSize)
            VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
                Text(rarity.label)
                    .font(.system(size: PageStyle.cardTitleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                Text(found ? "\(GermanNumber.int(count)) gesammelt" : "Noch nicht entdeckt")
                    .font(.system(size: PageStyle.cardBodySize, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
            }
            Spacer(minLength: 0)
        }
        .glassCard(tint: tint)
        .accessibilityElement(children: .combine)
    }

    // MARK: Stufen

    // Die Planetenbilder bleiben vorerst als Erkennungszeichen; Schritt 5
    // des Arena-Umbaus raeumt sie ab.

    private func worldCard(_ world: WorldDef) -> some View {
        let open = world.unlockLevel <= save.level
        let stars = WorldStars.count(unlockedAchievements: save.unlockedAchievements, worldId: world.id)
        let (scoreBonus, xpBonus) = WorldText.bonusPercent(world)
        let style = WorldStyle.of(world.id)
        let bonus = scoreBonus == 0 && xpBonus == 0 ? "Basisbelohnung" : "+\(scoreBonus)% Punkte \u{00B7} +\(xpBonus)% XP"
        // Die Eigenheit gehoert seit Schritt 2 zur Tagesregel; an der Stufe
        // steht nur, was die Stufe wirklich festlegt - das Hindernis.
        let detail = open ? WorldText.obstacle(world.obstacleMode) : "Ab Level \(world.unlockLevel)"
        return HStack(spacing: MenuStyle.goalSpacing) {
            PlanetThumbnail(image: style.deep.planet, glow: style.deep.auroraA, open: open)
            VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
                Text(ArenaStage.name(worldId: world.id))
                    .font(.system(size: PageStyle.cardTitleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                Text(detail)
                    .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                HStack(spacing: MenuStyle.chipStackSpacing) {
                    StarRow(count: stars, size: PageStyle.cardMetaSize)
                    Text(bonus)
                        .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                        .lineLimit(1)
                        .minimumScaleFactor(MenuStyle.minTextScale)
                }
            }
            Spacer(minLength: 0)
        }
        .glassCard(tint: tint)
        .overlay {
            if open {
                RoundedRectangle(cornerRadius: PageStyle.cardCornerRadius, style: .continuous)
                    .strokeBorder(Color(hex: style.deep.auroraA).opacity(MenuStyle.accentStrokeAlpha),
                                  lineWidth: MenuStyle.edgeWidth)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(ArenaStage.name(worldId: world.id)), \(detail), \(stars) von \(WorldStars.starsPerWorld) Sternen, \(bonus)")
    }

    // MARK: Kosmetik

    private func cosmeticCard(_ summary: CosmeticCollectionSummary) -> some View {
        let ratio = summary.total > 0 ? Double(summary.owned) / Double(summary.total) : 0
        return VStack(alignment: .leading, spacing: MenuStyle.innerSpacing) {
            HStack(alignment: .firstTextBaseline) {
                EyebrowText(summary.label, color: accent)
                Spacer(minLength: 0)
                Text("\(summary.owned) / \(summary.total)")
                    .font(.system(size: PageStyle.cardTitleSize, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.ink))
            }
            GlowBar(ratio: ratio, accent: accent, height: PageStyle.progressHeight)
            Text(ownedNames(summary))
                .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                .fixedSize(horizontal: false, vertical: true)
            if !summary.newIds.isEmpty {
                Text("\(summary.newIds.count) neu seit dem letzten Shop-Besuch")
                    .font(.system(size: PageStyle.cardMetaSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.gold))
            }
        }
        .glassCard(tint: tint)
        .accessibilityElement(children: .combine)
    }

    private func ownedNames(_ summary: CosmeticCollectionSummary) -> String {
        let names = CosmeticCollectionSystem.catalog(summary.category)
            .filter { summary.ownedIds.contains($0.id) }
            .map(\.name)
        return names.joined(separator: " \u{00B7} ")
    }
}

/// Weltplanet als kleines Bild - dieselben gemalten Planeten wie in der
/// Kulisse. Gesperrte Welten grau, damit man sieht, was noch kommt.
private struct PlanetThumbnail: View {
    let image: PlanetImage
    let glow: UInt32
    let open: Bool

    var body: some View {
        Group {
            if let uiImage = PlanetThumbnailCache.image(image) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
            } else {
                Circle().fill(Color(hex: glow))
            }
        }
        .frame(width: PageStyle.thumbSize, height: PageStyle.thumbSize)
        .saturation(open ? 1 : 0)
        .opacity(open ? 1 : PageStyle.lockedAlpha)
        .shadow(color: Color(hex: glow).opacity(open ? MenuStyle.accentGlowAlpha : 0), radius: PageStyle.orbGlowRadius)
        .accessibilityHidden(true)
    }
}

/// Die Planetenbilder werden einmal geladen - nicht bei jedem Neuzeichnen
/// der Liste. Auch die Rangliste nutzt ihn fuer ihre Weltsymbole.
@MainActor
enum PlanetThumbnailCache {
    private static var images: [PlanetImage: UIImage] = [:]

    static func image(_ planet: PlanetImage) -> UIImage? {
        if let cached = images[planet] { return cached }
        guard let path = Bundle.main.path(forResource: planet.fileName, ofType: "webp"),
              let loaded = UIImage(contentsOfFile: path) else { return nil }
        images[planet] = loaded
        return loaded
    }
}
