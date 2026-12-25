import AppKit
import AfarCore

/// Aviso pequeño, arriba al centro de cada pantalla, unos segundos antes de la pausa. No quita el teclado.
/// Se va llenando con el color del paisaje: lleno = empieza la pausa.
/// Es una ayudante aparte (`--warn`), que se cierra al llegar la hora: código 10 = se eligió posponer; 11 = empezar ya;
/// 100 o más = posponer esos minutos menos 100.
final class WarningHelperDelegate: NSObject, NSApplicationDelegate {
    private var panels: [NSPanel] = []
    private var labels: [NSTextField] = []
    private var buttons: [NSButton] = []
    private var backs: [WarningBackground] = []
    /// Cuánto dura el aviso completo, en segundos. Lo usa también el proceso principal para saber cuándo abrirlo.
    static let duration: TimeInterval = 10
    private static let height: CGFloat = 44, side: CGFloat = 18, buttonInset: CGFloat = 8
    private var timer: Timer?
    private let date = Date(timeIntervalSince1970: TimeInterval(Helper.value(after: Helper.atArg) ?? "") ?? 0)
    private let canPostpone = Helper.value(after: Helper.canPostponeArg) == "1"
    private let isLong = Helper.value(after: Helper.longArg) == "1"
    /// Ya es la hora, pero se espera a que se termine de escribir.
    private var isTypingWait = false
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
        Helper.announce(L(isPending ? "La pausa pendiente empieza en %@" : "La pausa empieza en %@", L("%lld segundos", seconds)), .medium)

        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.update() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if Prefs.d.bool(forKey: Prefs.debugHooks) { installDebugHooks() }
        Helper.whenParentExits { exit(Helper.exitEnded) }
    }

    private func makePanel(on screen: NSScreen) -> NSPanel {
        let label = NSTextField(labelWithString: "")
        label.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        // Ancho fijo, para que nada se mueva al cambiar el número. Con una cifra sobran unos puntos a cada
        // lado del texto; los márgenes de alrededor ya los descuentan.
        label.alignment = .center
        let widest = (isTypingWait ? [text(0)] : [text(10), text(0)]).map { string -> CGFloat in
            label.stringValue = string
            return label.intrinsicContentSize.width
        }.max() ?? 0
        label.widthAnchor.constraint(equalToConstant: widest.rounded(.up)).isActive = true
        labels.append(label)

        let row = NSStackView(views: [NSImageView(image: AppDelegate.menuBarIcon()), label])
        row.spacing = 5
        let start = pill(L("Empezar"), #selector(startNow), help: L("Hacer una pausa ahora"))
        row.addArrangedSubview(start)
        row.setCustomSpacing(10, after: label)
        if canPostpone {
            let postponeText = L("Posponer %@", describeDuration(Prefs.breakSettings.postponeSeconds))
            let postpone = pill(L("Posponer"), #selector(postpone), help: postponeText)
            row.addArrangedSubview(postpone)
            row.setCustomSpacing(6, after: start)
            row.addArrangedSubview(pill("", #selector(chooseTime(_:)), help: L("Elegir cuánto posponer")))
            row.setCustomSpacing(4, after: postpone)
        }
        row.translatesAutoresizingMaskIntoConstraints = false
        let back = WarningBackground()
        backs.append(back)
        back.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: back.leadingAnchor, constant: Self.side),
            row.centerYAnchor.constraint(equalTo: back.centerYAnchor),
        ])

        let size = NSSize(width: row.fittingSize.width + Self.side + Self.buttonInset, height: Self.height)
        let area = screen.visibleFrame
        let p = NSPanel(contentRect: NSRect(x: (area.midX - size.width / 2).rounded(), y: area.maxY - size.height - 12,
                                            width: size.width, height: size.height),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = back
        p.alphaValue = 0
        return p
    }

    private func pill(_ title: String, _ action: Selector, help: String) -> NSButton {
        let button = PillButton(title: title, target: self, action: action)
        button.isBordered = false
        button.font = .systemFont(ofSize: 13, weight: .medium)
        button.heightAnchor.constraint(equalToConstant: Self.height - Self.buttonInset * 2).isActive = true
        button.toolTip = help
        button.setAccessibilityLabel(help)
        buttons.append(button)
        return button
    }

    private var secondsLeft: Int { Int(date.timeIntervalSinceNow.rounded(.up)) }

    private func text(_ left: Int) -> String {
        if left <= 0 { return L(isTypingWait ? "Al dejar de escribir" : "Empieza ya") }
        return L(isPending ? "Pausa pendiente en %lld s" : isLong ? "Pausa larga en %lld s" : "Pausa en %lld s", left)
    }

    private func update() {
        let left = secondsLeft
        if isTypingWait || (left <= 0 && Interruption.isTyping) {
            // La pausa la empieza el proceso principal, que entonces cierra este aviso.
            if !isTypingWait { showTypingWait() }
            if date.timeIntervalSinceNow < -BreakScheduler.typingLimit - 3 { exit(Helper.exitEnded) }
            return
        }
        if left < 0 { exit(Helper.exitEnded) } // la pausa ya lo tapó
        if left == 0 { buttons.forEach { $0.isEnabled = false } } // ya empieza: ahí se pospone desde la pausa
        let new = text(left)
        for label in labels where label.stringValue != new { label.stringValue = new }
    }

    /// Rehace el aviso con el texto de la espera, que tiene otro ancho.
    private func showTypingWait() {
        isTypingWait = true
        panels.forEach { $0.orderOut(nil) }
        panels = []; labels = []; buttons = []; backs = []
        for screen in NSScreen.screens { panels.append(makePanel(on: screen)) }
        labels.forEach { $0.stringValue = text(0) }
        panels.forEach { $0.alphaValue = 1; $0.orderFrontRegardless() }
        backs.forEach { $0.fill(until: date, total: Self.duration) }
    }

    @objc private func startNow() { exit(Helper.exitStartNow) }
    @objc private func postpone() { exit(Helper.exitPostponed) }
    @objc private func chooseTime(_ sender: NSButton) {
        Helper.postponeMenu(target: self, action: #selector(postponeMinutes(_:)))
            .popUp(positioning: nil, at: NSPoint(x: 0, y: sender.isFlipped ? sender.bounds.maxY + 6 : -6), in: sender)
    }
    @objc private func postponeMinutes(_ sender: NSMenuItem) { exit(Helper.exitPostponed(minutes: sender.tag)) }

    /// Solo para pruebas: un clic de verdad en el botón, sin mover el ratón.
    private func installDebugHooks() {
        DistributedNotificationCenter.default().addObserver(forName: Helper.debugNotification, object: nil, queue: .main) { [weak self] note in
            let wanted = ["warnPostpone": #selector(WarningHelperDelegate.postpone), "warnStart": #selector(WarningHelperDelegate.startNow),
                          "warnMore": #selector(WarningHelperDelegate.chooseTime(_:))][note.object as? String ?? ""]
            guard let wanted, let button = self?.buttons.first(where: { $0.action == wanted }), let window = button.window else { return }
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

/// Botón en forma de píldora (sin título, un círculo con una flecha), con el mismo margen arriba, abajo y a la derecha.
/// Responde al primer clic aunque se esté usando otra app.
private final class PillButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var intrinsicContentSize: NSSize {
        NSSize(width: title.isEmpty ? 28 : attributedTitle.size().width.rounded(.up) + 26, height: super.intrinsicContentSize.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.isDark
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        NSColor(white: 1, alpha: dark ? (isHighlighted ? 0.3 : 0.16) : 1).setFill()
        shape.fill()
        if !dark {
            NSColor(white: 0, alpha: isHighlighted ? 0.12 : 0).setFill()
            shape.fill()
        }
        if !dark || Prefs.increasesContrast {
            NSColor(white: dark ? 1 : 0, alpha: Prefs.increasesContrast ? 0.8 : 0.18).setStroke()
            shape.stroke()
        }
        let color = isEnabled ? NSColor.labelColor : NSColor.secondaryLabelColor
        if title.isEmpty {
            let style = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold).applying(.init(paletteColors: [color]))
            guard let arrow = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)?.withSymbolConfiguration(style) else { return }
            arrow.draw(in: NSRect(x: (bounds.width - arrow.size.width) / 2, y: (bounds.height - arrow.size.height) / 2,
                                  width: arrow.size.width, height: arrow.size.height), from: .zero, operation: .sourceOver, fraction: 1,
                       respectFlipped: true, hints: nil)
            return
        }
        let text = NSAttributedString(string: title, attributes: [.font: font!, .foregroundColor: color])
        let size = text.size()
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

/// Fondo sólido con borde fino, que se distingue igual sobre ventanas claras y oscuras, y que se llena en el sentido de la lectura.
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
        layer?.borderColor = NSColor(white: dark ? 1 : 0, alpha: Prefs.increasesContrast ? 0.8 : dark ? 0.28 : 0.18).cgColor
        bar.backgroundColor = Self.tint(dark: dark).cgColor
    }

    /// Lo anima macOS, sin despertar a la app en cada cuadro. Con «Reducir movimiento» avanza un paso por segundo.
    func fill(until date: Date, total: TimeInterval) {
        layoutSubtreeIfNeeded()
        let left = max(0.01, date.timeIntervalSinceNow), start = max(0, 1 - left / total)
        let steps = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Prefs.d.bool(forKey: Prefs.debugReduceMotion)
        bar.bounds = CGRect(origin: .zero, size: bounds.size)
        if userInterfaceLayoutDirection == .rightToLeft {
            bar.anchorPoint = CGPoint(x: 1, y: 0)
            bar.position = CGPoint(x: bounds.width, y: 0)
        }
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
        var level: CGFloat = 1
        while level > 0.05 {
            let color = NSColor(colorSpace: .sRGB, hue: c.hueComponent, saturation: min(c.saturationComponent, 0.75) * (dark ? 1 : level * 0.6),
                                brightness: dark ? level : 0.96, alpha: 1)
            if dark ? color.luminance <= 0.1 : color.luminance >= 0.58 { return color }
            level -= 0.02
        }
        return NSColor(white: dark ? 0.35 : 0.85, alpha: 1)
    }
}
