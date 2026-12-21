#!/usr/bin/env swift
// Dibuja las capas del icono de Afar: un faro sobre el mar. Son figuras planas en blanco;
// el color y el efecto «Liquid Glass» los pone Resources/Afar.icon/icon.json.
// Uso: swift scripts/generate-icon.swift
import AppKit

let S: CGFloat = 1024, cx = S / 2
let out = URL(fileURLWithPath: "Resources/Afar.icon/Assets", isDirectory: true)

func layer(_ name: String, _ draw: (CGContext) -> Void) {
    let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(.white)
    draw(ctx)
    try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
        .write(to: out.appendingPathComponent(name + ".png"))
}

/// Medio ancho de la torre a la altura `y`: más angosta arriba.
func half(_ y: CGFloat) -> CGFloat { 128 - 52 * (y - 210) / 400 }

func slab(_ ctx: CGContext, _ y0: CGFloat, _ y1: CGFloat) {
    ctx.addLines(between: [CGPoint(x: cx - half(y0), y: y0), CGPoint(x: cx + half(y0), y: y0),
                           CGPoint(x: cx + half(y1), y: y1), CGPoint(x: cx - half(y1), y: y1)])
    ctx.fillPath()
}

layer("torre") { slab($0, 200, 610) }
layer("franjas") { ctx in
    slab(ctx, 300, 390)
    slab(ctx, 480, 560)
    ctx.addPath(CGPath(roundedRect: CGRect(x: cx - 118, y: 604, width: 236, height: 34), cornerWidth: 12, cornerHeight: 12, transform: nil))
    ctx.fillPath()
    // Techo de la linterna.
    ctx.move(to: CGPoint(x: cx - 92, y: 762))
    ctx.addQuadCurve(to: CGPoint(x: cx + 92, y: 762), control: CGPoint(x: cx, y: 920))
    ctx.closePath()
    ctx.fillPath()
}
layer("luz") { $0.fill(CGRect(x: cx - 58, y: 638, width: 116, height: 124)) }
layer("haces") { ctx in
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                       colors: [CGColor(gray: 1, alpha: 0.95), CGColor(gray: 1, alpha: 0.12)] as CFArray, locations: [0, 1])!
    for side in [-1, 1] as [CGFloat] {
        ctx.saveGState()
        ctx.addLines(between: [CGPoint(x: cx + side * 58, y: 722), CGPoint(x: cx + side * 520, y: 868),
                               CGPoint(x: cx + side * 520, y: 588), CGPoint(x: cx + side * 58, y: 678)])
        ctx.clip()
        ctx.drawLinearGradient(g, start: CGPoint(x: cx + side * 58, y: 0), end: CGPoint(x: cx + side * 512, y: 0), options: [])
        ctx.restoreGState()
    }
}
layer("mar") { ctx in
    ctx.move(to: CGPoint(x: 0, y: 0))
    ctx.addLine(to: CGPoint(x: 0, y: 236))
    ctx.addCurve(to: CGPoint(x: S, y: 236), control1: CGPoint(x: 340, y: 320), control2: CGPoint(x: 684, y: 150))
    ctx.addLine(to: CGPoint(x: S, y: 0))
    ctx.closePath()
    ctx.fillPath()
}
print("Capas en \(out.path)")
