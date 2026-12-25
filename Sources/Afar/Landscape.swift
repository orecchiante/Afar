import AppKit
import AfarCore

/// Lugar que se dibuja. Cada uno tiene su momento del día y su forma de mostrar el paso de la pausa.
enum Scene: String { case coast, mountains, lake, desert }

/// Un paisaje: el lugar y sus colores, del cielo más alto a la loma más cercana.
struct Palette {
    var scene = Scene.coast
    var zenith, sky, low, glow, sun, farRidge, nearRidge: NSColor

    typealias Named = (id: String, name: String, palette: Palette)
    /// Un lugar y sus versiones de color; la primera es la original. `id` es lo que se guarda en los ajustes.
    struct Place {
        let id: String, name: String, colors: [Named]
        var colorsKey: String { id == Palette.coast.id ? Prefs.coastColors : "colors." + id }
        var customKey: String { id == Palette.coast.id ? Prefs.customColor : "customColor." + id }
        /// Versión elegida para este lugar.
        var chosen: String { Prefs.d.string(forKey: colorsKey) ?? colors[0].id }
        var customColor: String { Prefs.d.string(forKey: customKey) ?? Palette.defaultCustomColor }

        func palette(_ color: String) -> Palette {
            guard color == Palette.customID || color.hasPrefix("#") else { return (colors.first { $0.id == color } ?? colors[0]).palette }
            let base = NSColor(hex: color == Palette.customID ? customColor : color)
            return id == Palette.coast.id ? Palette(base: base) : colors[0].palette.toned(Tone(base: base))
        }
        var palette: Palette { palette(chosen) }
    }

    static let coast = Place(id: "costa", name: L("Costa"), colors: [
        ("horaAzul", L("Hora azul"), Palette("#0f2458", "#2b5da8", "#8db4e0", "#f7dfc9", "#fff3e0", "#7ba0cf", "#0a1840")),
        ("alba", L("Ocaso"), Palette("#33406f", "#8a7aa6", "#e8a9a0", "#ffe3c2", "#fff4e2", "#b98fa6", "#241d3f")),
        ("fiordo", L("Fiordo"), Palette("#0a3a46", "#277a80", "#9bcfc2", "#f0f0d6", "#fffbe8", "#6faaa6", "#052229")),
        ("noche", L("Noche"), Palette("#060a1a", "#142046", "#34497d", "#8ea3d0", "#f1f4ff", "#33456f", "#03050f")),
    ])
    static let mountains = place("cordillera", L("Cordillera"),
        Palette("#2f6fb5", "#7db2dd", "#cfe2ea", "#ffe6bd", "#fff6dd", "#8398bd", "#131b36", scene: .mountains), [
            ("violeta", L("Violeta"), Tone()),
            ("dorado", L("Dorado"), Tone(sky: .init(hue: 72, pull: 0.9, chroma: 0.13, onlyLight: true), land: .init(hue: 40, pull: 0.45, chroma: 0.07))),
            ("glaciar", L("Glaciar"), Tone(sky: .init(hue: 215, pull: 0.72, chroma: 0.08), land: .init(hue: 215, pull: 0.75, chroma: 0.06))),
            ("rosa", L("Rosa"), Tone(sky: .init(hue: 5, pull: 0.55, chroma: 0.1), land: .init(hue: 350, pull: 0.6, chroma: 0.07))),
        ])
    static let lake = place("lago", L("Lago"),
        Palette("#2a78bd", "#5aa9dc", "#a9d8ec", "#e6f4f0", "#ffffff", "#7fa6c2", "#0a2f33", scene: .lake), [
            ("verano", L("Verano"), Tone()),
            ("otono", L("Otoño"), Tone(sky: .init(hue: 75, pull: 0.3, chroma: 0.05), land: .init(hue: 55, pull: 0.95, chroma: 0.1))),
            ("turquesa", L("Turquesa"), Tone(sky: .init(hue: 190, pull: 0.75, chroma: 0.1), land: .init(hue: 165, pull: 0.4, chroma: 0.08))),
            ("niebla", L("Niebla"), Tone(sky: .init(hue: 240, pull: 0.8, chroma: 0.018), land: .init(hue: 200, pull: 0.7, chroma: 0.02))),
        ])
    static let desert = place("desierto", L("Desierto"),
        Palette("#050818", "#10163c", "#2a2a5e", "#66497a", "#f6ecd2", "#2d2555", "#0b0819", scene: .desert), [
            ("violeta", L("Violeta"), Tone()),
            ("cobre", L("Cobre"), Tone(sky: .init(hue: 25, pull: 0.65, chroma: 0.13), land: .init(hue: 40, pull: 0.85, chroma: 0.11))),
            ("indigo", L("Índigo"), Tone(sky: .init(hue: 262, pull: 0.8, chroma: 0.17), land: .init(hue: 265, pull: 0.85, chroma: 0.12))),
            ("esmeralda", L("Esmeralda"), Tone(sky: .init(hue: 175, pull: 0.78, chroma: 0.11), land: .init(hue: 180, pull: 0.82, chroma: 0.085))),
        ])
    static let places = [mountains, lake, coast, desert]

    private static func place(_ id: String, _ name: String, _ base: Palette, _ tones: [(String, String, Tone)]) -> Place {
        Place(id: id, name: name, colors: tones.map { ($0.0, $0.1, base.toned($0.2)) })
    }

    /// El tono del paisaje elegido, ajustado para que el texto se lea siempre encima.
    func tint(dark: Bool) -> NSColor {
        let c = sky.usingColorSpace(.sRGB)!
        var level: CGFloat = 1
        while level > 0.05 {
            let color = NSColor(colorSpace: .sRGB, hue: c.hueComponent, saturation: min(c.saturationComponent, 0.75) * (dark ? 1 : level * 0.6),
                                brightness: dark ? level : 0.96, alpha: 1)
            if dark ? color.luminance <= 0.1 : color.luminance >= 0.58 { return color }
            level -= 0.02
        }
        return NSColor(white: dark ? 0.35 : 0.85, alpha: 1)
    }

    /// El color de acento de macOS más parecido, con el número que usa el sistema, para los controles de los ajustes.
    var nearestAccent: Int {
        let c = tint(dark: true).usingColorSpace(.sRGB)!
        guard c.saturationComponent > 0.15 else { return -1 } // grafito
        switch c.hueComponent * 360 {
        case 15..<45: return 1    // naranja
        case 45..<70: return 2    // amarillo
        case 70..<170: return 3   // verde
        case 170..<255: return 4  // azul
        case 255..<340: return 5  // violeta
        default: return 0         // rojo
        }
    }

    static let customID = "personalizado"
    static let automaticID = "segunLaHora"
    static let defaultCustomColor = "#a8452f"

    /// Cómo cambian los colores de las piezas en esta versión.
    var tone = Tone()

    func toned(_ t: Tone) -> Palette {
        var p = self
        p.tone = t
        for key in [\Palette.zenith, \.sky, \.low, \.glow] { p[keyPath: key] = t.apply(p[keyPath: key], .sky) }
        for key in [\Palette.farRidge, \.nearRidge] { p[keyPath: key] = t.apply(p[keyPath: key], scene == .lake && key == \.farRidge ? .sky : .land) }
        return p
    }

    init(_ zenith: String, _ sky: String, _ low: String, _ glow: String, _ sun: String, _ far: String, _ near: String, scene: Scene = .coast) {
        self.scene = scene
        self.zenith = NSColor(hex: zenith); self.sky = NSColor(hex: sky); self.low = NSColor(hex: low)
        self.glow = NSColor(hex: glow); self.sun = NSColor(hex: sun)
        farRidge = NSColor(hex: far); nearRidge = NSColor(hex: near)
    }

    /// Paisaje completo a partir de un solo color.
    init(base: NSColor) {
        let c = base.usingColorSpace(.sRGB) ?? base
        let h = c.hueComponent, s = c.saturationComponent, b = max(0.35, c.brightnessComponent)
        func tone(_ s: CGFloat, _ b: CGFloat) -> NSColor {
            NSColor(hue: h, saturation: min(1, s), brightness: min(1, b), alpha: 1).usingColorSpace(.sRGB)!
        }
        zenith = tone(s * 1.1, b * 0.45)
        sky = tone(s, b * 0.85)
        low = tone(s * 0.45, max(0.8, b))
        glow = NSColor(hex: "#fbe9d4").mixed(with: tone(s, b), 0.12)
        sun = NSColor(hex: "#fff6e8")
        farRidge = tone(s * 0.5, max(0.65, b * 0.85))
        nearRidge = tone(s * 1.1, 0.2) // siempre oscuro: el texto blanco va encima
    }

    /// El paisaje elegido en los ajustes.
    static var current: Palette { named(Prefs.d.string(forKey: Prefs.landscape) ?? "") }

    /// Un paisaje por su nombre: un lugar («lago»), un lugar y su color («lago/otono», «lago/#a8452f»), «segunLaHora»,
    /// o solo un color de la costa («alba», «#a8452f»). Si no se conoce, la costa.
    static func named(_ id: String) -> Palette {
        if id == automaticID { return at(DayPart.at(Date())) }
        let parts = id.split(separator: "/").map(String.init)
        guard let place = places.first(where: { $0.id == parts.first }) else { return coast.palette(id) }
        return parts.count > 1 ? place.palette(parts[1]) : place.palette
    }

    static func at(_ part: DayPart) -> Palette {
        switch part {
        case .morning: mountains.palette
        case .midday: lake.palette
        case .evening: coast.palette
        case .night: desert.palette
        }
    }
}

/// Una versión de color de un lugar: acerca sus colores a un tono sin cambiar cuánta luz tienen,
/// así las sombras, la profundidad y el contraste del texto quedan igual que en el original.
struct Tone {
    enum Part { case sky, land }
    struct Shift {
        var hue: CGFloat = 0     // tono al que se acerca, en grados
        var pull: CGFloat = 0    // cuánto se acerca, de 0 a 1
        var chroma: CGFloat = 0  // intensidad de ese tono
        var onlyLight = false    // solo los colores claros: el horizonte, y no lo alto del cielo
    }
    var sky = Shift(), land = Shift()

    init(sky: Shift = Shift(), land: Shift = Shift()) { self.sky = sky; self.land = land }

    /// A partir de un color elegido a mano.
    init(base: NSColor) {
        let c = base.oklab, chroma = hypot(c.a, c.b)
        sky = Shift(hue: atan2(c.b, c.a) * 180 / .pi, pull: 0.85, chroma: min(chroma, 0.14) * 0.75)
        land = sky
    }

    func apply(_ color: NSColor, _ part: Part) -> NSColor {
        let s = part == .sky ? sky : land
        guard s.pull > 0 else { return color }
        let c = color.oklab, angle = s.hue * .pi / 180
        let chroma = s.chroma * max(0.3, min(1, c.l / 0.55)) // los tonos oscuros, menos vivos: así no se ven artificiales
        let pull = s.pull * (s.onlyLight ? max(0, min(1, (c.l - 0.55) / 0.3)) : 1)
        return NSColor(l: c.l, a: c.a + (chroma * cos(angle) - c.a) * pull, b: c.b + (chroma * sin(angle) - c.b) * pull, alpha: c.alpha)
    }
}

/// Espacio OKLab: separa la luz del color como lo hace el ojo.
extension NSColor {
    /// De un valor sRGB a la cantidad de luz que representa.
    fileprivate static func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }

    var oklab: (l: CGFloat, a: CGFloat, b: CGFloat, alpha: CGFloat) {
        let c = usingColorSpace(.sRGB) ?? self
        let r = Self.linear(c.redComponent), g = Self.linear(c.greenComponent), b = Self.linear(c.blueComponent)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s, c.alphaComponent)
    }

    convenience init(l: CGFloat, a: CGFloat, b: CGFloat, alpha: CGFloat) {
        let x = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3), y = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
        let z = pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
        func f(_ v: CGFloat) -> CGFloat { let v = max(0, min(1, v)); return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
        self.init(srgbRed: f(4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z), green: f(-1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z),
                  blue: f(-0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z), alpha: alpha)
    }
}

extension NSColor {
    func mixed(with other: NSColor, _ amount: CGFloat) -> NSColor { blended(withFraction: amount, of: other) ?? self }

    /// Luminosidad percibida (0 = negro, 1 = blanco), como en las guías de accesibilidad.
    var luminance: CGFloat {
        let c = usingColorSpace(.sRGB) ?? self
        return 0.2126 * Self.linear(c.redComponent) + 0.7152 * Self.linear(c.greenComponent) + 0.0722 * Self.linear(c.blueComponent)
    }

    func contrast(with other: NSColor) -> CGFloat {
        let l = [luminance, other.luminance].sorted()
        return (l[1] + 0.05) / (l[0] + 0.05)
    }
}

/// Un paisaje que cambia a medida que pasa la pausa y llega a su punto final justo cuando termina.
/// Aquí está lo común y la costa: el sol baja y, al oscurecer, el faro se enciende. Los demás lugares, en `Scenes.swift`.
/// Se usa a pantalla completa en la pausa y en pequeño en los ajustes.
///
/// Todo son formas y degradados, sin imágenes a pantalla completa: una imagen ocupa ~24 MB por monitor
/// Retina y macOS llega a guardarla tres veces. Tampoco hay máscaras grandes, que costarían lo mismo.
final class LandscapeView: NSView {
    var palette: Palette { didSet { rebuild() } }

    let sky = CAGradientLayer()
    let far = CALayer()        // lo que está en el cielo, detrás del sol: estrellas y nubes
    let sunGlow = CAGradientLayer()
    let sun = CALayer()        // sol o luna
    let ground = CALayer()     // agua, montañas y primer plano
    let glints = CALayer()     // reflejos en el agua
    let lamp = CALayer()       // luz del faro
    private var builtSize = CGSize.zero

    /// Algo que cambia durante la pausa: qué valor tiene cuando ha pasado la parte `p` (de 0 a 1).
    /// Entre un punto de `knots` y el siguiente cambia a ritmo constante.
    private struct Motion {
        let layer: CALayer, key: String, knots: [CGFloat], fps: Float
        let value: (CGFloat) -> Any
    }
    private var motions: [Motion] = []
    // Dónde va la escena, para seguir igual si cambia el tamaño o la resolución.
    private var progress: CGFloat = 0
    private var running: (end: Date, total: TimeInterval)?

    /// Dibuja el camino del sol, la luna o el velero: así el paisaje dice cuánto falta. Solo en la pausa, no en las miniaturas.
    var showsCourse = false { didSet { if showsCourse != oldValue { rebuild() } } }
    /// Puntos para seguir una curva a tramos.
    static let curve = (1..<16).map { CGFloat($0) / 16 }

    // Composición, en fracciones del ancho y del alto.
    static let horizon: CGFloat = 0.44
    private static let sunX: CGFloat = 0.56
    static let towerX: CGFloat = 0.845
    private static let towerHeight: CGFloat = 0.185
    private static let shore: CGFloat = 0.355
    private static let maxDusk: CGFloat = 0.42
    private static let lampStart: CGFloat = 0.6  // parte de la pausa en que empieza a encenderse

    init(palette: Palette) {
        self.palette = palette
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        for l in [sky, far, sunGlow, sun, ground, glints, lamp] { layer?.addSublayer(l) }
        sunGlow.type = .radial
        sunGlow.startPoint = CGPoint(x: 0.5, y: 0.5)
        sunGlow.endPoint = CGPoint(x: 1, y: 1)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// En los idiomas que se leen de derecha a izquierda, el paisaje se ve como en un espejo.
    var isMirrored = false { didSet { needsLayout = true } }

    override func layout() {
        super.layout()
        if bounds.size != builtSize { rebuild() }
        layer?.sublayerTransform = isMirrored
            ? CATransform3DConcat(CATransform3DMakeScale(-1, 1, 1), CATransform3DMakeTranslation(bounds.width, 0, 0)) : CATransform3DIdentity
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        rebuild()
    }

    // MARK: - Movimiento

    /// Pone la escena según lo que queda y la deja avanzando sola hasta el final.
    /// El movimiento lo lleva el sistema: este proceso no redibuja nada.
    func start(remaining: TimeInterval, total: TimeInterval) {
        layoutSubtreeIfNeeded()
        let p = CGFloat(1 - max(0, min(1, remaining / max(1, total))))
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Prefs.d.bool(forKey: Prefs.debugReduceMotion) {
            showsCourse = false // quieto, el camino no diría nada
            setProgress(stillMoment) // «Reducir movimiento»: escena quieta; el contador indica lo que falta
            return
        }
        setProgress(1)
        guard p < 1 else { return }
        running = (Date().addingTimeInterval(remaining), total)
        for m in motions {
            let points = [p] + m.knots.filter { $0 > p && $0 < 1 } + [1]
            let a = CAKeyframeAnimation(keyPath: m.key)
            a.values = points.map(m.value)
            a.keyTimes = points.map { NSNumber(value: Double(($0 - p) / (1 - p))) }
            a.duration = max(0.01, remaining)
            a.preferredFrameRateRange = CAFrameRateRange(minimum: min(10, m.fps), maximum: m.fps, preferred: m.fps) // lento: no hace falta más
            m.layer.add(a, forKey: m.key)
        }
    }

    /// Deja la escena quieta en un punto de la pausa (0 = empieza, 1 = termina).
    func setProgress(_ p: CGFloat) {
        layoutSubtreeIfNeeded()
        progress = p
        running = nil
        still { for m in motions { m.layer.setValue(m.value(p), forKeyPath: m.key) } }
    }

    /// Al terminar la pausa, el resplandor crece y vuelve: se nota el final sin leer nada.
    func glowOnce() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, !Prefs.d.bool(forKey: Prefs.debugReduceMotion) else { return }
        let a = CABasicAnimation(keyPath: "transform.scale")
        a.toValue = 1.5
        a.duration = 0.6
        a.autoreverses = true
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sunGlow.add(a, forKey: "final")
    }

    /// El punto de la pausa que mejor resume cada lugar, para la muestra de los ajustes.
    var bestMoment: CGFloat { [.coast: 0.82, .mountains: 0.72, .lake: 0.3, .desert: 0.9][palette.scene]! }
    private var stillMoment: CGFloat { palette.scene == .coast ? 0.45 : bestMoment }

    /// Registra un cambio. `knots`: puntos de la pausa donde cambia de ritmo.
    func move(_ layer: CALayer, _ key: String, knots: [CGFloat] = [], fps: Float = 30, _ value: @escaping (CGFloat) -> Any) {
        motions.append(Motion(layer: layer, key: key, knots: knots, fps: fps, value: value))
    }

    /// Color al terminar la pausa de una pieza que no dice otro: en la costa oscurece; en los demás lugares no cambia.
    private func ending(_ c: NSColor) -> NSColor {
        palette.scene == .coast ? c.mixed(with: palette.nearRidge.withAlphaComponent(c.alphaComponent), Self.maxDusk) : c
    }

    /// Cambios sin la animación automática de Core Animation.
    private func still(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }

    // MARK: - Construcción

    private func rebuild() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        builtSize = bounds.size
        still {
            motions = []
            for l in [far, sun, ground, glints, lamp] { l.sublayers = nil }
            for l in [sky, far, sunGlow, sun, ground, glints, lamp] { l.removeAllAnimations(); l.opacity = 1 }
            for l in [far, ground] { l.frame = bounds }
            sky.frame = bounds
            sky.startPoint = CGPoint(x: 0.5, y: 1)
            sky.endPoint = CGPoint(x: 0.5, y: 0)
            sky.locations = [0, 0.26, 0.46, 0.57]
            switch palette.scene {
            case .coast: buildCoast()
            case .mountains: buildMountains()
            case .lake: buildLake()
            case .desert: buildDesert()
            }
        }
        if let running { start(remaining: running.end.timeIntervalSinceNow, total: running.total) } else { setProgress(progress) }
    }

    /// Sol o luna, de radio `radius`, con su resplandor. `center` dice dónde está en cada momento.
    func placeSun(radius r: CGFloat, glow: CGFloat, strength: CGFloat = 1, knots: [CGFloat] = [], center: @escaping (CGFloat) -> CGPoint) {
        sun.bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2)
        sun.cornerRadius = r
        sun.backgroundColor = palette.sun.cgColor
        sunGlow.bounds = CGRect(x: 0, y: 0, width: glow, height: glow)
        sunGlow.colors = [0.6, 0.2, 0.05, 0].map { palette.glow.withAlphaComponent($0 * strength).cgColor }
        sunGlow.locations = [0, 0.25, 0.55, 1]
        for l in [sun, sunGlow] as [CALayer] { move(l, "position", knots: knots) { NSValue(point: center($0)) } }
    }

    /// Línea tenue por donde pasará algo durante la pausa; lo ya recorrido se ve más claro.
    /// `radius`: el de lo que pasa; la línea no lo cruza, porque se vería a través de la luna.
    /// `ring`: con un círculo que marca la llegada, para lo que no se esconde al terminar.
    func course(in parent: CALayer, radius: CGFloat, ring: Bool = false, _ center: (CGFloat) -> CGPoint) {
        guard showsCourse else { return }
        let points = (0...64).map { center(CGFloat($0) / 64) }, path = CGMutablePath()
        path.addLines(between: points)
        // Parte del camino recorrida en cada punto de la curva.
        var lengths: [CGFloat] = [0]
        for (a, b) in zip(points, points.dropFirst()) { lengths.append(lengths.last! + hypot(b.x - a.x, b.y - a.y)) }
        func line(_ path: CGPath, _ alpha: CGFloat) -> CAShapeLayer {
            let s = addShape(path, .clear, to: parent, end: .clear)
            s.strokeColor = NSColor(hex: "#fff3d6").withAlphaComponent(Prefs.increasesContrast ? min(1, alpha * 1.6) : alpha).cgColor
            s.lineWidth = max(1.5, bounds.height * 0.0022)
            s.lineCap = .round
            return s
        }
        let total = lengths.last!, edge = radius / total
        func done(_ p: CGFloat) -> CGFloat {
            let at = p * CGFloat(lengths.count - 1), i = min(Int(at), lengths.count - 2)
            return (lengths[i] + (lengths[i + 1] - lengths[i]) * (at - CGFloat(i))) / total
        }
        let ahead = line(path, 0.28), behind = line(path, 0.6), limit = ring ? 1 - edge : 1
        ahead.strokeEnd = limit
        move(ahead, "strokeStart", knots: Self.curve) { min(limit, done($0) + edge) }
        move(behind, "strokeEnd", knots: Self.curve) { max(0, done($0) - edge) }
        if ring, let end = points.last {
            _ = line(CGPath(ellipseIn: CGRect(x: end.x - radius, y: end.y - radius, width: radius * 2, height: radius * 2), transform: nil), 0.4)
        }
    }

    private func buildCoast() {
        let p = palette, w = bounds.width, h = bounds.height, r = h * 0.05
        // Al ponerse el sol, lo alto del cielo oscurece y el horizonte se enciende.
        paint(sky, [p.zenith, p.sky, p.low, p.glow], end: duskSky)
        // Con luna (el horizonte es frío) hay estrellas desde el principio; con sol, salen cuando oscurece.
        stars(density: 0.7, floor: 0.6, from: hasMoon ? -0.2 : 0.42, to: hasMoon ? 0.7 : 0.98)
        // Baja en curva hasta esconderse tras el horizonte, justo al terminar.
        let path: (CGFloat) -> CGPoint = {
            let top = h * (Self.horizon + 0.33), bottom = h * Self.horizon - r * 1.1
            return CGPoint(x: w * (0.3 + (Self.sunX - 0.3) * sin($0 * .pi / 2)), y: top + (bottom - top) * (1 - cos($0 * .pi / 2)))
        }
        course(in: far, radius: r, path)
        placeSun(radius: r, glow: h * 0.9, knots: Self.curve, center: path)
        if !hasMoon {
            move(sun, "backgroundColor", fps: 10) { p.sun.mixed(with: NSColor(hex: "#ffd9a0"), $0 * 0.6).cgColor }
            move(sunGlow, "colors", fps: 10) { t in [0.6, 0.2, 0.05, 0].map { p.glow.mixed(with: self.ember, t * 0.6).withAlphaComponent($0).cgColor } }
        }
        buildGround()
        glints.frame = CGRect(x: w * Self.sunX - h * 0.11, y: h * (Self.horizon - 0.115), width: h * 0.22, height: h * 0.115)
        buildGlints()
        move(glints, "position.x", knots: Self.curve) { path($0).x } // el reflejo va debajo del sol
        move(glints, "opacity", fps: 10) { 0.8 - 0.75 * $0 }
        let g = h * 0.62
        lamp.bounds = CGRect(x: 0, y: 0, width: g, height: g)
        lamp.position = lampCenter
        buildLamp()
        move(lamp, "opacity", knots: [Self.lampStart]) { max(0, ($0 - Self.lampStart) / (1 - Self.lampStart)) } // espera a que oscurezca
    }

    private var hasMoon: Bool { palette.glow.oklab.b < 0 }
    /// Color del horizonte cuando el sol se esconde.
    private var ember: NSColor { hasMoon ? palette.glow : palette.glow.mixed(with: NSColor(hex: "#f58a5b"), 0.62) }
    private var duskSky: [NSColor] {
        let p = palette
        return [p.zenith.mixed(with: p.nearRidge, 0.75), p.sky.mixed(with: p.zenith, 0.72),
                p.low.mixed(with: p.sky, 0.5).mixed(with: ember, hasMoon ? 0 : 0.3), ember.mixed(with: p.nearRidge, hasMoon ? 0.42 : 0.06)]
    }

    /// Forma de un solo color, que al terminar la pausa llega a `end`.
    @discardableResult
    func addShape(_ path: CGPath, _ color: NSColor, to parent: CALayer, end: NSColor? = nil) -> CAShapeLayer {
        let s = CAShapeLayer()
        s.path = path
        s.contentsScale = window?.backingScaleFactor ?? 2
        s.fillColor = color.cgColor
        parent.addSublayer(s)
        let end = end ?? ending(color)
        if end != color { move(s, "fillColor", fps: 10) { color.mixed(with: end, $0).cgColor } }
        return s
    }

    /// Colores de un degradado, que al terminar la pausa llegan a `end`.
    func paint(_ g: CAGradientLayer, _ colors: [NSColor], end: [NSColor]? = nil) {
        let end = end ?? colors.map(ending)
        g.colors = colors.map(\.cgColor)
        if end != colors { move(g, "colors", fps: 10) { p in zip(colors, end).map { $0.mixed(with: $1, p).cgColor } } }
    }

    /// Degradado vertical en un rectángulo, de arriba abajo.
    @discardableResult
    func addGradient(_ rect: CGRect, _ colors: [NSColor], to parent: CALayer, end: [NSColor]? = nil) -> CAGradientLayer {
        let g = CAGradientLayer()
        g.frame = rect
        g.startPoint = CGPoint(x: 0.5, y: 1)
        g.endPoint = CGPoint(x: 0.5, y: 0)
        parent.addSublayer(g)
        paint(g, colors, end: end)
        return g
    }

    /// Silueta de tierra entre dos puntos, con la base plana sobre el agua.
    func land(_ size: CGSize, from x0: CGFloat, to x1: CGFloat, base: CGFloat, height: (CGFloat) -> CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x0 * size.width, y: base * size.height))
        let steps = 160
        for i in 0...steps {
            let x = x0 + (x1 - x0) * CGFloat(i) / CGFloat(steps)
            path.addLine(to: CGPoint(x: x * size.width, y: max(base, height(x)) * size.height))
        }
        path.addLine(to: CGPoint(x: x1 * size.width, y: base * size.height))
        path.closeSubpath()
        return path
    }

    static func smooth(_ a: CGFloat, _ b: CGFloat, _ x: CGFloat) -> CGFloat {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    /// Altura del cabo donde está el faro.
    private static func cape(_ x: CGFloat) -> CGFloat {
        shore + 0.075 * smooth(0.715, 0.79, x) + 0.035 * smooth(0.79, 1, x)
            + 0.004 * sin(x * 95) * smooth(0.72, 0.76, x)
    }

    private func buildGround() {
        let p = palette, size = bounds.size, w = size.width, h = size.height
        // Mar: claro en el horizonte y profundo cerca.
        addGradient(CGRect(x: 0, y: h * 0.06, width: w, height: h * (Self.horizon - 0.06)),
                    [p.low.mixed(with: p.sky, 0.45), p.sky.mixed(with: p.zenith, 0.45),
                     p.zenith.mixed(with: p.nearRidge, 0.5), p.nearRidge], to: ground,
                    end: [duskSky[2].mixed(with: p.sky, 0.35), p.sky.mixed(with: p.zenith, 0.75), p.zenith.mixed(with: p.nearRidge, 0.7), p.nearRidge])

        // Islas lejanas, casi del color del aire, y la bruma que se junta en su base.
        func island(_ x0: CGFloat, _ x1: CGFloat, _ top: CGFloat, _ seed: CGFloat, _ color: NSColor) {
            addShape(land(size, from: x0, to: x1, base: Self.horizon) { x in
                let t = (x - x0) / (x1 - x0)
                return Self.horizon + top * pow(sin(.pi * t), 0.8) * (0.78 + 0.22 * sin(t * 9 + seed) + 0.06 * sin(t * 27 + seed))
            }, color, to: ground)
        }
        island(-0.12, 0.33, 0.085, 0.4, p.farRidge.mixed(with: p.low, 0.35))
        island(0.16, 0.45, 0.038, 2.6, p.farRidge.mixed(with: p.sky, 0.25))
        addGradient(CGRect(x: 0, y: h * Self.horizon, width: w, height: h * 0.075),
                    [p.glow.withAlphaComponent(0), p.glow.withAlphaComponent(0.35)], to: ground,
                    end: [ember.withAlphaComponent(0), ember.withAlphaComponent(0.4)])

        // Cabo con el faro: pasto arriba, roca abajo y espuma donde rompe el mar.
        buildTower()
        buildKeeperHouse()
        let grass = p.farRidge.mixed(with: p.nearRidge, 0.66), rock = p.farRidge.mixed(with: p.nearRidge, 0.82)
        let base = Self.shore
        addShape(land(size, from: 0.70, to: 1.01, base: base, height: Self.cape), grass, to: ground)
        // Filo quebrado de la roca, por debajo del pasto.
        let edges: [CGFloat] = [0.62, 0.45, 0.7, 0.55, 0.78, 0.5, 0.58, 0.4, 0.66, 0.52, 0.74, 0.6, 0.42, 0.57, 0.7, 0.48, 0.63, 0.54, 0.76, 0.6, 0.5]
        let cliff = CGMutablePath()
        cliff.move(to: CGPoint(x: 0.706 * w, y: base * h))
        for (i, part) in edges.enumerated() {
            let x = 0.722 + 0.0145 * CGFloat(i) + (i % 3 == 0 ? 0.004 : 0)
            cliff.addLine(to: CGPoint(x: x * w, y: (base + (Self.cape(x) - base) * part) * h))
        }
        cliff.addLine(to: CGPoint(x: 1.02 * w, y: base * h))
        cliff.closeSubpath()
        addShape(cliff, rock, to: ground)
        addGradient(CGRect(x: w * 0.725, y: h * (base - 0.04), width: w * 0.285, height: h * 0.04),
                    [rock.withAlphaComponent(0.6), rock.withAlphaComponent(0)], to: ground)
        let rocks = CGMutablePath(), foam = CGMutablePath()
        for (x, half, top) in [(0.688, 0.0065, 0.009), (0.703, 0.011, 0.017), (0.669, 0.004, 0.005)] as [(CGFloat, CGFloat, CGFloat)] {
            rocks.addLines(between: [CGPoint(x: (x - half) * w, y: base * h), CGPoint(x: (x - half * 0.45) * w, y: (base + top * 0.8) * h),
                                     CGPoint(x: (x + half * 0.2) * w, y: (base + top) * h), CGPoint(x: (x + half) * w, y: base * h)])
            rocks.closeSubpath()
        }
        for (x0, x1, y) in [(0.66, 0.68, 0), (0.678, 0.724, -0.0015), (0.735, 0.79, 0), (0.75, 0.772, -0.007), (0.81, 0.846, -0.001), (0.862, 0.93, 0), (0.885, 0.91, -0.008), (0.95, 1.01, -0.001)] as [(CGFloat, CGFloat, CGFloat)] {
            foam.addRoundedRect(in: CGRect(x: x0 * w, y: (base + y - 0.0014) * h, width: (x1 - x0) * w, height: 0.0028 * h), cornerWidth: 0.0014 * h, cornerHeight: 0.0014 * h)
        }
        addShape(rocks, rock, to: ground)
        addShape(foam, p.glow.withAlphaComponent(0.42), to: ground)

        // Primer plano: oscuro, debajo del texto.
        addShape(land(size, from: -0.01, to: 1.01, base: 0) { x in
            0.335 - 0.19 * Self.smooth(0.36, 0.92, x) + 0.008 * sin(x * 11 + 1) + 0.003 * sin(x * 37)
        }, p.nearRidge.mixed(with: p.zenith, 0.2), to: ground)
    }

    private var lampCenter: CGPoint {
        let base = Self.cape(Self.towerX) - 0.008
        return CGPoint(x: bounds.width * Self.towerX, y: bounds.height * (base + Self.towerHeight * 0.845))
    }

    private func buildTower() {
        let p = palette, H = bounds.height * Self.towerHeight
        let tower = CALayer()
        tower.position = CGPoint(x: bounds.width * Self.towerX, y: bounds.height * (Self.cape(Self.towerX) - 0.008))
        ground.addSublayer(tower)
        func half(_ y: CGFloat) -> CGFloat { H * (0.125 - 0.052 * y / 0.76) } // se angosta hacia arriba
        /// Tramo de la torre entre dos alturas. El sol está a la izquierda: se oscurece hacia la derecha.
        /// La máscara es del tamaño del faro, así que apenas ocupa.
        func slab(_ y0: CGFloat, _ y1: CGFloat, _ lit: NSColor, _ shade: NSColor) {
            let g = CAGradientLayer(), w = half(y0), height = H * (y1 - y0)
            g.frame = CGRect(x: -w, y: H * y0, width: w * 2, height: height)
            g.startPoint = CGPoint(x: 0, y: 0.5)
            g.endPoint = CGPoint(x: 1, y: 0.5)
            let q = CGMutablePath(), inset = w - half(y1)
            q.addLines(between: [CGPoint(x: 0, y: 0), CGPoint(x: w * 2, y: 0),
                                 CGPoint(x: w * 2 - inset, y: height), CGPoint(x: inset, y: height)])
            q.closeSubpath()
            let mask = CAShapeLayer()
            mask.path = q
            mask.contentsScale = window?.backingScaleFactor ?? 2
            g.mask = mask
            tower.addSublayer(g)
            paint(g, [lit, shade])
        }
        slab(0, 0.76, p.glow.mixed(with: .white, 0.25), p.farRidge.mixed(with: p.sky, 0.3))
        for band in [(0.16, 0.32), (0.48, 0.62)] as [(CGFloat, CGFloat)] {
            slab(band.0, band.1, p.sky.mixed(with: p.zenith, 0.2), p.zenith)
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ height: CGFloat) -> CGRect { CGRect(x: -H * x, y: H * y, width: H * x * 2, height: H * height) }
        let dark = p.nearRidge.mixed(with: p.zenith, 0.3)
        let top = CGMutablePath()
        top.addRect(box(0.108, 0.76, 0.028))   // balcón
        top.addRect(box(0.062, 0.788, 0.112))  // linterna
        top.move(to: CGPoint(x: -H * 0.078, y: H * 0.9))
        top.addQuadCurve(to: CGPoint(x: H * 0.078, y: H * 0.9), control: CGPoint(x: 0, y: H * 1.04))
        top.closeSubpath()
        addShape(top, dark, to: tower)
        addShape(CGPath(rect: box(0.006, 0.95, 0.05), transform: nil), dark, to: tower)    // punta
        addShape(CGPath(rect: box(0.046, 0.802, 0.088), transform: nil), p.low, to: tower) // cristal
    }

    /// La casa del farero: su ventana se enciende junto con el faro.
    private func buildKeeperHouse() {
        let p = palette, x: CGFloat = 0.893, u = bounds.height * 0.026, house = CALayer()
        house.position = CGPoint(x: bounds.width * x, y: bounds.height * (Self.cape(x) + 0.007))
        ground.addSublayer(house)
        func shape(_ points: [(CGFloat, CGFloat)]) -> CGPath {
            let q = CGMutablePath()
            q.addLines(between: points.map { CGPoint(x: $0.0 * u, y: $0.1 * u) })
            q.closeSubpath()
            return q
        }
        let roof = p.sky.mixed(with: p.zenith, 0.55)
        addShape(shape([(0.45, 0.8), (0.68, 0.8), (0.68, 1.62), (0.45, 1.62)]), p.zenith, to: house)
        addShape(shape([(-1.05, -0.4), (1.1, -0.4), (1.1, 0.72), (-1.05, 0.72)]), p.glow.mixed(with: p.farRidge, 0.35), to: house)
        addShape(shape([(-1.25, 0.66), (1.3, 0.66), (0.98, 1.34), (-0.93, 1.34)]), roof, to: house)
        addShape(shape([(0.42, -0.4), (0.76, -0.4), (0.76, 0.42), (0.42, 0.42)]), p.zenith, to: house)
        let panes = shape([(-0.62, 0.06), (-0.12, 0.06), (-0.12, 0.44), (-0.62, 0.44)])
        addShape(panes, p.zenith, to: house)
        let light = addShape(panes, NSColor(hex: "#ffdc92"), to: house, end: NSColor(hex: "#ffdc92"))
        move(light, "opacity", knots: [Self.lampStart, 0.75]) { max(0, min(1, ($0 - Self.lampStart) / (0.75 - Self.lampStart))) }
    }

    /// Trazos de luz sobre el agua, más anchos y separados cuanto más cerca.
    private func buildGlints() {
        let size = glints.bounds.size
        var y = size.height, i: CGFloat = 0
        while y > 0 {
            let depth = 1 - y / size.height
            let step = size.height * (0.028 + 0.05 * depth)
            let width = size.width * (0.42 + 0.2 * sin(i * 2.4) + 0.3 * depth)
            let l = CALayer()
            l.frame = CGRect(x: size.width / 2 - width / 2 + size.width * 0.05 * sin(i * 1.7), y: y - step, width: width, height: step * 0.42)
            l.cornerRadius = l.bounds.height / 2
            l.backgroundColor = palette.sun.withAlphaComponent(0.85 * pow(1 - depth, 1.3)).cgColor
            glints.addSublayer(l)
            y -= step
            i += 1
        }
    }

    /// Resplandor de la linterna y dos haces hacia los lados.
    private func buildLamp() {
        let r = lamp.bounds.width / 2, light = NSColor(hex: "#ffe7a8")
        for side in [-1, 1] as [CGFloat] {
            let beam = CAGradientLayer()
            beam.frame = CGRect(x: side < 0 ? 0 : r, y: r * 0.98, width: r, height: r * 0.17)
            beam.startPoint = CGPoint(x: side < 0 ? 1 : 0, y: 0.5)
            beam.endPoint = CGPoint(x: side < 0 ? 0 : 1, y: 0.5)
            beam.colors = [0.6, 0.22, 0.07, 0].map { light.withAlphaComponent($0).cgColor }
            let near: CGFloat = side < 0 ? r : 0, far: CGFloat = side < 0 ? 0 : r
            let shape = CGMutablePath()
            shape.addLines(between: [CGPoint(x: near, y: r * 0.032), CGPoint(x: far, y: r * 0.17),
                                     CGPoint(x: far, y: 0), CGPoint(x: near, y: r * 0.008)])
            let mask = CAShapeLayer()
            mask.path = shape
            mask.contentsScale = window?.backingScaleFactor ?? 2
            beam.mask = mask
            lamp.addSublayer(beam)
        }
        for (radius, alphas) in [(r * 0.22, [0.55, 0.12, 0]), (r * 0.045, [1, 1, 0])] as [(CGFloat, [CGFloat])] {
            let g = CAGradientLayer()
            g.type = .radial
            g.frame = CGRect(x: r - radius, y: r - radius, width: radius * 2, height: radius * 2)
            g.startPoint = CGPoint(x: 0.5, y: 0.5)
            g.endPoint = CGPoint(x: 1, y: 1)
            g.colors = alphas.map { light.withAlphaComponent($0).cgColor }
            lamp.addSublayer(g)
        }
    }
}
