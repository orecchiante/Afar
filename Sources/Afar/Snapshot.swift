import AppKit

/// Solo para desarrollo: guarda la pantalla de pausa como imagen, sin mostrarla.
/// Uso: Afar --snapshot <archivo.png> <paisaje> <progreso 0–1> [ancho alto] [--long 1]
/// Con `escenarios`, guarda los cuatro lugares juntos, sin texto.
/// Con `icono` y un paisaje, guarda el icono de la app con esos colores.
/// Con `sonido` y el nombre de uno del Mac, guarda cómo suena (y con `final`, al terminar) como WAV.
/// Con `barra` en lugar del paisaje, dibuja el icono de la barra de menús ampliado.
func renderSnapshot(_ args: [String]) {
    if args.count >= 2, args[1] == "barra" {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 360, pixelsHigh: 360, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        AppDelegate.menuBarIcon().draw(in: NSRect(x: 0, y: 0, width: 360, height: 360))
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[0]))
        exit(0)
    }
    if args.count >= 3, args[1] == "sonido" {
        guard let url = Sounds.url(for: "mac:" + args[2], .start), url.pathExtension == "aiff",
              let data = Sounds.louder(url, twice: args.last == "final") else { print("No se pudo leer"); exit(1) }
        try? data.write(to: URL(fileURLWithPath: args[0]))
        exit(0)
    }
    if args.count >= 3, args[1] == "icono" {
        let palette = args[2].hasPrefix("#") ? Palette(base: NSColor(hex: args[2])) : .named(args[2])
        try? AppIcon.bitmap(palette, args.count > 3 ? Int(args[3]) ?? 1024 : 1024)
            .representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[0]))
        exit(0)
    }
    if args.count >= 2, args[1] == "escenarios" {
        let size = NSSize(width: 720, height: 450), gap: CGFloat = 16
        let sheet = NSView(frame: NSRect(x: 0, y: 0, width: size.width * 2 + gap, height: size.height * 2 + gap))
        sheet.wantsLayer = true
        for (i, palette) in [Palette.mountains.palette, Palette.lake.palette, Palette.coasts[0].palette, Palette.desert.palette].enumerated() {
            let v = LandscapeView(palette: palette)
            v.frame = NSRect(origin: NSPoint(x: CGFloat(i % 2) * (size.width + gap), y: i < 2 ? size.height + gap : 0), size: size)
            v.layer?.cornerRadius = 14
            sheet.addSubview(v)
            v.setProgress(v.bestMoment)
        }
        save(sheet, to: args[0])
    }
    guard args.count >= 3, let progress = Double(args[2]) else { print("Faltan datos"); exit(2) }
    let size = args.count >= 5 ? NSSize(width: Double(args[3]) ?? 1512, height: Double(args[4]) ?? 982) : NSSize(width: 1512, height: 982)
    let palette = args[1].hasPrefix("#") ? Palette(base: NSColor(hex: args[1])) : .named(args[1])
    let isLong = Helper.value(after: Helper.longArg) == "1"
    let view = BreakContentView(BreakContent(title: isLong ? L("Levántate un momento") : Prefs.d.string(forKey: Prefs.breakTitle) ?? "",
                                             message: isLong ? L("Estira las piernas, toma agua y mira a lo lejos") : Prefs.d.string(forKey: Prefs.breakMessage) ?? "",
                                             palette: palette, postponeLabel: L("Posponer %@", describeDuration(180)),
                                             canPostpone: !isLong, canFinish: isLong, total: isLong ? 300 : 20), width: size.width)
    view.frame.size = size
    view.update(remaining: (isLong ? 300 : 20) * (1 - progress))
    view.layoutSubtreeIfNeeded()
    view.landscape.setProgress(progress)
    save(view, to: args[0])
}

/// Dibuja una vista fuera de la pantalla, la guarda como PNG y termina.
private func save(_ view: NSView, to path: String) -> Never {
    let size = view.frame.size
    let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -9000, y: -9000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = view
    window.orderFrontRegardless() // fuera de la pantalla: sin esto no se crean las capas
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    view.layer!.render(in: ctx)
    let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
    do { try png.write(to: URL(fileURLWithPath: path)) } catch { print(error); exit(1) }
    exit(0)
}
