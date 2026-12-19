#!/usr/bin/env swift
// Genera las propuestas de icono de Descanso (capas planas, sin brillos ni sombras:
// en macOS 26+ el sistema añade el efecto «Liquid Glass»).
// Uso: swift scripts/generate-icon.swift  → icon-variants/
import AppKit
import CoreGraphics

let size: CGFloat = 1024
let outDir = URL(fileURLWithPath: "icon-variants", isDirectory: true)
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func canvas(_ draw: (CGContext) -> Void) -> CGImage {
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(ctx)
    return ctx.makeImage()!
}

func save(_ img: CGImage, _ name: String) {
    let rep = NSBitmapImageRep(cgImage: img)
    try! rep.representation(using: .png, properties: [:])!.write(to: outDir.appendingPathComponent(name))
}

// MARK: - Piezas

struct Palette { var top: UInt32; var bottom: UInt32; var mark: UInt32; var pupil: UInt32 }
let light = Palette(top: 0x1fc9a6, bottom: 0x0e7a64, mark: 0xffffff, pupil: 0x0f6e5b)
let dark = Palette(top: 0x16302b, bottom: 0x0b1714, mark: 0x3fe0bd, pupil: 0x0b1714)
let mono = Palette(top: 0x3a3a3a, bottom: 0x1c1c1c, mark: 0xffffff, pupil: 0x2a2a2a)

func background(_ p: Palette) -> CGImage {
    canvas { ctx in
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [color(p.top), color(p.bottom)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: size), end: CGPoint(x: 0, y: 0), options: [])
    }
}

/// Contorno de ojo (almendra) centrado.
func eyePath(width: CGFloat, height: CGFloat, center: CGPoint = CGPoint(x: size / 2, y: size / 2)) -> CGPath {
    let p = CGMutablePath()
    let l = CGPoint(x: center.x - width / 2, y: center.y)
    let r = CGPoint(x: center.x + width / 2, y: center.y)
    p.move(to: l)
    p.addQuadCurve(to: r, control: CGPoint(x: center.x, y: center.y + height))
    p.addQuadCurve(to: l, control: CGPoint(x: center.x, y: center.y - height))
    p.closeSubpath()
    return p
}

/// A: ojo abierto — almendra rellena con iris.
func markOpenEye(_ p: Palette) -> CGImage {
    canvas { ctx in
        ctx.addPath(eyePath(width: 700, height: 380))
        ctx.setFillColor(color(p.mark))
        ctx.fillPath()
        ctx.setFillColor(color(p.pupil))
        ctx.fillEllipse(in: CGRect(x: size / 2 - 150, y: size / 2 - 150, width: 300, height: 300))
        ctx.setFillColor(color(p.mark))
        ctx.fillEllipse(in: CGRect(x: size / 2 - 58, y: size / 2 - 58, width: 116, height: 116))
    }
}

/// B: parpadeo — ojo cerrado (arco) con pestañas.
func markBlink(_ p: Palette) -> CGImage {
    canvas { ctx in
        ctx.setStrokeColor(color(p.mark))
        ctx.setLineCap(.round)
        ctx.setLineWidth(64)
        let c = CGPoint(x: size / 2, y: size / 2 + 80)
        let arc = CGMutablePath()
        arc.move(to: CGPoint(x: c.x - 330, y: c.y))
        arc.addQuadCurve(to: CGPoint(x: c.x + 330, y: c.y), control: CGPoint(x: c.x, y: c.y - 300))
        ctx.addPath(arc)
        ctx.strokePath()
        // Pestañas: segmentos perpendiculares a la curva.
        ctx.setLineWidth(52)
        for t in [0.18, 0.39, 0.61, 0.82] as [CGFloat] {
            let x0 = c.x - 330, x2 = c.x + 330, cy = c.y - 300
            let x = (1 - t) * (1 - t) * x0 + 2 * (1 - t) * t * c.x + t * t * x2
            let y = (1 - t) * (1 - t) * c.y + 2 * (1 - t) * t * cy + t * t * c.y
            let dx = 2 * (1 - t) * (c.x - x0) + 2 * t * (x2 - c.x)
            let dy = 2 * (1 - t) * (cy - c.y) + 2 * t * (c.y - cy)
            let len = hypot(dx, dy)
            let nx = dy / len, ny = -dx / len   // normal hacia abajo
            ctx.move(to: CGPoint(x: x + nx * 40, y: y + ny * 40))
            ctx.addLine(to: CGPoint(x: x + nx * 150, y: y + ny * 150))
            ctx.strokePath()
        }
    }
}

/// C: mirar lejos — ojo con un horizonte de montañas dentro del iris.
func markHorizonEye(_ p: Palette) -> CGImage {
    canvas { ctx in
        let eye = eyePath(width: 720, height: 400)
        ctx.addPath(eye)
        ctx.setFillColor(color(p.mark))
        ctx.fillPath()
        let iris = CGRect(x: size / 2 - 175, y: size / 2 - 175, width: 350, height: 350)
        ctx.saveGState()
        ctx.addEllipse(in: iris)
        ctx.clip()
        ctx.setFillColor(color(p.pupil))
        ctx.fill(iris)
        // Montañas (lejos) y sol.
        ctx.setFillColor(color(p.mark, 0.92))
        let m = CGMutablePath()
        m.move(to: CGPoint(x: iris.minX, y: iris.minY))
        m.addLine(to: CGPoint(x: iris.minX, y: size / 2 - 40))
        m.addLine(to: CGPoint(x: size / 2 - 70, y: size / 2 + 60))
        m.addLine(to: CGPoint(x: size / 2 + 10, y: size / 2 - 10))
        m.addLine(to: CGPoint(x: size / 2 + 90, y: size / 2 + 40))
        m.addLine(to: CGPoint(x: iris.maxX, y: size / 2 - 50))
        m.addLine(to: CGPoint(x: iris.maxX, y: iris.minY))
        m.closeSubpath()
        ctx.addPath(m)
        ctx.fillPath()
        ctx.fillEllipse(in: CGRect(x: size / 2 + 40, y: size / 2 + 80, width: 70, height: 70))
        ctx.restoreGState()
    }
}

/// Vista previa con la máscara redondeada de macOS (solo para mirar; el icono real no lleva esquinas).
func preview(_ bg: CGImage, _ mark: CGImage) -> CGImage {
    canvas { ctx in
        let inset: CGFloat = 100
        let rect = CGRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil))
        ctx.clip()
        ctx.draw(bg, in: rect)
        ctx.draw(mark, in: rect)
    }
}

// Capas sueltas en blanco para Icon Composer (el color lo pone icon.json).
let layerDir = URL(fileURLWithPath: "Resources/icon-layers", isDirectory: true)
try? FileManager.default.createDirectory(at: layerDir, withIntermediateDirectories: true)
func saveLayer(_ img: CGImage, _ name: String) {
    try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!
        .write(to: layerDir.appendingPathComponent(name))
}
saveLayer(canvas { ctx in
    ctx.addPath(eyePath(width: 700, height: 380)); ctx.setFillColor(.white); ctx.fillPath()
}, "eye.png")
saveLayer(canvas { ctx in
    ctx.setFillColor(.white)
    ctx.fillEllipse(in: CGRect(x: size / 2 - 150, y: size / 2 - 150, width: 300, height: 300))
}, "iris.png")
saveLayer(canvas { ctx in
    ctx.setFillColor(.white)
    ctx.fillEllipse(in: CGRect(x: size / 2 - 58, y: size / 2 - 58, width: 116, height: 116))
}, "pupil.png")

let variants: [(String, (Palette) -> CGImage)] = [("A-ojo", markOpenEye), ("B-parpadeo", markBlink), ("C-horizonte", markHorizonEye)]
for (name, mark) in variants {
    for (mode, pal) in [("light", light), ("dark", dark), ("mono", mono)] {
        let bg = background(pal), fg = mark(pal)
        save(bg, "\(name)-\(mode)-0-fondo.png")
        save(fg, "\(name)-\(mode)-1-figura.png")
        save(preview(bg, fg), "\(name)-\(mode)-preview.png")
    }
}
print("Listo en icon-variants/")
