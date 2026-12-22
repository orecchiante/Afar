import AppKit

/// El icono de la app con los colores del paisaje elegido.
/// «Hora azul» usa el icono original (Resources/Afar.icon); los demás se dibujan aquí con la misma forma
/// que scripts/generate-icon.swift. Solo lo usan procesos ayudantes: dibujar cuesta memoria.
enum AppIcon {
    private static var usesOriginal: Bool {
        let id = Prefs.d.string(forKey: Prefs.landscape) ?? ""
        return id != Palette.customID && !Palette.presets.dropFirst().contains { $0.id == id }
    }

    /// macOS guarda el icono propio de una app en este archivo, dentro de ella.
    private static var hasCustomIcon: Bool {
        FileManager.default.fileExists(atPath: Bundle.main.bundlePath + "/Icon\r")
    }

    /// Tras instalar una versión nueva se pierde el icono de color: hay que volver a ponerlo.
    static var needsRestore: Bool { hasCustomIcon == usesOriginal }

    /// Icono del Dock mientras los ajustes están abiertos.
    static func showInDock() {
        NSApp.applicationIconImage = usesOriginal
            ? Bundle.main.url(forResource: "Afar", withExtension: "icns").flatMap(NSImage.init(contentsOf:))
            : image(.current)
    }

    /// Icono de la app en Finder, Spotlight y Aplicaciones.
    static func save() {
        if usesOriginal && !hasCustomIcon { return }
        let ok = NSWorkspace.shared.setIcon(usesOriginal ? nil : image(.current), forFile: Bundle.main.bundlePath)
        log("Icono \(usesOriginal ? "original" : "según el paisaje"): \(ok ? "guardado" : "no se pudo guardar")")
    }

    static func image(_ palette: Palette) -> NSImage {
        let image = NSImage(size: NSSize(width: 512, height: 512))
        for pixels in [16, 32, 64, 128, 256, 512, 1024] { image.addRepresentation(bitmap(palette, pixels)) }
        return image
    }

    static func bitmap(_ p: Palette, _ pixels: Int) -> NSBitmapImageRep {
        let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw(p, in: ctx, scale: CGFloat(pixels) / 1024)
        return NSBitmapImageRep(cgImage: ctx.makeImage()!)
    }

    // MARK: - Dibujo, en un lienzo de 1024

    private static let tile = continuousTile(CGRect(x: 100, y: 100, width: 824, height: 824), radius: 205)

    /// Cuadrado con las esquinas suaves de los iconos de Apple: la curva entra poco a poco.
    private static func continuousTile(_ r: CGRect, radius: CGFloat) -> CGPath {
        // Puntos de una esquina, en radios desde el vértice: (a lo largo del lado por el que llega, hacia el otro lado).
        let c: [(CGFloat, CGFloat)] = [(1.5287, 0), (1.0885, 0), (0.8684, 0), (0.6315, 0.0749), (0.3728, 0.1691),
                                       (0.1691, 0.3728), (0.0749, 0.6315), (0, 0.8684), (0, 1.0885), (0, 1.5287)]
        let path = CGMutablePath()
        // Vértice, dirección de vuelta por el lado de llegada y dirección del lado de salida.
        let corners: [(CGPoint, CGVector, CGVector)] = [
            (CGPoint(x: r.maxX, y: r.maxY), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: -1)),
            (CGPoint(x: r.maxX, y: r.minY), CGVector(dx: 0, dy: 1), CGVector(dx: -1, dy: 0)),
            (CGPoint(x: r.minX, y: r.minY), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1)),
            (CGPoint(x: r.minX, y: r.maxY), CGVector(dx: 0, dy: -1), CGVector(dx: 1, dy: 0)),
        ]
        for (i, (v, a, b)) in corners.enumerated() {
            let q = c.map { CGPoint(x: v.x + (a.dx * $0.0 + b.dx * $0.1) * radius, y: v.y + (a.dy * $0.0 + b.dy * $0.1) * radius) }
            if i == 0 { path.move(to: q[0]) } else { path.addLine(to: q[0]) }
            for k in [1, 4, 7] { path.addCurve(to: q[k + 2], control1: q[k], control2: q[k + 1]) }
        }
        path.closeSubpath()
        return path
    }

    /// Luminosidad percibida (0 = negro, 1 = blanco) y contraste entre dos colores, como en las guías de accesibilidad.
    private static func luminance(_ c: NSColor) -> CGFloat {
        let c = c.usingColorSpace(.sRGB) ?? c
        func f(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(c.redComponent) + 0.7152 * f(c.greenComponent) + 0.0722 * f(c.blueComponent)
    }
    private static func contrast(_ a: NSColor, _ b: NSColor) -> CGFloat {
        let l = [luminance(a), luminance(b)].sorted()
        return (l[1] + 0.05) / (l[0] + 0.05)
    }

    /// Colores del icono a partir del paisaje, ajustados para que el faro siempre se distinga.
    private static func colors(_ p: Palette) -> (top: NSColor, bottom: NSColor, bands: NSColor, sea: NSColor) {
        /// En pequeño los colores del paisaje se ven apagados: aquí van más vivos, sin pasar de cierta luz ni quedar negros.
        func vivid(_ c: NSColor, _ light: CGFloat, _ range: ClosedRange<CGFloat>) -> NSColor {
            let c = c.usingColorSpace(.sRGB) ?? c
            var v = NSColor(hue: c.hueComponent, saturation: min(1, c.saturationComponent * 1.25),
                            brightness: min(1, c.brightnessComponent * light), alpha: 1)
            for _ in 0..<60 where luminance(v) > range.upperBound { v = v.mixed(with: .black, 0.03) }
            for _ in 0..<60 where luminance(v) < range.lowerBound { v = v.mixed(with: p.low, 0.03) }
            return v
        }
        let top = vivid(p.sky.mixed(with: p.low, 0.35), 1.18, 0.045...0.56)
        let bottom = vivid(p.zenith.mixed(with: p.sky, 0.25), 1.15, 0.018...0.33)
        let sky = top.mixed(with: bottom, 0.5)
        var bands = p.zenith.mixed(with: p.sky, 0.2)
        if luminance(sky) < 0.08 { // de noche, franjas más claras que el cielo
            for _ in 0..<40 where contrast(bands, sky) < 2.4 || luminance(bands) < luminance(sky) { bands = bands.mixed(with: p.glow, 0.05) }
        } else {
            for _ in 0..<40 where contrast(bands, sky) < 2 { bands = bands.mixed(with: p.nearRidge, 0.08) }
        }
        return (top, bottom, bands, p.nearRidge.mixed(with: p.zenith, 0.6))
    }

    private static func draw(_ p: Palette, in ctx: CGContext, scale: CGFloat) {
        let (top, bottom, bands, sea) = colors(p)
        let small = scale <= 32 / 1024 // en pequeño: faro más grande y una sola franja
        func shadow(_ alpha: CGFloat, _ blur: CGFloat, _ dy: CGFloat) { // las sombras no siguen la escala del lienzo
            ctx.setShadow(offset: CGSize(width: 0, height: dy * scale), blur: blur * scale, color: CGColor(gray: 0, alpha: alpha))
        }
        func gradient(_ colors: [NSColor], _ from: CGPoint, _ to: CGPoint) {
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors.map(\.cgColor) as CFArray, locations: nil)!
            ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        /// Filo de luz por dentro de una pieza, como un canto de vidrio: más claro donde da la luz.
        func rim(_ path: CGPath, _ width: CGFloat, _ lights: [CGFloat], _ from: CGPoint, _ to: CGPoint, glow: CGFloat = 0) {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            if glow > 0 { ctx.setShadow(offset: .zero, blur: glow * scale, color: CGColor(gray: 1, alpha: 0.9)) }
            ctx.addPath(path)
            ctx.setLineWidth(width * 2)
            ctx.setStrokeColor(.white)
            ctx.strokePath()
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            ctx.setBlendMode(.sourceIn)
            gradient(lights.map { NSColor(white: 1, alpha: $0) }, from, to)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
        func fill(_ path: CGPath, _ color: NSColor) {
            ctx.addPath(path)
            ctx.setFillColor(color.cgColor)
            ctx.fillPath()
        }

        ctx.saveGState()
        shadow(0.3, 20, -10)
        fill(tile, bottom)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(tile)
        ctx.clip()
        gradient([top, bottom], CGPoint(x: 512, y: 924), CGPoint(x: 512, y: 200))

        // El dibujo ocupa el recuadro entero, como en el icono original.
        ctx.translateBy(x: 100, y: 100)
        ctx.scaleBy(x: 824 / 1024, y: 824 / 1024)
        let cx: CGFloat = 512
        ctx.saveGState()
        if small { // crece desde la base
            ctx.translateBy(x: cx, y: 200)
            ctx.scaleBy(x: 1.45, y: 1.08)
            ctx.translateBy(x: -cx, y: -200)
        }
        func half(_ y: CGFloat) -> CGFloat { 128 - 52 * (y - 210) / 400 }
        func slab(_ y0: CGFloat, _ y1: CGFloat) -> CGPath {
            let q = CGMutablePath()
            q.addLines(between: [CGPoint(x: cx - half(y0), y: y0), CGPoint(x: cx + half(y0), y: y0),
                                 CGPoint(x: cx + half(y1), y: y1), CGPoint(x: cx - half(y1), y: y1)])
            q.closeSubpath()
            return q
        }

        let beam = NSColor(hex: "#ffe9b0")
        for side in [-1, 1] as [CGFloat] {
            ctx.saveGState()
            ctx.addLines(between: [CGPoint(x: cx + side * 58, y: 722), CGPoint(x: cx + side * 520, y: 868),
                                   CGPoint(x: cx + side * 520, y: 588), CGPoint(x: cx + side * 58, y: 678)])
            ctx.clip()
            gradient([beam.withAlphaComponent(0.95), beam.withAlphaComponent(0.12)],
                     CGPoint(x: cx + side * 58, y: 0), CGPoint(x: cx + side * 512, y: 0))
            ctx.restoreGState()
        }

        // Faro: una sola sombra para todo el conjunto.
        let roof = CGMutablePath()
        roof.move(to: CGPoint(x: cx - 92, y: 762))
        roof.addQuadCurve(to: CGPoint(x: cx + 92, y: 762), control: CGPoint(x: cx, y: 920))
        roof.closeSubpath()
        let balcony = CGPath(roundedRect: CGRect(x: cx - 118, y: 604, width: 236, height: 34), cornerWidth: 12, cornerHeight: 12, transform: nil)
        let lantern = CGPath(rect: CGRect(x: cx - 58, y: 634, width: 116, height: 130), transform: nil)
        let stripes = small ? [slab(350, 500)] : [slab(300, 390), slab(480, 560)]
        ctx.saveGState()
        shadow(0.35, 24, -8)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        fill(slab(200, 610), .white)
        fill(lantern, NSColor(hex: "#ffd978"))
        for piece in stripes + [balcony, roof] { fill(piece, bands) }
        ctx.endTransparencyLayer()
        ctx.restoreGState()
        if !small {
            for piece in stripes + [balcony, roof] {
                let b = piece.boundingBox
                rim(piece, 7, [0.5, 0.12, 0.3], CGPoint(x: b.minX, y: b.maxY), CGPoint(x: b.maxX, y: b.minY))
            }
            rim(lantern, 9, [0.75, 0.35, 0.6], CGPoint(x: cx - 58, y: 764), CGPoint(x: cx + 58, y: 634))
        }
        ctx.restoreGState()

        let wave = CGMutablePath()
        wave.move(to: CGPoint(x: -40, y: -40))
        wave.addLine(to: CGPoint(x: -40, y: 226))
        wave.addLine(to: CGPoint(x: 0, y: 236))
        wave.addCurve(to: CGPoint(x: 1024, y: 236), control1: CGPoint(x: 340, y: 320), control2: CGPoint(x: 684, y: 150))
        wave.addLine(to: CGPoint(x: 1064, y: 246))
        wave.addLine(to: CGPoint(x: 1064, y: -40))
        wave.closeSubpath()
        ctx.saveGState()
        shadow(0.3, 24, 6)
        fill(wave, sea)
        ctx.restoreGState()
        rim(wave, 8, [0.5, 0.2, 0.4], CGPoint(x: 0, y: 0), CGPoint(x: 1024, y: 0))
        ctx.restoreGState()

        // Canto de vidrio del recuadro: la luz entra por arriba a la izquierda y sale por la esquina opuesta.
        rim(tile, 7, [0.75, 0.25, 0.2, 0.5], CGPoint(x: 160, y: 924), CGPoint(x: 864, y: 100), glow: 16)
    }
}
