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

    private static func draw(_ p: Palette, in ctx: CGContext, scale: CGFloat) {
        // Margen y esquinas de los iconos de macOS.
        let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
        func shadow(_ alpha: CGFloat, _ blur: CGFloat, _ dy: CGFloat) { // las sombras no siguen la escala del lienzo
            ctx.setShadow(offset: CGSize(width: 0, height: dy * scale), blur: blur * scale, color: CGColor(gray: 0, alpha: alpha))
        }
        func gradient(_ colors: [NSColor], _ from: CGPoint, _ to: CGPoint) {
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors.map(\.cgColor) as CFArray, locations: nil)!
            ctx.drawLinearGradient(g, start: from, end: to, options: [])
        }
        /// En pequeño los colores del paisaje se ven apagados: aquí van más vivos.
        func vivid(_ c: NSColor, _ light: CGFloat) -> NSColor {
            let c = c.usingColorSpace(.sRGB) ?? c
            return NSColor(hue: c.hueComponent, saturation: min(1, c.saturationComponent * 1.25),
                           brightness: min(1, c.brightnessComponent * light), alpha: 1)
        }
        let top = vivid(p.sky.mixed(with: p.low, 0.35), 1.18), bottom = vivid(p.zenith.mixed(with: p.sky, 0.25), 1.15)

        ctx.saveGState()
        shadow(0.3, 20, -10)
        ctx.addPath(tile)
        ctx.setFillColor(bottom.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(tile)
        ctx.clip()
        gradient([top, bottom], CGPoint(x: 512, y: 924), CGPoint(x: 512, y: 100))

        // El dibujo ocupa el recuadro entero, como en el icono original.
        ctx.translateBy(x: 100, y: 100)
        ctx.scaleBy(x: 824 / 1024, y: 824 / 1024)
        let cx: CGFloat = 512
        func half(_ y: CGFloat) -> CGFloat { 128 - 52 * (y - 210) / 400 }
        func slab(_ y0: CGFloat, _ y1: CGFloat, _ color: NSColor) {
            ctx.addLines(between: [CGPoint(x: cx - half(y0), y: y0), CGPoint(x: cx + half(y0), y: y0),
                                   CGPoint(x: cx + half(y1), y: y1), CGPoint(x: cx - half(y1), y: y1)])
            ctx.setFillColor(color.cgColor)
            ctx.fillPath()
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
        let bands = p.zenith.mixed(with: p.sky, 0.2)
        ctx.saveGState()
        shadow(0.35, 24, -8)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        slab(200, 610, .white)
        slab(300, 390, bands)
        slab(480, 560, bands)
        ctx.setFillColor(NSColor(hex: "#ffd978").cgColor)
        ctx.fill(CGRect(x: cx - 58, y: 634, width: 116, height: 130))
        ctx.setFillColor(bands.cgColor)
        ctx.addPath(CGPath(roundedRect: CGRect(x: cx - 118, y: 604, width: 236, height: 34), cornerWidth: 12, cornerHeight: 12, transform: nil))
        ctx.move(to: CGPoint(x: cx - 92, y: 762))
        ctx.addQuadCurve(to: CGPoint(x: cx + 92, y: 762), control: CGPoint(x: cx, y: 920))
        ctx.closePath()
        ctx.fillPath()
        ctx.endTransparencyLayer()
        ctx.restoreGState()

        ctx.saveGState()
        shadow(0.3, 24, 6)
        ctx.move(to: .zero)
        ctx.addLine(to: CGPoint(x: 0, y: 236))
        ctx.addCurve(to: CGPoint(x: 1024, y: 236), control1: CGPoint(x: 340, y: 320), control2: CGPoint(x: 684, y: 150))
        ctx.addLine(to: CGPoint(x: 1024, y: 0))
        ctx.closePath()
        ctx.setFillColor(p.nearRidge.mixed(with: p.zenith, 0.6).cgColor)
        ctx.fillPath()
        ctx.restoreGState()
        ctx.move(to: CGPoint(x: 0, y: 233))
        ctx.addCurve(to: CGPoint(x: 1024, y: 233), control1: CGPoint(x: 340, y: 317), control2: CGPoint(x: 684, y: 147))
        ctx.setLineWidth(7)
        ctx.setStrokeColor(p.low.withAlphaComponent(0.4).cgColor)
        ctx.strokePath()
        ctx.restoreGState()

        // Filo de luz del borde.
        ctx.saveGState()
        ctx.addPath(tile)
        ctx.clip()
        ctx.addPath(tile)
        ctx.setLineWidth(10)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.28))
        ctx.strokePath()
        ctx.restoreGState()
    }
}
