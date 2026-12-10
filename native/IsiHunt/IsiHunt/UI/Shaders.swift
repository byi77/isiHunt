import SpriteKit
import simd

/// Die beiden Shader des Stils D. Je einer fuer alle Nodes: Werte pro Node
/// laufen ueber Attribute (`SKAttribute`), nicht ueber Uniforms - so bleiben
/// alle Relikte mit derselben Textur in einem Zeichenaufruf.
enum Shaders {
    /// Rotierende Planetenoberflaeche.
    ///
    /// Die Textur ist die kachelbare Oberflaeche aus `Textures.planetSurface`,
    /// das Sprite genau so gross wie die Scheibe. Die Oberflaeche laeuft im
    /// Laengengrad (`asin` der Zeilenposition) - so draengt sie sich am Rand
    /// zusammen wie auf einer Kugel - und bricht mit `fract()` um. Kein
    /// Spiegeln mehr: Die Kachel ist beim Laden nahtlos gemacht worden.
    ///
    /// `a_disc` = (Phase in Kachelbreiten, -, -, -).
    /// `a_rim`  = Farbe des Randlichts (rgb) + Staerke.
    static let planet: SKShader = {
        let source = """
        void main() {
            vec2 p = v_tex_coord * 2.0 - 1.0;
            float r2 = min(dot(p, p), 1.0);
            float z = sqrt(1.0 - r2);
            float row = sqrt(max(1.0 - p.y * p.y, 0.0001));
            float lon = asin(clamp(p.x / row, -1.0, 1.0)) / 3.1415927 + 0.5;
            vec2 uv = vec2(fract(a_disc.x + lon * \(f(PlanetShading.visibleSpan))), p.y * 0.5 + 0.5);
            vec4 c = texture2D(u_texture, uv);
            vec3 n = vec3(p.x, p.y, z);
            float lit = dot(n, normalize(vec3(\(f(PlanetShading.lightX)), \(f(PlanetShading.lightY)), \(f(PlanetShading.lightZ)))));
            float shade = mix(\(f(PlanetShading.nightLevel)), \(f(PlanetShading.dayLevel)),
                              smoothstep(\(f(PlanetShading.terminatorFrom)), \(f(PlanetShading.terminatorTo)), lit));
            float rim = pow(1.0 - z, \(f(PlanetShading.rimPower))) * a_rim.w * mix(\(f(PlanetShading.rimNightShare)), 1.0, smoothstep(-0.4, 0.5, lit));
            vec3 rgb = c.rgb * shade + a_rim.rgb * rim;
            float edge = 1.0 - smoothstep(1.0 - \(f(PlanetShading.edgeSoftness)), 1.0, sqrt(r2));
            gl_FragColor = vec4(rgb, 1.0) * edge * v_color_mix.a;
        }
        """
        let shader = SKShader(source: source)
        shader.attributes = [
            SKAttribute(name: "a_disc", type: .vectorFloat4),
            SKAttribute(name: "a_rim", type: .vectorFloat4),
        ]
        return shader
    }()

    /// Bogen um einen Mittelpunkt, von zwoelf Uhr im Uhrzeigersinn gefuellt -
    /// Restzeit der Relikte und Serienfenster der Figur. Ersetzt den pro
    /// Prozent neu gebauten `SKShapeNode`-Pfad.
    ///
    /// `a_arc`   = (Anteil 0...1, halbe Linienstaerke relativ zum Radius, Deckkraft, -).
    /// `a_color` = Farbe (rgb) + ungenutzt.
    static let arc: SKShader = {
        let source = """
        void main() {
            vec2 p = v_tex_coord * 2.0 - 1.0;
            float d = length(p);
            float hw = a_arc.y;
            float band = 1.0 - smoothstep(hw * 0.45, hw, abs(d - (1.0 - hw)));
            float ang = atan(p.x, p.y);
            if (ang < 0.0) { ang += 6.2831853; }
            float on = step(ang / 6.2831853, a_arc.x);
            float a = band * on * a_arc.z * v_color_mix.a;
            gl_FragColor = vec4(a_color.rgb * a, a);
        }
        """
        let shader = SKShader(source: source)
        shader.attributes = [
            SKAttribute(name: "a_arc", type: .vectorFloat4),
            SKAttribute(name: "a_color", type: .vectorFloat4),
        ]
        return shader
    }()

    /// GLSL braucht Fliesskomma-Literale mit Punkt ("1.0", nicht "1").
    private static func f(_ value: Double) -> String {
        String(format: "%.4f", value)
    }
}

/// Ein Planet mit rotierender Oberflaeche - teilt sich `Shaders.planet`.
final class PlanetSprite: SKSpriteNode {
    private let disc: SKAttributeValue
    private var discValue: simd_float4

    /// - Parameters:
    ///   - discDiameter: Durchmesser der sichtbaren Scheibe in Szenenpunkten.
    init(image: PlanetImage, grade: PlanetGrade, discDiameter: Double, rim: UInt32, rimStrength: Double) {
        discValue = simd_float4(0, 0, 0, 0)
        disc = SKAttributeValue(vectorFloat4: discValue)
        let texture = Textures.planetSurface(image, grade: grade)
        super.init(texture: texture, color: .white, size: CGSize(width: discDiameter, height: discDiameter))
        shader = Shaders.planet
        setValue(disc, forAttribute: "a_disc")
        let color = UIColor(hex: rim)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        setValue(SKAttributeValue(vectorFloat4: simd_float4(Float(r), Float(g), Float(b), Float(rimStrength))),
                 forAttribute: "a_rim")
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("nur aus Code") }

    /// Phase in Kachelbreiten (1 = einmal ganz herum).
    func setPhase(_ phase: Double) {
        // Nur der Rest zaehlt; so bleibt die Zahl auch nach langer Zeit genau.
        discValue.x = Float(phase.truncatingRemainder(dividingBy: 1))
        disc.vectorFloat4Value = discValue
        setValue(disc, forAttribute: "a_disc")
    }
}

/// Bogen-Sprite fuer `Shaders.arc`.
final class ArcSprite: SKSpriteNode {
    private let arc: SKAttributeValue
    private var arcValue: simd_float4
    private(set) var ratio: Double = -1

    /// - Parameters:
    ///   - radius: Mittellinie des Bogens.
    ///   - maxLineWidth: groesste vorkommende Linienstaerke - sie bestimmt
    ///     die Groesse des Sprites.
    init(radius: Double, maxLineWidth: Double, color: UInt32) {
        let outer = radius + maxLineWidth / 2
        arcValue = simd_float4(0, Float(maxLineWidth / 2 / outer), 1, 0)
        arc = SKAttributeValue(vectorFloat4: arcValue)
        super.init(texture: Textures.glow, color: .white, size: CGSize(width: outer * 2, height: outer * 2))
        self.outerRadius = outer
        shader = Shaders.arc
        setValue(arc, forAttribute: "a_arc")
        setColor(color)
    }

    private var outerRadius: Double = 1

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("nur aus Code") }

    func setColor(_ hex: UInt32) {
        let color = UIColor(hex: hex)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        setValue(SKAttributeValue(vectorFloat4: simd_float4(Float(r), Float(g), Float(b), 1)), forAttribute: "a_color")
    }

    /// Der Shader legt die Linie innen an den Aussenrand. Eine duennere Linie
    /// rueckt dabei um die halbe Breitendifferenz nach aussen - bei einem
    /// Punkt Unterschied (Restzeitbogen normal/eilig) nicht zu sehen.
    func update(ratio: Double, lineWidth: Double, alpha: Double) {
        self.ratio = ratio
        arcValue.x = Float(ratio)
        arcValue.y = Float(lineWidth / 2 / outerRadius)
        arcValue.z = Float(alpha)
        arc.vectorFloat4Value = arcValue
        setValue(arc, forAttribute: "a_arc")
    }
}
