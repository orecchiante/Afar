import AppKit
import AfarCore

/// Aviso pequeño, arriba al centro de cada pantalla, unos segundos antes de la pausa. No quita el teclado.
/// Se va llenando con el color del paisaje: lleno = empieza la pausa.
/// Es una ayudante aparte (`--warn`), que se cierra al llegar la hora: código 10 = se eligió posponer.
final class WarningHelperDelegate: NSObject, NSApplicationDelegate {
    private var panels: [NSPanel] = []
    private var labels: [NSTextField] = []
    private var buttons: [NSButton] = []
    private var backs: [WarningBackground] = []
    /// Cuánto dura el aviso completo, en segundos. Lo usa también el proceso principal para saber cuándo abrirlo.
    static let duration: TimeInterval = 10
    private static let height: CGFloat = 44, side: CGFloat = 18, buttonInset: CGFloat = 8
    private var timer: Timer?
    private var parentWatcher: DispatchSourceProcess?
    private let date = Date(timeIntervalSince1970: TimeInterval(Helper.value(after: Helper.atArg) ?? "") ?? 0)
    private let canPostpone = Helper.value(after: Helper.canPostponeArg) == "1"
    /// La pausa estaba esperando a que terminara una llamada o la pantalla compartida.
    private let isPending = Helper.value(after: Helper.pendingArg) == "1"

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        for screen in NSScreen.screens { panels.append(makePanel(on: screen)) }
        update()
        panels.forEach { $0.orderFrontRegardless() }
        backs.forEach { $0.fill(until: date, total: Self.duration) }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            panels.forEach { $0.animator().alphaValue = 1 }
        }
        let seconds = max(1, secondsLeft)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: "La pausa\(isPending ? " pendiente" : "") empieza en \(seconds) \(seconds == 1 ? "segundo" : "segundos")",
            .priority: NSAccessibilityPriorityLevel.medium.rawValue])

        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.update() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if Prefs.d.bool(forKey: Prefs.debugHooks) { installDebugHooks() }
        // Si la app principal se cierra, el aviso también.
        let src = DispatchSource.makeProcessSource(identifier: getppid(), eventMask: .exit, queue: .main)
        src.setEventHandler { exit(0) }
        src.resume()
        parentWatcher = src
    }

    private func makePanel(on screen: NSScreen) -> NSPanel {
        let label = NSTextField(labelWithString: "")
        label.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        // Ancho fijo, para que nada se mueva al cambiar el número. Con una cifra sobran unos puntos a cada
        // lado del texto; los márgenes de alrededor ya los descuentan.
        label.alignment = .center
        let widest = [text(10), text(0)].map { string -> CGFloat in
            label.stringValue = string
            return label.intrinsicContentSize.width
        }.max() ?? 0
        label.widthAnchor.constraint(equalToConstant: widest.rounded(.up)).isActive = true
        labels.append(label)

        let row = NSStackView(views: [NSImageView(image: AppDelegate.menuBarIcon()), label])
        row.spacing = 5
        if canPostpone {
            let duration = describeDuration(Prefs.breakSettings.postponeSeconds)
            let button = PillButton(title: "Posponer", target: self, action: #selector(postpone))
            button.isBordered = false
            button.font = .systemFont(ofSize: 13, weight: .medium)
            button.heightAnchor.constraint(equalToConstant: Self.height - Self.buttonInset * 2).isActive = true
            button.toolTip = "Posponer \(duration)"
            button.setAccessibilityLabel("Posponer \(duration)")
            row.addArrangedSubview(button)
            row.setCustomSpacing(10, after: label)
            buttons.append(button)
        }
        row.translatesAutoresizingMaskIntoConstraints = false
        let back = WarningBackground()
        backs.append(back)
        back.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: back.leadingAnchor, constant: Self.side),
            row.centerYAnchor.constraint(equalTo: back.centerYAnchor),
        ])

        let size = NSSize(width: row.fittingSize.width + Self.side + (canPostpone ? Self.buttonInset : Self.side - 4), height: Self.height)
        let area = screen.visibleFrame
        let p = NSPanel(contentRect: NSRect(x: (area.midX - size.width / 2).rounded(), y: area.maxY - size.height - 12,
                                            width: size.width, height: size.height),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.ignoresMouseEvents = !canPostpone // sin botón, los clics siguen de largo
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = back
        p.alphaValue = 0
        return p
    }

    private var secondsLeft: Int { Int(date.timeIntervalSinceNow.rounded(.up)) }

    private func text(_ left: Int) -> String {
        left > 0 ? "\(isPending ? "Pausa pendiente" : "Pausa") en \(left) s" : "Empieza ya"
    }

    private func update() {
        let left = secondsLeft
        if left < 0 { exit(Helper.exitEnded) } // la pausa ya lo tapó
        if left == 0 { buttons.forEach { $0.isEnabled = false } } // ya empieza: ahí se pospone desde la pausa
        let new = text(left)
        for label in labels where label.stringValue != new { label.stringValue = new }
    }

    @objc private func postpone() { exit(Helper.exitPostponed) }

    /// Solo para pruebas: un clic de verdad en el botón, sin mover el ratón.
    private func installDebugHooks() {
        DistributedNotificationCenter.default().addObserver(forName: Helper.debugNotification, object: nil, queue: .main) { [weak self] note in
            guard (note.object as? String) == "warnPostpone", let button = self?.buttons.first, let window = button.window else { return }
            let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
            func event(_ type: NSEvent.EventType) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            NSApp.postEvent(event(.leftMouseUp), atStart: false)
            window.sendEvent(event(.leftMouseDown))
        }
    }
}

/// Botón en forma de píldora, con el mismo margen arriba, abajo y a la derecha.
/// Responde al primer clic aunque se esté usando otra app.
private final class PillButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var intrinsicContentSize: NSSize {
        NSSize(width: attributedTitle.size().width.rounded(.up) + 26, height: super.intrinsicContentSize.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.isDark
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        NSColor(white: 1, alpha: dark ? (isHighlighted ? 0.3 : 0.16) : 1).setFill()
        shape.fill()
        if !dark {
            NSColor(white: 0, alpha: isHighlighted ? 0.12 : 0).setFill()
            shape.fill()
            NSColor(white: 0, alpha: 0.18).setStroke()
            shape.stroke()
        }
        let text = NSAttributedString(string: title, attributes: [
            .font: font!, .foregroundColor: isEnabled ? NSColor.labelColor : NSColor.secondaryLabelColor])
        let size = text.size()
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}

private extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

/// Fondo sólido con borde fino, que se distingue igual sobre ventanas claras y oscuras, y que se llena de izquierda a derecha.
private final class WarningBackground: NSView {
    private let bar = CALayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        bar.anchorPoint = .zero
        layer?.insertSublayer(bar, at: 0)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        let dark = effectiveAppearance.isDark
        layer?.cornerRadius = bounds.height / 2
        layer?.backgroundColor = NSColor(white: dark ? 0.2 : 0.98, alpha: 1).cgColor
        layer?.borderColor = NSColor(white: dark ? 1 : 0, alpha: dark ? 0.28 : 0.18).cgColor
        bar.backgroundColor = Self.tint(dark: dark).cgColor
    }

    /// Lo anima macOS, sin despertar a la app en cada cuadro. Con «Reducir movimiento» avanza un paso por segundo.
    func fill(until date: Date, total: TimeInterval) {
        layoutSubtreeIfNeeded()
        let left = max(0.01, date.timeIntervalSinceNow), start = max(0, 1 - left / total)
        let steps = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Prefs.d.bool(forKey: Prefs.debugReduceMotion)
        bar.bounds = CGRect(origin: .zero, size: bounds.size)
        if steps {
            let k = CAKeyframeAnimation(keyPath: "bounds.size.width")
            let count = max(1, Int(left.rounded(.up)))
            k.values = (0..<count).map { bounds.width * (start + (1 - start) * CGFloat($0) / CGFloat(count)) }
            k.keyTimes = (0...count).map { NSNumber(value: Double($0) / Double(count)) }
            k.calculationMode = .discrete
            k.duration = left
            bar.add(k, forKey: "fill")
        } else {
            let a = CABasicAnimation(keyPath: "bounds.size.width")
            a.fromValue = bounds.width * start
            a.toValue = bounds.width
            a.duration = left
            a.timingFunction = CAMediaTimingFunction(name: .linear)
            bar.add(a, forKey: "fill")
        }
    }

    /// El tono del paisaje elegido, ajustado para que el texto se lea siempre encima.
    private static func tint(dark: Bool) -> NSColor {
        let c = Palette.current.sky.usingColorSpace(.sRGB)!
        func luminance(_ c: NSColor) -> CGFloat {
            func f(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * f(c.redComponent) + 0.7152 * f(c.greenComponent) + 0.0722 * f(c.blueComponent)
        }
        var level: CGFloat = 1
        while level > 0.05 {
            let color = NSColor(colorSpace: .sRGB, hue: c.hueComponent, saturation: min(c.saturationComponent, 0.75) * (dark ? 1 : level * 0.6),
                                brightness: dark ? level : 0.96, alpha: 1)
            if dark ? luminance(color) <= 0.1 : luminance(color) >= 0.58 { return color }
            level -= 0.02
        }
        return NSColor(white: dark ? 0.35 : 0.85, alpha: 1)
    }
}
