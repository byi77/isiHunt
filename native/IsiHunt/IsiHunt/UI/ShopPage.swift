import IsiHuntCore
import SwiftUI

/// Hangar nach dem Vorbild `ShopScene.ts`/`HangarView.ts`: Schiffe, Farben
/// und Auren anprobieren, kaufen und ausruesten. Die Vorschau ist das echte
/// 3D-Schiff der Menue-Kulisse - die Seite laesst dafuer oben Platz und
/// meldet ihn der Szene, wie das Hauptmenue.
///
/// Regeln kommen unveraendert aus `ProgressionSystem` (`purchaseShip*`,
/// `equipShip`); die Seite entscheidet nur, ob gekauft oder angezogen wird -
/// dieselbe Weiche wie `ShopScene.ts act()`.
///
/// Abweichungen vom Web: keine Fotofunktion, kein Drehen per Finger. Formen
/// ohne eigenes 3D-Modell und Auren zeigt die native Fassung noch nicht -
/// die Seite sagt das offen, statt etwas Falsches vorzufuehren.
struct ShopPage: View {
    let world: WorldStyle
    let accent: Color
    let tint: UInt32
    let compact: Bool
    let stage: MenuStage
    let onBack: () -> Void

    @EnvironmentObject private var model: AppModel
    @State private var tab = CosmeticCategory.shapes
    @State private var selection: [CosmeticCategory: String] = [:]
    @StateObject private var feedback = FeedbackModel()
    @State private var purchaseCount = 0

    private var save: SaveData { model.save }

    var body: some View {
        ZStack {
            PageScaffold(title: "SHOP", tint: tint, accent: accent, onBack: onBack) {
                WalletChips(save: save, tint: tint, showsTalentPoints: false)
            } content: {
                GeometryReader { geo in
                    VStack(spacing: MenuStyle.compactSectionSpacing) {
                        hero
                            .frame(height: geo.size.height * (compact ? ShopStyle.compactHeroFraction : ShopStyle.heroFraction))
                        ScrollView {
                            VStack(spacing: MenuStyle.compactSectionSpacing) {
                                nameLines
                                GlassSegments(options: [(CosmeticCategory.shapes, "Schiffe"), (.colors, "Farben"), (.auras, "Auren")],
                                              selection: $tab, accent: accent, tint: tint)
                                gallery
                                detailCard
                                collectionLine
                            }
                            .padding(.bottom, PageStyle.listBottomInset)
                        }
                        .scrollIndicators(.hidden)
                    }
                }
            }
            FeedbackOverlay(model: feedback, tint: tint)
        }
        .sensoryFeedback(.success, trigger: purchaseCount) { _, _ in save.hapticsEnabled }
        .onAppear {
            selection = [.shapes: save.shipShape, .colors: save.shipColor, .auras: save.shipAura]
            updatePreview()
        }
        .onChange(of: tab) { oldTab, _ in markSeen(oldTab) }
        // Wie `HangarView.destroy()`: der zuletzt offene Reiter gilt beim
        // Verlassen als gesehen.
        .onDisappear { markSeen(tab) }
    }

    // MARK: Vorschau

    /// Freie Flaeche fuer Planet und Schiff - gezeichnet wird in der Szene.
    private var hero: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage.layoutHero($0) }
            .accessibilityElement()
            .accessibilityLabel("Schiffsvorschau: \(trialSummary)")
    }

    private func selected(_ category: CosmeticCategory) -> String {
        selection[category] ?? equipped(category)
    }

    private func equipped(_ category: CosmeticCategory) -> String {
        switch category {
        case .shapes: save.shipShape
        case .colors: save.shipColor
        case .auras: save.shipAura
        }
    }

    private func owned(_ category: CosmeticCategory) -> [String] {
        switch category {
        case .shapes: save.ownedShipShapes
        case .colors: save.ownedShipColors
        case .auras: save.ownedShipAuras
        }
    }

    private var trying: Bool {
        [CosmeticCategory.shapes, .colors, .auras].contains { selected($0) != equipped($0) }
    }

    private var trialSummary: String {
        "\(Shop.shape(selected(.shapes)).name) \u{00B7} \(Shop.color(selected(.colors)).name) \u{00B7} \(Shop.aura(selected(.auras)).name)"
    }

    private func updatePreview() {
        stage.setLook(ShipLook.preview(shapeId: selected(.shapes), colorId: selected(.colors), worldStyle: world))
    }

    private var nameLines: some View {
        VStack(spacing: ShopStyle.infoSpacing) {
            Text("\(trying ? "Anprobe" : "Ausger\u{00FC}stet") \u{00B7} \(trialSummary)")
                .font(.system(size: ShopStyle.nameLineSize, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.gold))
                .lineLimit(1)
                .minimumScaleFactor(MenuStyle.minTextScale)
            // Platz bleibt auch ohne Anprobe reserviert - sonst springt alles
            // darunter bei jedem Antippen.
            Text("Getragen: \(Shop.shape(save.shipShape).name) \u{00B7} \(Shop.color(save.shipColor).name) \u{00B7} \(Shop.aura(save.shipAura).name)")
                .font(.system(size: ShopStyle.detailLineSize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
                .lineLimit(1)
                .minimumScaleFactor(MenuStyle.minTextScale)
                .opacity(trying ? 1 : 0)
                .accessibilityHidden(!trying)
        }
    }

    // MARK: Auswahl

    private struct Item: Identifiable {
        let id: String
        let name: String
        let cost: Int
        let minLevel: Int
        let color: UInt32?
    }

    private func catalog(_ category: CosmeticCategory) -> [Item] {
        switch category {
        case .shapes: Shop.shapes.map { Item(id: $0.id, name: $0.name, cost: $0.cost, minLevel: 0, color: nil) }
        case .colors: Shop.colors.map { Item(id: $0.id, name: $0.name, cost: $0.cost, minLevel: 0, color: $0.color) }
        case .auras: Shop.auras.map { Item(id: $0.id, name: $0.name, cost: $0.cost, minLevel: $0.minLevel, color: nil) }
        }
    }

    private var gallery: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                // Kein Lazy-Stapel: `scrollTo` braucht die Kachel schon gebaut,
                // und 35 Kacheln sind wenig.
                HStack(spacing: ShopStyle.tileSpacing) {
                    ForEach(catalog(tab)) { item in
                        tile(item)
                            .id("\(tab.rawValue):\(item.id)")
                    }
                }
                .padding(.vertical, MenuStyle.tightSpacing)
            }
            .scrollIndicators(.hidden)
            .frame(height: ShopStyle.tileHeight + MenuStyle.tightSpacing * 2)
            // Wer den Laden oeffnet, soll sehen, was er traegt - ohne erst
            // dorthin zu blaettern (HangarView.ts `buildGallery`).
            .onAppear { proxy.scrollTo("\(tab.rawValue):\(selected(tab))", anchor: .center) }
            .onChange(of: tab) { _, newTab in proxy.scrollTo("\(newTab.rawValue):\(selected(newTab))", anchor: .center) }
        }
    }

    private func tile(_ item: Item) -> some View {
        let isOwned = owned(tab).contains(item.id)
        let isEquipped = equipped(tab) == item.id
        let isActive = selected(tab) == item.id
        let stateText = isEquipped ? "GETRAGEN" : isActive ? "ANPROBE" : isOwned ? "BESITZ" : GermanNumber.int(item.cost)
        // Die Kategorie gehoert zur Kachel, nicht zum gerade offenen Reiter:
        // Ein Tippen waehrend des Reiterwechsels schrieb sonst eine Form-ID
        // in die Farbauswahl.
        let category = tab
        return Button {
            withAnimation(.spring(duration: MenuStyle.pressSpring)) { selection[category] = item.id }
            updatePreview()
        } label: {
            VStack(spacing: MenuStyle.chipStackSpacing) {
                tileMark(item)
                    .frame(height: ShopStyle.tileSwatchSize)
                Text(item.name)
                    .font(.system(size: ShopStyle.tileNameSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(MenuStyle.minTextScale)
                HStack(spacing: MenuStyle.tightSpacing) {
                    if !isOwned {
                        Image(systemName: "circle.hexagongrid.fill")
                            .foregroundStyle(Color(hex: MenuPalette.coin))
                    }
                    Text(stateText)
                        .kerning(ShopStyle.tileStateKern)
                        .foregroundStyle(isEquipped ? accent : Color(hex: PaletteHex.inkDim))
                }
                .font(.system(size: ShopStyle.tileStateSize, weight: .bold, design: .rounded).monospacedDigit())
            }
            .padding(MenuStyle.chipStackSpacing)
            .frame(width: ShopStyle.tileWidth, height: ShopStyle.tileHeight)
            .glassPanel(tint: tint, cornerRadius: ShopStyle.tileCornerRadius)
            .overlay {
                if isActive {
                    RoundedRectangle(cornerRadius: ShopStyle.tileCornerRadius, style: .continuous)
                        .strokeBorder(accent, lineWidth: ShopStyle.tileSelectedStroke)
                        .shadow(color: accent.opacity(MenuStyle.accentGlowAlpha), radius: MenuStyle.smallGlowRadius)
                }
            }
            // Was man nicht hat, bleibt sichtbar, aber zurueckgenommen - ein
            // verstecktes Ziel weckt kein Sparen. Farben SIND das Bild und
            // bleiben voll (HangarView.ts `refresh`).
            .opacity(!isOwned && tab != .colors ? ShopStyle.lockedTileAlpha : 1)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel("\(item.name), \(isEquipped ? "getragen" : isOwned ? "im Besitz" : "\(GermanNumber.int(item.cost)) Coins")")
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    @ViewBuilder
    private func tileMark(_ item: Item) -> some View {
        switch tab {
        case .colors:
            Circle()
                .fill(item.color.map { AnyShapeStyle(Color(hex: $0)) }
                    ?? AnyShapeStyle(AngularGradient(colors: ShopStyle.worldColorWheel.map { Color(hex: $0) },
                                                     center: .center)))
                .overlay(Circle().strokeBorder(.white.opacity(MenuStyle.edgeTopAlpha), lineWidth: MenuStyle.edgeWidth))
                .frame(width: ShopStyle.tileSwatchSize, height: ShopStyle.tileSwatchSize)
        case .shapes:
            Image(systemName: ShipLook.hasOwnModel(shapeId: item.id) ? "airplane" : "paperplane.fill")
                .font(.system(size: ShopStyle.tileIconSize, weight: .semibold))
                .foregroundStyle(Color(hex: PaletteHex.ink))
        case .auras:
            Image(systemName: item.id == Shop.defaultShipAura ? "circle.slash" : "sparkles")
                .font(.system(size: ShopStyle.tileIconSize, weight: .semibold))
                .foregroundStyle(accent)
        }
    }

    // MARK: Details und Handlung

    private var detailCard: some View {
        let items = catalog(tab)
        let item = items.first { $0.id == selected(tab) } ?? items[0]
        let isOwned = owned(tab).contains(item.id)
        let isEquipped = equipped(tab) == item.id
        let levelLocked = item.minLevel > save.level
        let missing = item.cost - save.coins
        let position = (items.firstIndex { $0.id == item.id } ?? 0) + 1

        var status = "\(item.name): \(CosmeticCollectionSystem.statusText(save, category: tab, id: item.id, equipped: isEquipped))"
        if levelLocked { status += " \u{00B7} ab Level \(item.minLevel)" }
        if !isOwned && missing > 0 { status += " \u{00B7} \(GermanNumber.int(missing)) Coins fehlen" }

        let title: String = if isEquipped {
            "Bereits ausger\u{00FC}stet"
        } else if levelLocked {
            "Ab Level \(item.minLevel)"
        } else if isOwned {
            "\(item.name) ausr\u{00FC}sten"
        } else {
            "Kaufen \u{00B7} \(GermanNumber.int(item.cost)) Coins"
        }
        let enabled = !isEquipped && !levelLocked && (isOwned || missing <= 0)

        return VStack(alignment: .leading, spacing: MenuStyle.innerSpacing) {
            HStack(alignment: .firstTextBaseline) {
                EyebrowText(CosmeticCollectionSystem.categoryLabel(tab), color: accent)
                Spacer(minLength: 0)
                Text("\(position) von \(items.count) \u{00B7} \(owned(tab).count) im Besitz")
                    .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
            }
            Text(status)
                .font(.system(size: PageStyle.cardBodySize, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink))
                .fixedSize(horizontal: false, vertical: true)
            Text(note(for: item))
                .font(.system(size: PageStyle.cardMetaSize, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.subtitleAlpha))
                .fixedSize(horizontal: false, vertical: true)
            AccentButton(title: title, icon: isOwned ? "checkmark" : "bag.fill", accent: accent, tint: tint,
                         enabled: enabled, wide: true) { act(item) }
        }
        .glassCard(tint: tint)
    }

    /// Was die Vorschau zeigt - und was (noch) nicht.
    private func note(for item: Item) -> String {
        switch tab {
        case .shapes:
            ShipLook.hasOwnModel(shapeId: item.id)
                ? "3D-Schiff mit eigenem Modell."
                : "2D-Form aus dem Web: fliegt in der App vorerst als \(ShipLook.fallbackShapeName)."
        case .colors:
            item.color == nil
                ? "Weltfarbe: heller Rumpf, Schein in der Farbe der Raumzone."
                : "F\u{00E4}rbt den Rumpf des Schiffs."
        case .auras:
            item.id == Shop.defaultShipAura
                ? "Ohne Aura."
                : "Auren zeigt die App noch nicht im Flug - Kauf und Besitz gelten trotzdem."
        }
    }

    private var collectionLine: some View {
        let summary = CosmeticCollectionSystem.shopSummaryText(save)
        return VStack(spacing: MenuStyle.tightSpacing) {
            Text(summary.counts)
            Text(summary.activity)
        }
        .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
        .foregroundStyle(Color(hex: PaletteHex.inkDim).opacity(MenuStyle.dimTextAlpha))
        .lineLimit(1)
        .minimumScaleFactor(MenuStyle.minTextScale)
    }

    /// Wie `ShopScene.ts act()`: Besitz wird angezogen, alles andere gekauft.
    private func act(_ item: Item) {
        let category = tab
        let isOwned = owned(category).contains(item.id)
        let outcome = model.change { save in
            switch (category, isOwned) {
            case (.shapes, true): ProgressionSystem.equipShip(shape: item.id, in: &save)
            case (.colors, true): ProgressionSystem.equipShip(color: item.id, in: &save)
            case (.auras, true): ProgressionSystem.equipShip(aura: item.id, in: &save)
            case (.shapes, false): ProgressionSystem.purchaseShipShape(item.id, in: &save)
            case (.colors, false): ProgressionSystem.purchaseShipColor(item.id, in: &save)
            case (.auras, false): ProgressionSystem.purchaseShipAura(item.id, in: &save)
            }
        }
        // ShopScene.ts: Besitz und Auswahl fuer den naechsten Abgleich vormerken.
        if outcome != .rejected { model.cosmeticsChanged() }
        switch outcome {
        case .saved:
            if !isOwned { purchaseCount += 1 }
            feedback.show(Feedback(text: isOwned ? "\(item.name) ausger\u{00FC}stet" : "\(item.name) gekauft und ausger\u{00FC}stet",
                          icon: isOwned ? "checkmark.circle" : "bag.fill", color: accent))
        case .unsaved:
            feedback.show(.unsaved)
        case .rejected:
            feedback.show(Feedback(text: "Nicht m\u{00F6}glich: zu wenig Coins oder Level.", icon: "exclamationmark.circle",
                          color: Color(hex: PaletteHex.danger)))
        }
        updatePreview()
    }

    private func markSeen(_ category: CosmeticCategory) {
        guard save.newCosmeticIds?.contains(where: { $0.hasPrefix("\(category.rawValue):") }) == true else { return }
        SaveSystem.shared.markCosmeticsSeen(category)
        model.reloadSave()
    }
}
