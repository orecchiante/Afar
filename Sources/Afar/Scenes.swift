import AppKit

/// Los otros lugares: cordillera al amanecer, lago de día y desierto de noche.
/// Las lomas del primer plano son siempre oscuras: el texto y el contador van encima.
extension LandscapeView {
    private var w: CGFloat { bounds.width }
    private var h: CGFloat { bounds.height }
    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: y * h) }

    /// Número entre 0 y 1 que siempre sale igual para la misma `i`: reparte cosas sin orden aparente.
    private static func scatter(_ i: Int, _ salt: Double) -> CGFloat {
        let v = sin(Double(i) * 127.1 + salt * 311.7) * 43758.5453
        return CGFloat(v - v.rounded(.down))
    }

    private func polygon(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    /// Loma del primer plano, alta a la izquierda (el texto) y baja a la derecha (el contador).
    private func foreground(_ color: NSColor) {
        addShape(land(bounds.size, from: -0.01, to: 1.01, base: 0) { x in
            0.345 - 0.16 * Self.smooth(0.38, 0.95, x) + 0.007 * sin(x * 10 + 0.6) + 0.003 * sin(x * 33)
        }, color, to: ground)
    }

    // MARK: - Cordillera

    /// El sol sale entre las cumbres: la nieve pasa de violeta a blanca y se apaga la ventana del refugio.
    func buildMountains() {
        let p = palette
        paint(sky, ["#1b2450", "#4d4a86", "#b67c9a", "#f2ab8b"].map { NSColor(hex: $0) }, end: [p.zenith, p.sky, p.low, p.glow])
        placeSun(radius: h * 0.045, glow: h * 1.15) { [w, h] in CGPoint(x: w * 0.575, y: h * (0.5 + 0.335 * $0)) }

        // Cumbres y pasos, de izquierda a derecha. El sol aparece por el paso más bajo.
        range([(-0.06, 0.52), (0.03, 0.635), (0.085, 0.575), (0.2, 0.755), (0.3, 0.61), (0.36, 0.665), (0.44, 0.565), (0.485, 0.6),
               (0.575, 0.505), (0.665, 0.61), (0.71, 0.575), (0.81, 0.7), (0.885, 0.6), (0.945, 0.65), (1.06, 0.54)],
              rock: NSColor(hex: "#4b4a7c"), end: p.farRidge, snow: 0.6)
        haze(0.37, 0.2, NSColor(hex: "#e39a92"), end: p.glow)

        let hills = NSColor(hex: "#302f5c"), litHills = NSColor(hex: "#4d6488")
        addShape(land(bounds.size, from: -0.01, to: 1.01, base: 0.2) { x in
            0.445 + 0.035 * sin(x * 7.5 + 2.2) + 0.014 * sin(x * 19 + 1) + 0.003 * sin(x * 71)
        }, hills, to: ground, end: litHills)
        haze(0.24, 0.18, NSColor(hex: "#a8738f").withAlphaComponent(0.5), end: NSColor(hex: "#c4d6e2").withAlphaComponent(0.4), solid: true)
        let valley = NSColor(hex: "#211f45")
        let slope: (CGFloat) -> CGFloat = { x in
            0.29 + 0.1 * Self.smooth(0.52, 0.9, x) + 0.006 * sin(x * 23) + 0.002 * sin(x * 90)
        }
        addShape(land(bounds.size, from: -0.01, to: 1.01, base: 0, height: slope), valley, to: ground, end: NSColor(hex: "#2b4063"))
        buildRefuge(at: at(Self.towerX, slope(Self.towerX) - 0.004))
        foreground(p.nearRidge)
    }

    /// Cordón de montañas: picos y pasos alternados, con nieve por encima de `snow` y la cara más lejana al sol en sombra.
    private func range(_ points: [(x: CGFloat, y: CGFloat)], rock: NSColor, end: NSColor, snow: CGFloat, lightX: CGFloat = 0.575) {
        // Filo quebrado: cada tramo se parte y se desvía un poco.
        var ridge: [[CGPoint]] = []
        for i in 0..<points.count - 1 {
            let (a, b) = (points[i], points[i + 1]), n = 9
            ridge.append((0...n).map { k in
                let t = CGFloat(k) / CGFloat(n)
                let jag = k == 0 || k == n ? 0 : (Self.scatter(i * 20 + k, 1) - 0.5) * 0.02
                return at(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t + jag)
            })
        }
        let line = ridge.flatMap { $0 }
        addShape(polygon([at(points[0].x, 0.2)] + line + [at(points.last!.x, 0.2)]), rock, to: ground, end: end)

        let caps = CGMutablePath(), shades = CGMutablePath()
        for i in stride(from: 1, to: points.count - 1, by: 2) {
            let peak = points[i], left = ridge[i - 1], right = ridge[i]
            // Nieve: baja en puntas por las dos laderas.
            if peak.y > snow + 0.02 {
                let depth = (peak.y - snow) * h
                let top = peak.y * h
                let l = left.reversed().prefix { $0.y > top - depth }, r = right.prefix { $0.y > top - depth }
                if let a = l.last, let b = r.last, l.count > 1, r.count > 1 {
                    let teeth = 6
                    let hem = (1..<teeth).map { k -> CGPoint in
                        let t = CGFloat(k) / CGFloat(teeth)
                        let drop = k % 2 == 0 ? 0 : 0.3 + 0.35 * Self.scatter(i * 9 + k, 2)
                        return CGPoint(x: b.x + (a.x - b.x) * t, y: b.y + (a.y - b.y) * t - depth * drop * 0.6 + depth * 0.12)
                    }
                    caps.addPath(polygon(l.reversed() + r.dropFirst() + hem))
                }
            }
            // Cara en sombra: la que no mira al sol, con el borde en zigzag desde la cumbre.
            let away: CGFloat = peak.x < lightX ? -1 : 1
            let side = away < 0 ? Array(left.reversed()) : right
            let drop = (peak.y - 0.36) * h
            let edge = (1...6).map { k -> CGPoint in
                let t = CGFloat(k) / 6
                let zig = (k % 2 == 0 ? 0.012 : -0.016) * h * (1 + t)
                return CGPoint(x: peak.x * w + away * (t * 0.03 * h) + zig * away, y: peak.y * h - drop * t)
            }
            shades.addPath(polygon(side + edge.reversed()))
        }
        addShape(caps, NSColor(hex: "#a592bd"), to: ground, end: NSColor(hex: "#ffffff"))
        addShape(shades, NSColor(hex: "#1f2150").withAlphaComponent(0.4), to: ground, end: NSColor(hex: "#3d5a92").withAlphaComponent(0.42))
    }

    /// Bruma que se junta en la base de los cerros. Con `solid`, sigue hasta abajo.
    private func haze(_ y: CGFloat, _ height: CGFloat, _ color: NSColor, end: NSColor, solid: Bool = false) {
        let c = solid ? color : color.withAlphaComponent(0.6), e = solid ? end : end.withAlphaComponent(0.6)
        addGradient(CGRect(x: 0, y: h * y, width: w, height: h * height), [c.withAlphaComponent(0), c], to: ground, end: [e.withAlphaComponent(0), e])
    }

    private func buildRefuge(at base: CGPoint) {
        let u = h * 0.034, hut = CALayer()
        hut.position = base
        ground.addSublayer(hut)
        func quad(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGPath { CGPath(rect: CGRect(x: x0 * u, y: y0 * u, width: (x1 - x0) * u, height: (y1 - y0) * u), transform: nil) }
        func shape(_ points: [(CGFloat, CGFloat)]) -> CGPath { polygon(points.map { CGPoint(x: $0.0 * u, y: $0.1 * u) }) }
        let wall = NSColor(hex: "#15142f"), litWall = NSColor(hex: "#7a4a3c")
        addShape(quad(0.5, 0.9, 0.78, 1.75), wall, to: hut, end: NSColor(hex: "#1c2744"))              // chimenea
        addShape(shape([(-1, -0.3), (1, -0.3), (1, 0.7), (-1, 0.7)]), wall, to: hut, end: litWall)
        addShape(shape([(-1.25, 0.62), (1.25, 0.62), (0.78, 1.35), (-0.78, 1.35)]), NSColor(hex: "#454079"), to: hut, end: NSColor(hex: "#e9eef6"))
        addShape(quad(-0.62, 0.08, -0.12, 0.48), NSColor(hex: "#ffd488"), to: hut, end: NSColor(hex: "#2c2536"))
        addShape(quad(0.3, -0.3, 0.68, 0.45), NSColor(hex: "#0c0b20"), to: hut, end: NSColor(hex: "#3a2530"))
        let r = u * 2.6, light = CAGradientLayer()
        light.type = .radial
        light.frame = CGRect(x: -0.37 * u - r, y: 0.28 * u - r, width: r * 2, height: r * 2)
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 1)
        light.colors = [0.5, 0.12, 0].map { NSColor(hex: "#ffd488").withAlphaComponent($0).cgColor }
        hut.addSublayer(light)
        move(light, "opacity", knots: [0.65]) { max(0, 1 - $0 / 0.65) }
    }

    // MARK: - Lago

    /// Pleno día: un velero se aleja hacia la otra orilla y las nubes pasan despacio.
    func buildLake() {
        let p = palette
        paint(sky, [p.zenith, p.sky, p.low, p.glow])
        // El sol está alto, fuera de la vista: solo llega su luz.
        sun.bounds = .zero
        sunGlow.bounds = CGRect(x: 0, y: 0, width: h * 1.7, height: h * 1.7)
        sunGlow.position = at(0.6, 1.02)
        sunGlow.colors = [0.5, 0.2, 0.06, 0].map { NSColor.white.withAlphaComponent($0).cgColor }
        sunGlow.locations = [0, 0.25, 0.55, 1]
        cloud(0.1, 0.84, 0.3, drift: 0.05)
        cloud(0.69, 0.9, 0.2, drift: 0.03)
        cloud(0.5, 0.67, 0.13, drift: 0.02)

        let z = Self.horizon
        // Volcán nevado y su reflejo.
        let cone: (CGFloat) -> CGFloat = { x in
            let t = abs(x - 0.27) / 0.27
            return z + 0.27 * pow(max(0, 1 - max(t, 0.055)), 1.75)
        }
        addShape(land(bounds.size, from: 0, to: 0.54, base: z, height: cone), p.farRidge, to: ground)
        let steps = 14, x0: CGFloat = 0.202, x1: CGFloat = 0.338
        let top = (0...60).map { k in x0 + (x1 - x0) * CGFloat(k) / 60 }.map { at($0, cone($0)) }
        let hem = (1..<steps).reversed().map { k -> CGPoint in
            let x = x0 + (x1 - x0) * CGFloat(k) / CGFloat(steps)
            return at(x, cone(x) - (k % 2 == 0 ? 0.012 : 0.025 + 0.045 * Self.scatter(k, 4)) * Self.smooth(0, 0.3, 1 - abs(x - 0.27) / 0.068))
        }
        addShape(polygon(top + hem), NSColor(hex: "#f7fbfd"), to: ground)
        let slope = (0...30).map { k in 0.284 + 0.256 * CGFloat(k) / 30 }.map { at($0, cone($0)) }
        addShape(polygon(slope + [at(0.36, z), at(0.325, z + 0.06), at(0.33, z + 0.1), at(0.298, z + 0.15), at(0.302, z + 0.19)]),
                 NSColor(hex: "#2f5f8f").withAlphaComponent(0.24), to: ground)

        // La otra orilla, con bosque.
        let farShore: (CGFloat) -> CGFloat = { x in z + 0.035 + 0.02 * sin(x * 8 + 0.7) + 0.008 * sin(x * 21) + 0.0022 * sin(x * 190) * sin(x * 71) }
        addShape(land(bounds.size, from: -0.01, to: 1.01, base: z, height: farShore), NSColor(hex: "#6fa79c"), to: ground)
        addShape(land(bounds.size, from: 0.5, to: 1.01, base: z) { x in
            z + 0.085 * Self.smooth(0.5, 0.95, x) + 0.008 * sin(x * 30) + 0.0025 * sin(x * 210) * Self.smooth(0.52, 0.6, x)
        }, NSColor(hex: "#3f8379"), to: ground)

        addGradient(CGRect(x: 0, y: 0, width: w, height: h * z),
                    [NSColor(hex: "#8cc7dc"), NSColor(hex: "#3f93bb"), NSColor(hex: "#1d6288"), NSColor(hex: "#0f4058"), p.nearRidge], to: ground)
        // Reflejos: el volcán y la orilla, más tenues hacia abajo.
        addShape(polygon([at(0.13, z), at(0.41, z), at(0.292, z - 0.07), at(0.248, z - 0.07)]), NSColor.white.withAlphaComponent(0.14), to: ground)
        addGradient(CGRect(x: 0, y: h * (z - 0.045), width: w, height: h * 0.045),
                    [NSColor(hex: "#3f8379").withAlphaComponent(0.5), NSColor(hex: "#3f8379").withAlphaComponent(0)], to: ground)
        let ripples = CGMutablePath()
        for i in 0..<70 {
            let depth = pow(Self.scatter(i, 5), 1.4), y = z - 0.012 - 0.17 * depth
            let width = (0.012 + 0.035 * Self.scatter(i, 6)) * (0.5 + depth), thick = h * (0.0012 + 0.0026 * depth)
            let x = 0.6 + (Self.scatter(i, 7) - 0.5) * (0.34 + 0.6 * depth)
            ripples.addRoundedRect(in: CGRect(x: x * w, y: y * h, width: width * w, height: thick), cornerWidth: thick / 2, cornerHeight: thick / 2)
        }
        addShape(ripples, NSColor.white.withAlphaComponent(0.34), to: ground)

        buildSailboat()

        // Punta con árboles, a la derecha.
        let point: (CGFloat) -> CGFloat = { x in 0.3 + 0.075 * Self.smooth(0.84, 0.97, x) + 0.003 * sin(x * 80) }
        let near = NSColor(hex: "#17504f")
        let trees = CGMutablePath()
        for (x, size) in [(0.905, 0.085), (0.93, 0.125), (0.953, 0.1), (0.977, 0.15), (1.0, 0.12)] as [(CGFloat, CGFloat)] {
            trees.addPath(pine(at(x, point(x) - 0.006), size * h))
        }
        addShape(trees, NSColor(hex: "#123f42"), to: ground)
        addShape(land(bounds.size, from: 0.83, to: 1.01, base: 0.295, height: point), near, to: ground)
        foreground(p.nearRidge)
    }

    /// Nube de base plana. `x`, `y`: esquina de abajo; `size`: ancho, en fracciones de la pantalla.
    private func cloud(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, drift: CGFloat) {
        let s = size * h * 1.6, path = CGMutablePath()
        path.addRoundedRect(in: CGRect(x: 0, y: 0, width: s, height: s * 0.14), cornerWidth: s * 0.07, cornerHeight: s * 0.07)
        for (cx, r) in [(0.24, 0.1), (0.42, 0.16), (0.6, 0.125), (0.75, 0.08)] as [(CGFloat, CGFloat)] {
            // Medio círculo apoyado en la base.
            path.move(to: CGPoint(x: (cx + r) * s, y: s * 0.07))
            path.addArc(center: CGPoint(x: cx * s, y: s * 0.07), radius: r * s, startAngle: 0, endAngle: .pi, clockwise: false)
            path.closeSubpath()
        }
        let c = addShape(path, NSColor.white.withAlphaComponent(0.82), to: far)
        move(c, "position", fps: 15) { [w, h] in NSValue(point: CGPoint(x: w * (x + drift * $0), y: h * y)) }
    }

    private func pine(_ base: CGPoint, _ size: CGFloat) -> CGPath {
        let path = CGMutablePath(), half = size * 0.2
        path.addRect(CGRect(x: base.x - size * 0.02, y: base.y, width: size * 0.04, height: size * 0.2))
        for k in 0..<4 { // pisos de ramas, más angostos hacia arriba
            let t = CGFloat(k) / 4, y = base.y + size * (0.12 + 0.62 * t), r = half * (1 - 0.72 * t)
            path.move(to: CGPoint(x: base.x - r, y: y))
            path.addLine(to: CGPoint(x: base.x + r, y: y))
            path.addLine(to: CGPoint(x: base.x, y: y + size * (0.33 - 0.05 * t)))
            path.closeSubpath()
        }
        return path
    }

    private func buildSailboat() {
        let u = h * 0.15, boat = CALayer()
        ground.addSublayer(boat)
        func shape(_ points: [(CGFloat, CGFloat)]) -> CGPath { polygon(points.map { CGPoint(x: $0.0 * u, y: $0.1 * u) }) }
        // Reflejo, bajo el casco.
        addShape(shape([(-0.3, -0.03), (0.3, -0.03), (0.16, -0.34), (-0.12, -0.42)]), NSColor.white.withAlphaComponent(0.16), to: boat)
        func sail(_ foot: CGPoint, _ head: CGPoint, _ clew: CGPoint, _ belly: CGPoint) -> CGPath {
            let q = CGMutablePath()
            q.move(to: CGPoint(x: foot.x * u, y: foot.y * u))
            q.addLine(to: CGPoint(x: head.x * u, y: head.y * u))
            q.addQuadCurve(to: CGPoint(x: clew.x * u, y: clew.y * u), control: CGPoint(x: belly.x * u, y: belly.y * u))
            q.closeSubpath()
            return q
        }
        addShape(CGPath(rect: CGRect(x: -0.008 * u, y: 0.1 * u, width: 0.016 * u, height: 0.93 * u), transform: nil), NSColor(hex: "#16384a"), to: boat)
        addShape(sail(CGPoint(x: -0.02, y: 0.18), CGPoint(x: -0.02, y: 1), CGPoint(x: -0.4, y: 0.2), CGPoint(x: -0.34, y: 0.55)), NSColor(hex: "#ffffff"), to: boat)
        addShape(sail(CGPoint(x: 0.03, y: 0.17), CGPoint(x: 0.02, y: 0.88), CGPoint(x: 0.36, y: 0.17), CGPoint(x: 0.25, y: 0.42)), NSColor(hex: "#f2b45c"), to: boat)
        let hull = CGMutablePath()
        hull.move(to: CGPoint(x: -0.4 * u, y: 0.11 * u))
        hull.addLine(to: CGPoint(x: 0.44 * u, y: 0.12 * u))
        hull.addQuadCurve(to: CGPoint(x: 0.24 * u, y: -0.04 * u), control: CGPoint(x: 0.36 * u, y: 0))
        hull.addLine(to: CGPoint(x: -0.32 * u, y: -0.04 * u))
        hull.closeSubpath()
        addShape(hull, NSColor(hex: "#16384a"), to: boat)
        // Se aleja: más pequeño y más cerca del horizonte.
        move(boat, "position") { [w, h] in NSValue(point: CGPoint(x: w * (0.6 + 0.17 * $0), y: h * (0.335 + 0.092 * $0))) }
        move(boat, "transform") { NSValue(caTransform3D: CATransform3DMakeScale(1 - 0.68 * $0, 1 - 0.68 * $0, 1)) }
    }

    // MARK: - Desierto

    /// Noche: sale la luna, aparecen las estrellas y el observatorio abre su cúpula.
    func buildDesert() {
        let p = palette
        paint(sky, ["#101638", "#2a2a62", "#6b4a7e", "#d0826f"].map { NSColor(hex: $0) }, end: [p.zenith, p.sky, p.low, p.glow])
        milkyWay()
        stars()
        let r = h * 0.04, knots = (1..<8).map { CGFloat($0) / 8 }
        placeSun(radius: r, glow: h * 0.62, strength: 0.75, knots: knots) { [w, h] p in
            CGPoint(x: w * (0.5 + 0.1 * p), y: h * (0.41 + 0.4 * sin(p * .pi / 2)))
        }
        sunGlow.colors = [0.34, 0.11, 0.03, 0].map { p.sun.withAlphaComponent($0).cgColor }
        // Luna creciente: un disco menos otro, corrido hacia un lado.
        sun.backgroundColor = nil
        let disc = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: r * 2, height: r * 2), transform: nil)
        let moon = disc.subtracting(CGPath(ellipseIn: CGRect(x: -r * 0.62, y: r * 0.3, width: r * 1.9, height: r * 1.9), transform: nil))
        addShape(moon, p.sun, to: sun)

        // Volcanes lejanos, cerros y la llanura.
        let size = bounds.size, base: CGFloat = 0.3
        func cone(_ x: CGFloat, _ peak: CGFloat, _ half: CGFloat, _ height: CGFloat, _ flat: CGFloat) -> CGFloat {
            height * pow(max(0, 1 - max(abs(x - peak) / half, flat)), 1.5)
        }
        addShape(land(size, from: -0.01, to: 1.01, base: base) { x in
            0.425 + max(cone(x, 0.2, 0.24, 0.205, 0.05), cone(x, 0.385, 0.16, 0.1, 0.09), cone(x, 0.98, 0.2, 0.07, 0.1)) + 0.0025 * sin(x * 60)
        }, NSColor(hex: "#5e4574"), to: ground, end: p.farRidge)
        haze(0.4, 0.09, NSColor(hex: "#d0826f"), end: p.glow)
        let mesa: (CGFloat) -> CGFloat = { x in
            0.392 + 0.055 * Self.smooth(0.66, 0.8, x) + 0.004 * sin(x * 26) + 0.002 * sin(x * 83)
        }
        buildObservatory(at: at(Self.towerX, mesa(Self.towerX) - 0.004))
        addShape(land(size, from: -0.01, to: 1.01, base: 0.2, height: mesa), NSColor(hex: "#3b2b55"), to: ground, end: NSColor(hex: "#221d44"))
        // Duna, con la cresta que separa la luz de la sombra.
        let dune: (CGFloat) -> CGFloat = { x in 0.3 + 0.045 * sin(x * 5.2 - 1.35) + 0.012 * sin(x * 11 + 2) }
        addShape(land(size, from: -0.01, to: 1.01, base: 0, height: dune), NSColor(hex: "#2b1f44"), to: ground, end: NSColor(hex: "#181436"))
        foreground(p.nearRidge)
    }

    /// Franja tenue que cruza el cielo.
    private func milkyWay() {
        let band = CAGradientLayer(), light = NSColor(hex: "#b9b4ea")
        band.bounds = CGRect(x: 0, y: 0, width: w * 1.6, height: h * 0.36)
        band.position = at(0.36, 0.8)
        band.startPoint = CGPoint(x: 0.5, y: 0)
        band.endPoint = CGPoint(x: 0.5, y: 1)
        band.colors = [0, 0.07, 0.17, 0.09, 0].map { light.withAlphaComponent($0).cgColor }
        band.locations = [0, 0.3, 0.52, 0.68, 1]
        band.transform = CATransform3DMakeRotation(0.42, 0, 0, 1)
        far.addSublayer(band)
        move(band, "opacity", knots: [0.35], fps: 10) { max(0, ($0 - 0.35) / 0.65) }
    }

    /// Las estrellas aparecen por grupos repartidos por todo el cielo, las más brillantes primero.
    private func stars() {
        let groups = 7
        for g in 0..<groups {
            let path = CGMutablePath(), bright = g == 0
            for i in 0..<(bright ? 12 : 34) {
                let id = g * 100 + i, x = Self.scatter(id, 8)
                var y = 0.5 + 0.5 * Self.scatter(id, 9)
                if g > 3, i % 2 == 0 { y = 0.8 + (x - 0.36) * w / h * 0.446 + (Self.scatter(id, 10) - 0.5) * 0.17 } // más juntas en la franja
                guard y > 0.47, y < 1 else { continue }
                let r = h * (bright ? 0.0019 : 0.0007 + 0.0007 * Self.scatter(id, 11))
                path.addEllipse(in: CGRect(x: x * w - r, y: y * h - r, width: r * 2, height: r * 2))
            }
            let s = addShape(path, NSColor(hex: g % 3 == 1 ? "#ffe9d2" : "#eef0ff"), to: far)
            let from = 0.12 * CGFloat(g) - 0.1, to = from + 0.28
            move(s, "opacity", knots: [from, to], fps: 15) { min(1, max(0, ($0 - from) / (to - from))) }
        }
    }

    private func buildObservatory(at base: CGPoint) {
        let u = h * 0.052, site = CALayer()
        site.position = base
        ground.addSublayer(site)
        let lit = NSColor(hex: "#d9b7bd"), litEnd = NSColor(hex: "#a9a5cc"), dark = NSColor(hex: "#14112c")
        func dome(_ x: CGFloat, _ r: CGFloat, _ wall: CGFloat) {
            addShape(CGPath(rect: CGRect(x: (x - r * 0.94) * u, y: -0.2 * u, width: r * 1.88 * u, height: (wall + 0.2) * u), transform: nil),
                     lit.mixed(with: dark, 0.35), to: site, end: litEnd.mixed(with: dark, 0.4))
            let half = CGMutablePath(), center = CGPoint(x: x * u, y: wall * u)
            half.addArc(center: center, radius: r * u, startAngle: 0, endAngle: .pi, clockwise: false)
            half.closeSubpath()
            addShape(half, lit, to: site, end: litEnd)
            // Abertura de la cúpula: se ensancha durante la pausa.
            let slit = addShape(CGPath(rect: CGRect(x: -0.17 * r * u, y: r * 0.12 * u, width: 0.34 * r * u, height: r * 0.84 * u), transform: nil), dark, to: site)
            slit.position = CGPoint(x: center.x - r * 0.18 * u, y: center.y)
            move(slit, "transform.scale.x", knots: [0.3, 0.75]) { 0.12 + 0.88 * min(1, max(0, ($0 - 0.3) / 0.45)) }
        }
        dome(-1.75, 0.55, 0.42)
        dome(0, 1, 0.75)
        dome(1.6, 0.42, 0.34)
    }
}
