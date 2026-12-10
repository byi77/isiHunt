import CoreImage
import CoreImage.CIFilterBuiltins
import IsiHuntCore
import SpriteKit
import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: Double = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255,
            alpha: CGFloat(alpha)
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

/// Weisse Texturen, einmal erzeugt und per Farbe getintet. Regel aus
/// CLAUDE.md: "Texturen sind weiss und werden getintet" - sonst entscheidet
/// nicht mehr die Seltenheitsfarbe allein, wie ein Relikt aussieht. Echte
/// Bilder (Planeten, Flamme) bleiben, wie sie sind (ART_STYLE "Nativer Stil D").
///
/// Alles wird einmal gezeichnet und danach nur noch gestreckt, gedreht und
/// getintet: Pfade pro Frame neu zu bauen kostet bei vielen Nodes mehr als
/// ein 120-Hz-Frame hergibt.
enum Textures {
    private static let size: CGFloat = 128
    /// Harter Kern mit weicher Kante.
    static let core = disc(softness: 0.18)
    /// Weicher Schein fuer additive Glows.
    static let glow = disc(softness: 1.0)
    /// Leuchtstaub: heller Kern, langer Auslauf.
    static let mote = radial(stops: [(0, 1), (0.22, 0.55), (1, 0)])

    private static func disc(softness: CGFloat) -> SKTexture {
        radial(stops: [(1 - softness, 1), (1, 0)])
    }

    /// Radialer Verlauf in Weiss mit (Position, Deckkraft)-Stuetzstellen.
    private static func radial(stops: [(CGFloat, CGFloat)]) -> SKTexture {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let image = renderer.image { ctx in
            let colors = stops.map { UIColor.white.withAlphaComponent($0.1).cgColor } as CFArray
            let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: stops.map(\.0)
            )!
            let center = CGPoint(x: size / 2, y: size / 2)
            ctx.cgContext.drawRadialGradient(
                gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: size / 2, options: []
            )
        }
        return SKTexture(image: image)
    }

    // MARK: Ringe und Strahlen

    private static let ringSize: CGFloat = RelicStyle.arcTextureSize
    /// Duenner Ring, der die ganze Textur ausfuellt (Orbit, Ringblitz,
    /// Sammelradius, Vorwarnung).
    static let ring: SKTexture = {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: ringSize, height: ringSize))
        let image = renderer.image { ctx in
            let line = ringSize * RelicStyle.orbitLineFraction
            let rect = CGRect(x: line, y: line, width: ringSize - 2 * line, height: ringSize - 2 * line)
            ctx.cgContext.setStrokeColor(UIColor.white.cgColor)
            ctx.cgContext.setLineWidth(line)
            ctx.cgContext.strokeEllipse(in: rect)
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// Obere Ringhaelfte (hinter dem Planeten) und untere (davor). Ausschnitte
    /// derselben Textur - kein zweites Bild, und beide bleiben im selben Batch.
    static let ringBackHalf = SKTexture(rect: CGRect(x: 0, y: 0.5, width: 1, height: 0.5), in: ring)
    static let ringFrontHalf = SKTexture(rect: CGRect(x: 0, y: 0, width: 1, height: 0.5), in: ring)

    /// Strahlenkranz des Legendaeren: weiche Keile, die nach aussen auslaufen.
    static let corona: SKTexture = {
        let side: CGFloat = 256
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: side / 2, y: side / 2)
            let rays = RelicStyle.coronaRayCount
            cg.saveGState()
            let wedges = CGMutablePath()
            for index in 0..<rays {
                let angle = CGFloat(index) / CGFloat(rays) * 2 * .pi
                let spread = .pi / CGFloat(rays) * (index.isMultiple(of: 2) ? 0.42 : 0.26)
                let reach = side / 2 * (index.isMultiple(of: 2) ? 1 : 0.78)
                wedges.move(to: center)
                wedges.addLine(to: CGPoint(x: center.x + cos(angle - spread) * reach, y: center.y + sin(angle - spread) * reach))
                wedges.addLine(to: CGPoint(x: center.x + cos(angle + spread) * reach, y: center.y + sin(angle + spread) * reach))
                wedges.closeSubpath()
            }
            cg.addPath(wedges)
            cg.clip()
            let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.2, 1])!
            cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: side / 2, options: [])
            cg.restoreGState()
        }
        return SKTexture(image: image)
    }()

    /// Vierstrahliger Stern fuer Wiedergeburt und Vorwarnung.
    static let star: SKTexture = {
        let side: CGFloat = 128
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let c = side / 2
            let path = CGMutablePath()
            let inner = side * 0.07
            for index in 0..<8 {
                let angle = CGFloat(index) / 8 * 2 * .pi
                let r = index.isMultiple(of: 2) ? c : inner
                let point = CGPoint(x: c + cos(angle) * r, y: c + sin(angle) * r)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            cg.addPath(path)
            cg.clip()
            let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            cg.drawRadialGradient(gradient, startCenter: CGPoint(x: c, y: c), startRadius: 0,
                                  endCenter: CGPoint(x: c, y: c), endRadius: c, options: [])
        }
        return SKTexture(image: image)
    }()

    // MARK: Hindernisse

    /// Mine: dunkler Zackenkoerper (fest dunkel, nicht getintet - was nicht
    /// leuchtet, kann man nicht einsammeln) ...
    static let mineBody = mine(fill: true, symbol: nil)
    /// ... und Kontur mit Symbol in Weiss, getintet je Hindernisart.
    static let mineOutlinePenalty = mine(fill: false, symbol: .penalty)
    static let mineOutlineBrake = mine(fill: false, symbol: .brake)

    private static func mine(fill: Bool, symbol: ObstacleMode?) -> SKTexture {
        let side = CGFloat(ObstacleStyle.textureSize)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let c = side / 2
            let outer = side * 0.48
            let inner = outer * ObstacleStyle.spikeInnerFraction
            let spikes = ObstacleStyle.spikeCount
            let path = CGMutablePath()
            for index in 0..<(spikes * 2) {
                let angle = CGFloat(index) / CGFloat(spikes * 2) * 2 * .pi - .pi / 2
                // Ungleich lange Zacken: Truemmer, kein Zahnrad.
                let jitter: CGFloat = index.isMultiple(of: 4) ? 1 : 0.86
                let r = index.isMultiple(of: 2) ? outer * jitter : inner
                let point = CGPoint(x: c + cos(angle) * r, y: c + sin(angle) * r)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            cg.setLineJoin(.round)
            if fill {
                cg.addPath(path)
                cg.setFillColor(UIColor(hex: ObstacleStyle.bodyColor, alpha: 0.96).cgColor)
                cg.fillPath()
                // Innerer Kern etwas heller, damit der Koerper Volumen hat.
                cg.setFillColor(UIColor(hex: ObstacleStyle.bodyColor).withAlphaComponent(1).cgColor)
                cg.fillEllipse(in: CGRect(x: c - inner * 0.8, y: c - inner * 0.8, width: inner * 1.6, height: inner * 1.6))
                return
            }
            cg.setStrokeColor(UIColor.white.cgColor)
            cg.setLineWidth(side * 0.022)
            cg.addPath(path)
            cg.strokePath()
            // Gestrichelter Innenring: Relikte haben eine geschlossene Kontur,
            // Hindernisse eine unterbrochene (ART_STYLE 2.1).
            cg.setLineWidth(side * 0.016)
            cg.setLineDash(phase: 0, lengths: [side * 0.05, side * 0.04])
            let ringR = inner * 0.78
            cg.strokeEllipse(in: CGRect(x: c - ringR, y: c - ringR, width: ringR * 2, height: ringR * 2))
            cg.setLineDash(phase: 0, lengths: [])
            let s = side * 0.1
            cg.setLineWidth(side * 0.03)
            cg.setLineCap(.round)
            let symbolPath = CGMutablePath()
            if symbol == .penalty {
                // Sanduhr: kostet Zeit.
                symbolPath.move(to: CGPoint(x: c - s * 0.7, y: c - s))
                symbolPath.addLine(to: CGPoint(x: c + s * 0.7, y: c - s))
                symbolPath.addLine(to: CGPoint(x: c - s * 0.7, y: c + s))
                symbolPath.addLine(to: CGPoint(x: c + s * 0.7, y: c + s))
                symbolPath.closeSubpath()
            } else {
                // Doppelter Winkel gegen die Flugrichtung: bremst.
                for offset in [-s * 0.45, s * 0.45] {
                    symbolPath.move(to: CGPoint(x: c + offset + s * 0.4, y: c - s * 0.7))
                    symbolPath.addLine(to: CGPoint(x: c + offset - s * 0.4, y: c))
                    symbolPath.addLine(to: CGPoint(x: c + offset + s * 0.4, y: c + s * 0.7))
                }
            }
            cg.addPath(symbolPath)
            cg.strokePath()
        }
        return SKTexture(image: image)
    }

    // MARK: Kulisse

    /// Radialer Tiefseeverlauf: hell oben in der Mitte, dunkel nach aussen.
    static func deepSea(_ palette: DeepSeaPalette) -> SKTexture {
        let width = BackdropStyle.gradientTextureWidth
        let height = BackdropStyle.gradientTextureHeight
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
        let image = renderer.image { ctx in
            let colors = [UIColor(hex: palette.top).cgColor, UIColor(hex: palette.mid).cgColor,
                          UIColor(hex: palette.bottom).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                      locations: [0, BackdropStyle.gradientMidStop, 1])!
            ctx.cgContext.setFillColor(UIColor(hex: palette.bottom).cgColor)
            ctx.cgContext.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let center = CGPoint(x: width / 2, y: 0)
            ctx.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                             endRadius: height, options: [.drawsAfterEndLocation])
        }
        return SKTexture(image: image)
    }

    /// Senkrechte Blende: oben deckend, unten durchsichtig (hinter dem HUD).
    static let topFade: SKTexture = {
        let height: CGFloat = 64
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: height))
        let image = renderer.image { ctx in
            let colors = [UIColor.black.cgColor, UIColor.black.withAlphaComponent(0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        }
        return SKTexture(image: image)
    }()

    /// Vignette: Mitte frei, Raender weiss (getintet fuer Schlussphase und Blitze).
    static let vignette: SKTexture = {
        let side: CGFloat = 128
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let image = renderer.image { ctx in
            let colors = [UIColor.white.withAlphaComponent(0).cgColor, UIColor.white.withAlphaComponent(0.25).cgColor,
                          UIColor.white.cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.45, 0.75, 1])!
            let center = CGPoint(x: side / 2, y: side / 2)
            ctx.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                             endRadius: side / 2 * 1.42, options: [.drawsAfterEndLocation])
        }
        return SKTexture(image: image)
    }()

    // MARK: Echte Bilder

    /// Kachelbare Oberflaeche eines Planetenbilds fuer `Shaders.planet`.
    ///
    /// Warum nicht das Bild selbst: Die gemalten Planeten sind keine
    /// Kugelkarten. Am Ende einer Bildzeile musste der Shader bisher spiegeln,
    /// und die Spiegelachse lief als sichtbare Symmetrielinie ueber die Kugel.
    /// Hier wird die Scheibe einmal Zeile fuer Zeile abgewickelt (jede Sehne auf
    /// die volle Breite) und das rechte Ende ueber den linken Rand geblendet -
    /// danach laeuft die Kachel mit `fract()` ohne Naht und ohne Spiegel um.
    @MainActor
    static func planetSurface(_ image: PlanetImage, grade: PlanetGrade = .none) -> SKTexture {
        let key = "\(image.rawValue)|\(grade.saturation)|\(grade.brightness)|\(grade.contrast)|\(grade.hueShift)"
        if let cached = surfaceCache[key] { return cached }
        let texture = gradedImage(image, grade: grade).flatMap { makeSurface($0, disc: image.disc) }
            .map { SKTexture(cgImage: $0) } ?? core
        surfaceCache[key] = texture
        return texture
    }

    @MainActor private static var surfaceCache: [String: SKTexture] = [:]
    private static let ciContext = CIContext(options: [.cacheIntermediates: false])

    private static func gradedImage(_ image: PlanetImage, grade: PlanetGrade) -> CGImage? {
        guard let path = Bundle.main.path(forResource: image.fileName, ofType: "webp"),
              let source = UIImage(contentsOfFile: path), let cgImage = source.cgImage
        else { return nil }
        guard grade != .none else { return cgImage }
        var output = CIImage(cgImage: cgImage)
        let controls = CIFilter.colorControls()
        controls.inputImage = output
        controls.saturation = Float(grade.saturation)
        controls.brightness = Float(grade.brightness)
        controls.contrast = Float(grade.contrast)
        output = controls.outputImage ?? output
        if grade.hueShift != 0 {
            let hue = CIFilter.hueAdjust()
            hue.inputImage = output
            hue.angle = Float(grade.hueShift)
            output = hue.outputImage ?? output
        }
        return ciContext.createCGImage(output, from: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
            ?? cgImage
    }

    /// RGBA-Puffer mit Zeile 0 oben, wie CoreGraphics ihn fuellt.
    private struct Pixels {
        let width: Int
        let height: Int
        var data: [UInt8]

        init(width: Int, height: Int) {
            self.width = width
            self.height = height
            data = [UInt8](repeating: 0, count: width * height * 4)
        }

        init?(_ image: CGImage) {
            self.init(width: image.width, height: image.height)
            let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
                guard let context = Pixels.context(buffer.baseAddress, width, height) else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            if !drawn { return nil }
        }

        static func context(_ base: UnsafeMutableRawPointer?, _ width: Int, _ height: Int) -> CGContext? {
            CGContext(data: base, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }

        /// Bilinear, Koordinaten in Pixeln (Mitte des ersten Pixels = 0,5).
        func sample(_ x: Double, _ y: Double) -> SIMD4<Double> {
            let fx = Swift.min(Swift.max(x - 0.5, 0), Double(width - 1))
            let fy = Swift.min(Swift.max(y - 0.5, 0), Double(height - 1))
            let x0 = Int(fx), y0 = Int(fy)
            let x1 = Swift.min(x0 + 1, width - 1), y1 = Swift.min(y0 + 1, height - 1)
            let tx = fx - Double(x0), ty = fy - Double(y0)
            let top = pixel(x0, y0) * (1 - tx) + pixel(x1, y0) * tx
            let bottom = pixel(x0, y1) * (1 - tx) + pixel(x1, y1) * tx
            return top * (1 - ty) + bottom * ty
        }

        func pixel(_ x: Int, _ y: Int) -> SIMD4<Double> {
            let i = (y * width + x) * 4
            return SIMD4(Double(data[i]), Double(data[i + 1]), Double(data[i + 2]), Double(data[i + 3]))
        }

        mutating func set(_ x: Int, _ y: Int, _ value: SIMD4<Double>) {
            let i = (y * width + x) * 4
            for c in 0..<4 { data[i + c] = UInt8(Swift.min(Swift.max(value[c].rounded(), 0), 255)) }
        }

        func image() -> CGImage? {
            var copy = data
            return copy.withUnsafeMutableBytes { buffer in
                Pixels.context(buffer.baseAddress, width, height)?.makeImage()
            }
        }
    }

    private static func makeSurface(_ source: CGImage, disc: (centerX: Double, centerY: Double, radius: Double)) -> CGImage? {
        guard let pixels = Pixels(source) else { return nil }
        let unwrapWidth = PlanetSurface.unwrapWidth
        let height = PlanetSurface.height
        let tileWidth = Int((Double(unwrapWidth) * (1 - PlanetSurface.crossfadeFraction)).rounded())
        let overlap = unwrapWidth - tileWidth
        let w = Double(pixels.width), h = Double(pixels.height)
        // Scheibengeometrie ist in Texturkoordinaten mit y nach oben gemessen.
        let cx = disc.centerX * w
        let cy = (1 - disc.centerY) * h
        let radius = disc.radius / 2 * w

        // Abwickeln: Laengengrad gleichmaessig im Winkel, damit der Shader mit
        // `asin` genau zurueckrechnet.
        var unwrapped = Pixels(width: unwrapWidth, height: height)
        for row in 0..<height {
            let lat = ((Double(row) + 0.5) / Double(height) * 2 - 1) * PlanetSurface.latitudeInset
            let chord = (1 - lat * lat).squareRoot()
            for col in 0..<unwrapWidth {
                let s = (Double(col) + 0.5) / Double(unwrapWidth) * 2 - 1
                let px = sin(s * .pi / 2 * PlanetSurface.longitudeInset) * chord
                var c = pixels.sample(cx + px * radius, cy + lat * radius)
                // Opak machen: Halbtransparente Randpixel waeren vormultipliert
                // dunkler und kaemen als Schatten in die Kachel.
                if c.w > 0 { c = SIMD4(c.x * 255 / c.w, c.y * 255 / c.w, c.z * 255 / c.w, 255) }
                unwrapped.set(col, row, c)
            }
        }

        // Ueberblenden: Spalte 0 setzt Spalte `tileWidth` fort, Spalte
        // `overlap` ist wieder unveraendert - die Kachel schliesst stetig.
        var tile = Pixels(width: tileWidth, height: height)
        for row in 0..<height {
            for col in 0..<tileWidth {
                var c = unwrapped.pixel(col, row)
                if col < overlap {
                    let t = Double(col) / Double(overlap)
                    c = unwrapped.pixel(col + tileWidth, row) * (1 - t) + c * t
                }
                tile.set(col, row, c)
            }
        }
        return tile.image()
    }

    /// Triebwerksflamme `cc0-flame_01..06` (CC0, weiss - wird getintet).
    static let flameFrames: [SKTexture] = (1...6).compactMap { index in
        guard let path = Bundle.main.path(forResource: String(format: "cc0-flame_%02d", index), ofType: "png"),
              let image = UIImage(contentsOfFile: path)
        else { return nil }
        return SKTexture(image: image)
    }

    /// Alles, was eine Runde zeichnet, vor dem Countdown auf die GPU legen -
    /// sonst kostet der erste Fang einer Seltenheit einen Ruckler.
    @MainActor
    static func preloadRun(world: WorldStyle, completion: @escaping () -> Void) {
        var textures: [SKTexture] = [core, glow, mote, ring, corona, star, mineBody, mineOutlinePenalty,
                                     mineOutlineBrake, topFade, vignette, planetSurface(world.deep.planet)]
        textures += flameFrames
        for rarity in RarityId.allCases {
            textures.append(planetSurface(RelicPlanets.image(rarity), grade: RelicPlanets.grade(rarity)))
        }
        SKTexture.preload(textures) { DispatchQueue.main.async(execute: completion) }
    }
}

/// Zahlen wie im Web (`toLocaleString('de-DE')`): Punkt als Tausender-,
/// Komma als Dezimaltrenner.
enum GermanNumber {
    private static let integer: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f
    }()

    private static func fraction(_ digits: Int) -> NumberFormatter {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = digits
        return f
    }

    private static let oneDigit = fraction(1)
    private static let twoDigits = fraction(2)

    static func int(_ value: Int) -> String {
        integer.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// `maximumFractionDigits: 1`.
    static func upToOne(_ value: Double) -> String {
        oneDigit.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// `maximumFractionDigits: 2`.
    static func upToTwo(_ value: Double) -> String {
        twoDigits.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// `toFixed(1).replace('.', ',')` - immer genau eine Nachkommastelle.
    static func fixedOne(_ value: Double) -> String {
        String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",")
    }
}
