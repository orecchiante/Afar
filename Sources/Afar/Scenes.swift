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

    /// Color de una pieza, según la versión de colores elegida. Lo que tiene color propio (velas, ventanas, láser) no pasa por aquí.
    private func ink(_ hex: String, _ part: Tone.Part = .land) -> NSColor { palette.tone.apply(NSColor(hex: hex), part) }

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
        paint(sky, ["#1b2450", "#4d4a86", "#b67c9a", "#f2ab8b"].map { ink($0, .sky) }, end: [p.zenith, p.sky, p.low, p.glow])
        placeSun(radius: h * 0.045, glow: h * 1.15) { [w, h] in CGPoint(x: w * 0.575, y: h * (0.5 + 0.335 * $0)) }

        // Cumbres y pasos, de izquierda a derecha. El sol aparece por el paso más bajo.
        range([(-0.06, 0.52), (0.03, 0.635), (0.085, 0.575), (0.2, 0.755), (0.3, 0.61), (0.36, 0.665), (0.44, 0.565), (0.485, 0.6),
               (0.575, 0.505), (0.665, 0.61), (0.71, 0.575), (0.81, 0.7), (0.885, 0.6), (0.945, 0.65), (1.06, 0.54)],
              rock: ink("#4b4a7c"), end: p.farRidge, snow: 0.6)
        haze(0.37, 0.2, ink("#e39a92", .sky), end: p.glow)

        addShape(land(bounds.size, from: -0.01, to: 1.01, base: 0.2) { x in
            0.445 + 0.035 * sin(x * 7.5 + 2.2) + 0.014 * sin(x * 19 + 1) + 0.003 * sin(x * 71)
        }, ink("#302f5c"), to: ground, end: ink("#4d6488"))
        haze(0.24, 0.18, ink("#a8738f", .sky).withAlphaComponent(0.5), end: ink("#c4d6e2", .sky).withAlphaComponent(0.4), solid: true)
        let slope: (CGFloat) -> CGFloat = { x in
            0.29 + 0.1 * Self.smooth(0.52, 0.9, x) + 0.006 * sin(x * 23) + 0.002 * sin(x * 90)
        }
        let trees = CGMutablePath()
        for (x, size) in [(0.888, 0.062), (0.905, 0.088), (0.921, 0.07), (0.958, 0.052), (0.972, 0.075), (0.742, 0.045), (0.754, 0.06)] as [(CGFloat, CGFloat)] {
            trees.addPath(pine(at(x, slope(x) - 0.006), size * h))
        }
        addShape(trees, ink("#1b1a3c"), to: ground, end: ink("#203351"))
        addShape(land(bounds.size, from: -0.01, to: 1.01, base: 0, height: slope), ink("#211f45"), to: ground, end: ink("#2b4063"))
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
                    // Puntas de distinto largo y separación; más cuanto mayor es la cumbre.
                    let teeth = 5 + Int(depth / h / 0.03)
                    let hem = (1..<teeth).map { k -> CGPoint in
                        let t = (CGFloat(k) + (Self.scatter(i * 9 + k, 3) - 0.5) * 0.7) / CGFloat(teeth)
                        let drop = k % 2 == 0 ? -0.12 * Self.scatter(i * 9 + k, 4) : 0.12 + 0.6 * Self.scatter(i * 9 + k, 2)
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
        addShape(caps, ink("#a592bd"), to: ground, end: NSColor(hex: "#ffffff"))
        addShape(shades, ink("#1f2150").withAlphaComponent(0.4), to: ground, end: ink("#3d5a92").withAlphaComponent(0.42))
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
        let wall = ink("#15142f"), litWall = NSColor(hex: "#8a5444"), shadeWall = NSColor(hex: "#5e382f"), snow = NSColor(hex: "#f1f4f9")
        addShape(quad(0.42, 0.9, 0.7, 1.72), wall, to: hut, end: NSColor(hex: "#4a3a44"))      // chimenea
        addShape(quad(0.38, 1.68, 0.74, 1.8), ink("#454079"), to: hut, end: snow)
        // Frente bajo el alero y costado en sombra.
        addShape(shape([(-1.05, -0.35), (0.35, -0.35), (0.35, 0.72), (-1.05, 0.72)]), wall, to: hut, end: litWall)
        addShape(shape([(0.35, -0.35), (1.1, -0.35), (1.1, 0.66), (0.72, 1.3), (0.35, 0.72)]), ink("#0f0e26"), to: hut, end: shadeWall)
        // Techo con nieve: la cara de adelante y el filo del costado.
        addShape(shape([(-1.25, 0.6), (0.3, 0.6), (0.76, 1.42), (-0.8, 1.42)]), ink("#454079"), to: hut, end: snow)
        addShape(shape([(0.3, 0.6), (0.44, 0.6), (0.79, 1.24), (1.12, 0.6), (1.26, 0.6), (0.82, 1.42), (0.76, 1.42)]), ink("#35316a"), to: hut, end: NSColor(hex: "#c3cde0"))
        addShape(quad(-0.12, -0.35, 0.16, 0.36), NSColor(hex: "#0c0b20"), to: hut, end: NSColor(hex: "#3a2530")) // puerta
        let panes = CGMutablePath()
        for x in [-0.82, -0.56] as [CGFloat] { panes.addRect(CGRect(x: x * u, y: 0.06 * u, width: 0.22 * u, height: 0.34 * u)) }
        addShape(panes, NSColor(hex: "#241d33"), to: hut)
        let lights = addShape(panes, NSColor(hex: "#ffd488"), to: hut) // se apagan al llegar el sol
        move(lights, "opacity", knots: [0.35, 0.65]) { max(0, min(1, (0.65 - $0) / 0.3)) }
        let r = u * 2.6, light = CAGradientLayer()
        light.type = .radial
        light.frame = CGRect(x: -0.58 * u - r, y: 0.23 * u - r, width: r * 2, height: r * 2)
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
        cloud(0.13, 0.86, 0.23, drift: 0.05)
        cloud(0.72, 0.8, 0.17, drift: 0.035, flipped: true)
        cloud(0.46, 0.665, 0.085, drift: 0.02)
        cloud(0.9, 0.655, 0.07, drift: 0.015, flipped: true)

        let z = Self.horizon
        // Volcán nevado y su reflejo.
        let cone: (CGFloat) -> CGFloat = { x in
            let t = abs(x - 0.27) / 0.27
            return z + 0.27 * pow(max(0, 1 - max(t, 0.055)), 1.75)
        }
        addShape(land(bounds.size, from: 0, to: 0.54, base: z, height: cone), p.farRidge, to: ground)
        let x0: CGFloat = 0.2, x1: CGFloat = 0.34
        let top = (0...60).map { k in x0 + (x1 - x0) * CGFloat(k) / 60 }.map { at($0, cone($0)) }
        // La nieve baja en lenguas de distinto largo, más largas hacia el centro.
        let hem = (1..<15).reversed().map { k -> CGPoint in
            let x = x0 + (x1 - x0) * (CGFloat(k) + (Self.scatter(k, 4) - 0.5) * 0.8) / 15
            let middle = Self.smooth(0, 0.7, 1 - abs(x - 0.27) / 0.07)
            return at(x, min(cone(x) - 0.004, z + 0.175 - (k % 2 == 0 ? -0.012 : 0.012 + 0.05 * Self.scatter(k, 5)) * (0.4 + 0.6 * middle) + 0.03 * middle))
        }
        addShape(polygon(top + hem), NSColor(hex: "#f7fbfd"), to: ground)
        let slope = (0...30).map { k in 0.284 + 0.256 * CGFloat(k) / 30 }.map { at($0, cone($0)) }
        addShape(polygon(slope + [at(0.36, z), at(0.325, z + 0.06), at(0.33, z + 0.1), at(0.298, z + 0.15), at(0.302, z + 0.19)]),
                 ink("#2f5f8f", .sky).withAlphaComponent(0.24), to: ground)

        // La otra orilla, con bosque.
        let farShore: (CGFloat) -> CGFloat = { x in z + 0.035 + 0.02 * sin(x * 8 + 0.7) + 0.008 * sin(x * 21) }
        addShape(land(bounds.size, from: -0.01, to: 1.01, base: z, height: farShore), ink("#6fa79c"), to: ground)
        addShape(land(bounds.size, from: 0.5, to: 1.01, base: z) { x in
            // Bosque: el filo cambia sin repetirse.
            z + Self.smooth(0.5, 0.95, x) * (0.085 + 0.012 * sin(x * 17)) + Self.smooth(0.52, 0.64, x) * (0.0022 * sin(x * 263) + 0.0018 * sin(x * 411 + 1) + 0.002 * sin(x * 97))
        }, ink("#3f8379"), to: ground)

        addGradient(CGRect(x: 0, y: 0, width: w, height: h * z),
                    ["#8cc7dc", "#3f93bb", "#1d6288", "#0f4058"].map { ink($0, .sky) } + [p.nearRidge], to: ground)
        // Reflejos: el volcán y la orilla, más tenues hacia abajo.
        let mirror = CGMutablePath()
        for k in 0..<11 { // el volcán al revés, roto en franjas que se separan hacia abajo
            let t = CGFloat(k) / 11, half = 0.115 * pow(1 - t, 1.4) + 0.016, y = z - 0.008 - 0.1 * pow(t, 1.15), thick = h * (0.0062 - 0.0028 * t)
            let x = 0.27 - half + (Self.scatter(k, 12) - 0.5) * 0.012
            mirror.addRoundedRect(in: CGRect(x: x * w, y: y * h, width: half * 2 * w, height: thick), cornerWidth: thick / 2, cornerHeight: thick / 2)
        }
        addShape(mirror, NSColor.white.withAlphaComponent(0.17), to: ground)
        addGradient(CGRect(x: 0, y: h * (z - 0.045), width: w, height: h * 0.045),
                    [ink("#3f8379").withAlphaComponent(0.5), ink("#3f8379").withAlphaComponent(0)], to: ground)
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
        let point: (CGFloat) -> CGFloat = { x in 0.294 + Self.smooth(0.815, 0.975, x) * (0.082 + 0.004 * sin(x * 60)) }
        let trees = CGMutablePath()
        for (x, size) in [(0.905, 0.085), (0.93, 0.125), (0.953, 0.1), (0.977, 0.15), (1.0, 0.12)] as [(CGFloat, CGFloat)] {
            trees.addPath(pine(at(x, point(x) - 0.006), size * h))
        }
        addShape(trees, ink("#123f42"), to: ground)
        addShape(polygon([at(0.83, 0.294), at(1.01, 0.294), at(1.01, 0.256), at(0.93, 0.266), at(0.88, 0.282)]), ink("#0e3a44").withAlphaComponent(0.45), to: ground)
        addShape(land(bounds.size, from: 0.815, to: 1.01, base: 0.294, height: point), ink("#17504f"), to: ground)
        foreground(p.nearRidge)
    }

    /// Nube de base plana, con la panza en sombra. `x`, `y`: esquina de abajo; `size`: ancho, en fracciones de la pantalla.
    private func cloud(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, drift: CGFloat, flipped: Bool = false) {
        let s = size * w, c = CALayer()
        far.addSublayer(c)
        func puffs(_ parts: [(CGFloat, CGFloat)], base: CGFloat, thick: CGFloat, from x0: CGFloat, to x1: CGFloat) -> CGPath {
            let path = CGMutablePath()
            path.addRoundedRect(in: CGRect(x: x0 * s, y: base * s, width: (x1 - x0) * s, height: thick * s), cornerWidth: thick * s / 2, cornerHeight: thick * s / 2)
            for (cx, r) in parts { // medio círculo apoyado en la base
                let center = CGPoint(x: (flipped ? 1 - cx : cx) * s, y: (base + thick / 2) * s)
                path.move(to: CGPoint(x: center.x + r * s, y: center.y))
                path.addArc(center: center, radius: r * s, startAngle: 0, endAngle: .pi, clockwise: false)
                path.closeSubpath()
            }
            return path
        }
        let white = NSColor.white
        addShape(puffs([(0.22, 0.07), (0.36, 0.13), (0.53, 0.175), (0.7, 0.12), (0.83, 0.065)], base: 0, thick: 0.05, from: 0, to: 1), white.withAlphaComponent(0.92), to: c)
        addShape(puffs([(0.3, 0.05), (0.47, 0.085), (0.65, 0.055)], base: 0, thick: 0.05, from: 0, to: 1), ink("#b9d9ec", .sky).withAlphaComponent(0.6), to: c)
        let low = flipped ? (0.52, 1.12) : (-0.12, 0.48) as (CGFloat, CGFloat)
        addShape(puffs([], base: -0.055, thick: 0.026, from: low.0, to: low.1), white.withAlphaComponent(0.6), to: c)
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
        addShape(sail(CGPoint(x: -0.012, y: 0.18), CGPoint(x: -0.012, y: 1), CGPoint(x: -0.4, y: 0.2), CGPoint(x: -0.34, y: 0.55)), NSColor(hex: "#ffffff"), to: boat)
        addShape(sail(CGPoint(x: 0.03, y: 0.17), CGPoint(x: 0.02, y: 0.88), CGPoint(x: 0.36, y: 0.17), CGPoint(x: 0.25, y: 0.42)), NSColor(hex: "#f2b45c"), to: boat)
        // Costuras de la vela mayor.
        let seams = CGMutablePath()
        for (y, x) in [(0.4, -0.33), (0.62, -0.235)] as [(CGFloat, CGFloat)] { seams.addRect(CGRect(x: x * u, y: y * u, width: (-0.012 - x) * u, height: 0.012 * u)) }
        addShape(seams, NSColor(hex: "#9fc0d2").withAlphaComponent(0.6), to: boat)
        let hull = CGMutablePath()
        hull.move(to: CGPoint(x: -0.4 * u, y: 0.11 * u))
        hull.addLine(to: CGPoint(x: 0.44 * u, y: 0.12 * u))
        hull.addQuadCurve(to: CGPoint(x: 0.24 * u, y: -0.04 * u), control: CGPoint(x: 0.36 * u, y: 0))
        hull.addLine(to: CGPoint(x: -0.32 * u, y: -0.04 * u))
        hull.closeSubpath()
        addShape(hull, NSColor(hex: "#16384a"), to: boat)
        addShape(shape([(-0.385, 0.075), (0.425, 0.085), (0.405, 0.055), (-0.37, 0.045)]), NSColor(hex: "#f7fbfd"), to: boat)
        // Se aleja: más pequeño y más cerca del horizonte.
        move(boat, "position") { [w, h] in NSValue(point: CGPoint(x: w * (0.6 + 0.17 * $0), y: h * (0.335 + 0.092 * $0))) }
        move(boat, "transform") { NSValue(caTransform3D: CATransform3DMakeScale(1 - 0.68 * $0, 1 - 0.68 * $0, 1)) }
    }

    // MARK: - Desierto

    /// Noche: sale la luna, aparecen las estrellas y el observatorio abre su cúpula y enciende el láser.
    func buildDesert() {
        let p = palette
        paint(sky, ["#101638", "#2a2a62", "#6b4a7e", "#d0826f"].map { ink($0, .sky) }, end: [p.zenith, p.sky, p.low, p.glow])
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
        let volcano: (CGFloat) -> CGFloat = { x in cone(x, 0.2, 0.24, 0.215, 0.04) }
        let range: (CGFloat) -> CGFloat = { x in
            0.425 + max(volcano(x), cone(x, 0.385, 0.16, 0.1, 0.09), cone(x, 0.98, 0.2, 0.07, 0.1)) + 0.0025 * sin(x * 60)
        }
        addShape(land(size, from: -0.01, to: 1.01, base: base, height: range), ink("#5e4574"), to: ground, end: p.farRidge)
        // Laderas que reciben la luz de la luna.
        let lit = CGMutablePath()
        for (peak, foot, edge) in [(0.206, 0.326, [(0.262, 0.425), (0.232, 0.46), (0.241, 0.5), (0.217, 0.56), (0.221, 0.595)]),
                                   (0.396, 0.5, [(0.436, 0.425), (0.408, 0.45), (0.414, 0.475)])] as [(CGFloat, CGFloat, [(CGFloat, CGFloat)])] {
            lit.addPath(polygon((0...24).map { k in peak + (foot - peak) * CGFloat(k) / 24 }.map { at($0, range($0)) } + edge.map { at($0.0, $0.1) }))
        }
        let moonlight = addShape(lit, ink("#8d7cc4").withAlphaComponent(0.34), to: ground)
        move(moonlight, "opacity", knots: [0.15, 0.7], fps: 10) { max(0, min(1, ($0 - 0.15) / 0.55)) }
        haze(0.35, 0.14, ink("#d0826f", .sky), end: p.glow)
        let mesa: (CGFloat) -> CGFloat = { x in
            0.392 + 0.055 * Self.smooth(0.64, 0.79, x) - 0.012 * Self.smooth(0.9, 1, x) + 0.004 * sin(x * 26) * (1 - Self.smooth(0.7, 0.78, x))
        }
        buildLaser(from: at(Self.towerX, mesa(Self.towerX)))
        buildObservatory(at: at(Self.towerX, mesa(Self.towerX)))
        addShape(land(size, from: -0.01, to: 1.01, base: 0.2, height: mesa), ink("#3b2b55"), to: ground, end: ink("#221d44"))
        // Duna: una cara con luz y otra en sombra, separadas por la cresta. Delante, una loma baja.
        dune(peak: 0.91, top: 0.35, from: 0.58, to: 1.28, light: ("#4a3560", "#2c2653"), shade: ("#2f2147", "#1a163b"))
        addShape(land(size, from: -0.01, to: 1.01, base: 0) { x in 0.335 - 0.17 * Self.smooth(0.42, 0.98, x) + 0.004 * sin(x * 14) },
                 ink("#2a1d42"), to: ground, end: ink("#171435"))
        foreground(p.nearRidge)
    }

    private func dune(peak: CGFloat, top: CGFloat, from x0: CGFloat, to x1: CGFloat, light: (String, String), shade: (String, String)) {
        // Sube suave por el lado del viento y cae más rápido por el otro.
        let height: (CGFloat) -> CGFloat = { x in
            x < peak ? 0.12 + (top - 0.12) * pow(Self.smooth(x0 - 0.1, peak + 0.06, x) / Self.smooth(x0 - 0.1, peak + 0.06, peak), 0.9)
                : 0.12 + (top - 0.12) * (1 - pow((x - peak) / (x1 - peak), 0.85))
        }
        addShape(land(bounds.size, from: x0, to: x1, base: 0, height: height), ink(light.0), to: ground, end: ink(light.1))
        let side = CGMutablePath()
        side.move(to: at(peak, height(peak)))
        for k in 1...40 { let x = peak + (x1 - peak) * CGFloat(k) / 40; side.addLine(to: at(x, height(x))) }
        side.addLine(to: at(x1, 0))
        side.addLine(to: at(peak - 0.02, 0))
        side.addCurve(to: at(peak, height(peak)), control1: at(peak + 0.17, 0.17), control2: at(peak - 0.075, 0.27)) // la cresta, en S
        side.closeSubpath()
        addShape(side, ink(shade.0), to: ground, end: ink(shade.1))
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

    /// Láser con que los observatorios de Atacama crean una estrella artificial para enfocar. Es el «faro» del desierto.
    private func buildLaser(from base: CGPoint) {
        let u = h * 0.05, laser = CALayer(), amber = NSColor(hex: "#ffb765")
        laser.position = CGPoint(x: base.x - 0.24 * u, y: base.y + 1.72 * u)
        laser.transform = CATransform3DMakeRotation(0.2, 0, 0, 1)
        ground.addSublayer(laser)
        for (width, alphas) in [(h * 0.011, [0.2, 0.09, 0.03]), (h * 0.0022, [1, 0.75, 0.3])] as [(CGFloat, [CGFloat])] {
            let beam = CAGradientLayer()
            beam.frame = CGRect(x: -width / 2, y: 0, width: width, height: h * 0.6)
            beam.startPoint = CGPoint(x: 0.5, y: 0)
            beam.endPoint = CGPoint(x: 0.5, y: 1)
            beam.colors = alphas.map { amber.withAlphaComponent($0).cgColor }
            laser.addSublayer(beam)
        }
        move(laser, "opacity", knots: [0.66, 0.78]) { max(0, min(1, ($0 - 0.66) / 0.12)) }
    }

    /// Una cúpula grande, el edificio de control y otra cúpula más lejos.
    private func buildObservatory(at base: CGPoint) {
        let u = h * 0.05, site = CALayer()
        site.position = base
        ground.addSublayer(site)
        func box(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGRect { CGRect(x: x0 * u, y: y0 * u, width: (x1 - x0) * u, height: (y1 - y0) * u) }
        /// Pieza con volumen: la luna está a la izquierda, así que se oscurece hacia la derecha.
        /// La máscara es del tamaño de la pieza, así que apenas ocupa.
        func round(_ path: CGPath, lit: (String, String), shade: (String, String)) {
            let g = CAGradientLayer(), b = path.boundingBox, mask = CAShapeLayer()
            g.frame = b
            g.startPoint = CGPoint(x: 0.12, y: 0.6)
            g.endPoint = CGPoint(x: 1, y: 0.4)
            var move = CGAffineTransform(translationX: -b.minX, y: -b.minY)
            mask.path = path.copy(using: &move)
            mask.contentsScale = window?.backingScaleFactor ?? 2
            g.mask = mask
            site.addSublayer(g)
            paint(g, [ink(lit.0), ink(shade.0)], end: [ink(lit.1), ink(shade.1)])
        }
        /// Franja de la cúpula entre dos planos paralelos, vista de lado: así la abertura sigue la curva.
        /// `turn`: hacia dónde mira; `half`: medio ancho; todo en radios.
        func slit(_ c: CGPoint, _ r: CGFloat, turn: CGFloat, half: CGFloat) -> CGPath {
            let ring = sqrt(1 - half * half), path = CGMutablePath(), steps = 16
            func point(_ side: CGFloat, _ k: Int) -> CGPoint {
                let a = 0.16 + 1.42 * CGFloat(k) / CGFloat(steps) // desde cerca de la base hasta lo más alto
                return CGPoint(x: c.x + r * (side * half * cos(turn) + ring * cos(a) * sin(turn)), y: c.y + r * ring * sin(a))
            }
            path.addLines(between: (0...steps).map { point(-1, $0) } + (0...steps).reversed().map { point(1, $0) })
            path.closeSubpath()
            return path
        }
        func dome(_ x: CGFloat, _ r: CGFloat, wall: CGFloat, turn: CGFloat, open: CGFloat) {
            let c = CGPoint(x: x * u, y: wall * u), radius = r * u
            round(CGPath(rect: box(x - r * 0.93, -0.12, x + r * 0.93, wall), transform: nil), lit: ("#b98f9f", "#8f8abb"), shade: ("#5a4163", "#3a3563"))
            let half = CGMutablePath()
            half.addArc(center: c, radius: radius, startAngle: 0, endAngle: .pi, clockwise: false)
            half.closeSubpath()
            round(half, lit: ("#f0d3cf", "#dcd9f2"), shade: ("#8e6a83", "#67619a"))
            // Marco y abertura, que se ensancha durante la pausa.
            addShape(slit(c, radius * 1.005, turn: turn, half: open + 0.07), ink("#a98a9d"), to: site, end: ink("#a7a2cf"))
            let gap = addShape(slit(c, radius * 1.01, turn: turn, half: 0.02), NSColor(hex: "#0f0c22"), to: site)
            move(gap, "path", knots: [0.3, 0.66], fps: 15) { slit(c, radius * 1.01, turn: turn, half: 0.015 + (open - 0.015) * max(0, min(1, ($0 - 0.3) / 0.36))) }
            // Anillo sobre el que gira.
            addShape(CGPath(rect: box(x - r * 1.03, wall - 0.05 * r, x + r * 1.03, wall + 0.045 * r), transform: nil), ink("#6e5272"), to: site, end: ink("#4b4579"))
        }
        // La lejana, más chica y apagada.
        dome(-2.5, 0.4, wall: 0.28, turn: -0.35, open: 0.13)
        // Edificio de control, con las ventanas que se apagan para dejar el cielo oscuro.
        addShape(CGPath(rect: box(0.7, -0.12, 2.35, 0.42), transform: nil), ink("#6d4f6c"), to: site, end: ink("#443e6d"))
        addShape(CGPath(rect: box(0.7, 0.42, 2.42, 0.5), transform: nil), ink("#c9a3a9"), to: site, end: ink("#8a84b8"))
        let panes = CGMutablePath()
        for k in 0..<4 { panes.addRect(box(1.12 + 0.28 * CGFloat(k), 0.13, 1.28 + 0.28 * CGFloat(k), 0.27)) }
        addShape(panes, NSColor(hex: "#1a1533"), to: site)
        move(addShape(panes, NSColor(hex: "#ffcf8a"), to: site), "opacity", knots: [0.2, 0.5]) { max(0, min(1, (0.5 - $0) / 0.3)) }
        dome(0, 1, wall: 0.8, turn: -0.42, open: 0.17)
        addShape(CGPath(rect: box(-0.5, -0.12, -0.26, 0.34), transform: nil), NSColor(hex: "#1a1533"), to: site) // puerta
    }
}
