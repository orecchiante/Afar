import AppKit
import AfarCore

/// Lugar que se dibuja. Cada uno tiene su momento del día y su forma de mostrar el paso de la pausa.
enum Scene: String { case coast, mountains, lake, desert }

/// Un paisaje: el lugar y sus colores, del cielo más alto a la loma más cercana.
struct Palette {
    var scene = Scene.coast
    var zenith, sky, low, glow, sun, farRidge, nearRidge: NSColor

    typealias Named = (id: String, name: String, palette: Palette)

    /// Colores de la costa. `id` es lo que se guarda en los ajustes.
    static let coasts: [Named] = [
        ("horaAzul", L("Hora azul"), Palette("#0f2458", "#2b5da8", "#8db4e0", "#f7dfc9", "#fff3e0", "#7ba0cf", "#0a1840")),
        ("alba", L("Ocaso"), Palette("#33406f", "#8a7aa6", "#e8a9a0", "#ffe3c2", "#fff4e2", "#b98fa6", "#241d3f")),
        ("fiordo", L("Fiordo"), Palette("#0a3a46", "#277a80", "#9bcfc2", "#f0f0d6", "#fffbe8", "#6faaa6", "#052229")),
        ("noche", L("Noche"), Palette("#060a1a", "#142046", "#34497d", "#8ea3d0", "#f1f4ff", "#33456f", "#03050f")),
    ]
    static let mountains: Named = ("cordillera", L("Cordillera"),
        Palette("#2f6fb5", "#7db2dd", "#cfe2ea", "#ffe6bd", "#fff6dd", "#8398bd", "#131b36", scene: .mountains))
    static let lake: Named = ("lago", L("Lago"),
        Palette("#2a78bd", "#5aa9dc", "#a9d8ec", "#e6f4f0", "#ffffff", "#7fa6c2", "#0a2f33", scene: .lake))
    static let desert: Named = ("desierto", L("Desierto"),
        Palette("#050818", "#10163c", "#2a2a5e", "#66497a", "#f6ecd2", "#2d2555", "#0b0819", scene: .desert))

    static let customID = "personalizado"
    static let automaticID = "segunLaHora"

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

    /// ¿Es una de las versiones de la costa?
    static func isCoast(_ id: String) -> Bool { id == customID || coasts.contains { $0.id == id } }

    /// La costa con los últimos colores que se eligieron para ella.
    static var chosenCoast: String {
        let id = Prefs.d.string(forKey: Prefs.landscape) ?? ""
        return isCoast(id) ? id : Prefs.d.string(forKey: Prefs.coastColors) ?? coasts[0].id
    }

    /// Un paisaje por su `id`; si no se conoce, la costa original.
    static func named(_ id: String) -> Palette {
        if id == customID { return Palette(base: NSColor(hex: Prefs.d.string(forKey: Prefs.customColor) ?? "")) }
        if id == automaticID { return at(DayPart.at(Date())) }
        return ([mountains, lake, desert] + coasts).first { $0.id == id }?.palette ?? coasts[0].palette
    }

    static func at(_ part: DayPart) -> Palette {
        switch part {
        case .morning: mountains.palette
        case .midday: lake.palette
        case .evening: named(chosenCoast)
        case .night: desert.palette
        }
    }
}

extension NSColor {
    func mixed(with other: NSColor, _ amount: CGFloat) -> NSColor { blended(withFraction: amount, of: other) ?? self }

    /// Luminosidad percibida (0 = negro, 1 = blanco), como en las guías de accesibilidad.
    var luminance: CGFloat {
        let c = usingColorSpace(.sRGB) ?? self
        func f(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(c.redComponent) + 0.7152 * f(c.greenComponent) + 0.0722 * f(c.blueComponent)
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

    private func buildCoast() {
        let p = palette, w = bounds.width, h = bounds.height, r = h * 0.05
        paint(sky, [p.zenith, p.sky, p.low, p.glow])
        placeSun(radius: r, glow: h * 0.9) {
            let top = h * (Self.horizon + 0.27), bottom = h * Self.horizon - r * 1.1
            return CGPoint(x: w * Self.sunX, y: top + (bottom - top) * $0)
        }
        buildGround()
        glints.frame = CGRect(x: w * Self.sunX - h * 0.11, y: h * (Self.horizon - 0.115), width: h * 0.22, height: h * 0.115)
        buildGlints()
        move(glints, "opacity", fps: 10) { 0.8 - 0.75 * $0 }
        let g = h * 0.62
        lamp.bounds = CGRect(x: 0, y: 0, width: g, height: g)
        lamp.position = lampCenter
        buildLamp()
        move(lamp, "opacity", knots: [Self.lampStart]) { max(0, ($0 - Self.lampStart) / (1 - Self.lampStart)) } // espera a que oscurezca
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
                     p.zenith.mixed(with: p.nearRidge, 0.5), p.nearRidge], to: ground)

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
                    [p.glow.withAlphaComponent(0), p.glow.withAlphaComponent(0.35)], to: ground)

        // Cabo con el faro.
        buildTower()
        addShape(land(size, from: 0.70, to: 1.01, base: Self.shore, height: Self.cape),
                 p.farRidge.mixed(with: p.nearRidge, 0.74), to: ground)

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
