import AppKit
import AfarCore

/// Tarjeta arriba al centro de cada pantalla, unos segundos antes de la pausa. No quita el teclado.
/// Lleva el paisaje de la pausa que viene y una barra de su color: llena = empieza.
/// Es una ayudante aparte (`--warn`), que se cierra al llegar la hora: código 11 = empezar ya;
/// más de 100 = posponer esos minutos menos 100.
final class WarningHelperDelegate: NSObject, NSApplicationDelegate {
    private var panels: [NSPanel] = []
    private var labels: [NSTextField] = []
    private var buttons: [NSButton] = []
    private var bars: [TimeBar] = []
    /// Cuánto dura el aviso completo, en segundos. Lo usa también el proceso principal para saber cuándo abrirlo.
    static let duration: TimeInterval = 10
    private static let inset: CGFloat = 12, gap: CGFloat = 16, buttonHeight: CGFloat = 34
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
        allowCursorInBackground()
        for screen in NSScreen.screens { panels.append(makePanel(on: screen)) }
        update()
        panels.forEach { $0.orderFrontRegardless() }
        bars.forEach { $0.fill(until: date, total: Self.duration) }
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

    /// macOS ignora el cursor que pide una app que no está activa, y activar el aviso quitaría el teclado.
    /// Esta función no es pública: si algún día falta, solo se pierde la mano sobre los botones.
    private func allowCursorInBackground() {
        typealias Connection = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let everywhere = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let connection = dlsym(everywhere, "_CGSDefaultConnection"),
              let setProperty = dlsym(everywhere, "CGSSetConnectionProperty") else { return }
        let id = unsafeBitCast(connection, to: Connection.self)()
        _ = unsafeBitCast(setProperty, to: SetProperty.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }

    private func makePanel(on screen: NSScreen) -> NSPanel {
        let label = NSTextField(labelWithString: "")
        label.font = .monospacedDigitSystemFont(ofSize: 19, weight: .semibold)
        // Ancho fijo, para que nada se mueva al cambiar el número.
        label.alignment = .natural
        let widest = (isTypingWait ? [text(0)] : [text(10), text(0)]).map { string -> CGFloat in
            label.stringValue = string
            return label.intrinsicContentSize.width
        }.max() ?? 0
        label.widthAnchor.constraint(equalToConstant: widest.rounded(.up)).isActive = true
        labels.append(label)

        let start = pill(L("Empezar"), #selector(startNow), help: L("Hacer una pausa ahora"))
        start.isProminent = true
        let row = NSStackView(views: [start])
        row.spacing = 6
        if canPostpone {
            let title = NSTextField(labelWithString: L("Posponer"))
            title.font = .systemFont(ofSize: 14, weight: .medium)
            title.setAccessibilityElement(false) // cada botón ya dice «Posponer 5 minutos»
            row.addArrangedSubview(title)
            row.setCustomSpacing(Self.gap, after: start)
            row.setCustomSpacing(8, after: title)
            for minutes in Self.postponeChoices {
                let name = Measurement(value: Double(minutes), unit: UnitDuration.minutes).formatted(.measurement(width: .abbreviated))
                let time = pill(name, #selector(postpone(_:)), help: L("Posponer %@", L("%lld minutos", minutes)))
                time.tag = minutes
                row.addArrangedSubview(time)
            }
        }
        let bar = TimeBar()
        bars.append(bar)
        let column = NSStackView(views: [label, bar, row])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 9
        column.setCustomSpacing(12, after: bar)

        let scene = LandscapeView(palette: .current)
        scene.setProgress(0.3) // con el sol o la luna ya a la vista
        scene.layer?.cornerRadius = 14
        scene.layer?.cornerCurve = .continuous
        let back = WarningBackground()
        for v in [scene, column] { v.translatesAutoresizingMaskIntoConstraints = false; back.addSubview(v) }
        NSLayoutConstraint.activate([
            scene.leadingAnchor.constraint(equalTo: back.leadingAnchor, constant: Self.inset),
            scene.topAnchor.constraint(equalTo: back.topAnchor, constant: Self.inset),
            scene.bottomAnchor.constraint(equalTo: back.bottomAnchor, constant: -Self.inset),
            scene.widthAnchor.constraint(equalToConstant: 136),
            column.leadingAnchor.constraint(equalTo: scene.trailingAnchor, constant: Self.gap),
            column.topAnchor.constraint(equalTo: scene.topAnchor, constant: 2),
            column.bottomAnchor.constraint(equalTo: scene.bottomAnchor, constant: -2),
            column.trailingAnchor.constraint(equalTo: back.trailingAnchor, constant: -Self.gap),
            bar.widthAnchor.constraint(equalTo: column.widthAnchor),
        ])

        let size = back.fittingSize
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

    /// Primero el tiempo elegido en los ajustes, igual que en la pausa, y los más largos por si hace falta.
    private static var postponeChoices: [Int] {
        [Helper.chosenMinutes] + Helper.postponeMinutes.filter { $0 > Helper.chosenMinutes }
    }

    private func pill(_ title: String, _ action: Selector, help: String) -> PillButton {
        let button = PillButton(title: title, target: self, action: action)
        button.isBordered = false
        button.font = .systemFont(ofSize: 14, weight: .medium)
        button.heightAnchor.constraint(equalToConstant: Self.buttonHeight).isActive = true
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
        panels = []; labels = []; buttons = []; bars = []
        for screen in NSScreen.screens { panels.append(makePanel(on: screen)) }
        labels.forEach { $0.stringValue = text(0) }
        panels.forEach { $0.alphaValue = 1; $0.orderFrontRegardless() }
        bars.forEach { $0.fill(until: date, total: Self.duration) }
    }

    @objc private func startNow() { close(Helper.exitStartNow) }
    @objc private func postpone(_ sender: NSButton) { close(Helper.exitPostponed(minutes: sender.tag)) }
    /// Sin devolver la flecha, la mano se quedaría hasta mover el ratón.
    private func close(_ code: Int32) {
        NSCursor.arrow.set()
        exit(code)
    }

    /// Solo para pruebas: un clic de verdad en el botón, sin mover el ratón.
    private func installDebugHooks() {
        DistributedNotificationCenter.default().addObserver(forName: Helper.debugNotification, object: nil, queue: .main) { [weak self] note in
            // «warnStart» o «warnPostpone:5».
            let parts = (note.object as? String ?? "").split(separator: ":")
            guard let wanted = ["warnPostpone": #selector(WarningHelperDelegate.postpone(_:)),
                                "warnStart": #selector(WarningHelperDelegate.startNow)][parts.first ?? ""],
                  let button = self?.buttons.first(where: { $0.action == wanted && (parts.count < 2 || $0.tag == Int(parts[1])) }),
                  let window = button.window else { return }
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

/// Botón en forma de píldora. El principal va relleno, al revés que el fondo.
/// Responde al primer clic aunque se esté usando otra app.
private final class PillButton: NSButton {
    var isProminent = false
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var intrinsicContentSize: NSSize {
        NSSize(width: attributedTitle.size().width.rounded(.up) + (isProminent ? 36 : 26), height: super.intrinsicContentSize.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.isDark
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        if isProminent {
            NSColor(white: dark ? 1 : 0.1, alpha: isEnabled ? (isHighlighted ? 0.75 : 1) : 0.4).setFill()
            shape.fill()
            return drawTitle(NSColor(white: dark ? 0.08 : 1, alpha: 1))
        }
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
        drawTitle(isEnabled ? .labelColor : .secondaryLabelColor)
    }

    private func drawTitle(_ color: NSColor) {
        let text = NSAttributedString(string: title, attributes: [.font: font!, .foregroundColor: color])
        let size = text.size()
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

/// Fondo sólido con borde fino, que se distingue igual sobre ventanas claras y oscuras.
private final class WarningBackground: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 24
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
    }
    required init?(coder: NSCoder) { fatalError() }

    /// La mano sobre los botones. El aviso no es la ventana activa, así que no sirven los `cursorRects` de la pausa.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect],
                                       owner: self))
    }
    override func cursorUpdate(with event: NSEvent) { showCursor(event) }
    override func mouseEntered(with event: NSEvent) { showCursor(event) }
    override func mouseMoved(with event: NSEvent) { showCursor(event) }
    override func mouseExited(with event: NSEvent) { NSCursor.arrow.set() }
    private func showCursor(_ event: NSEvent) {
        let button = superview.flatMap { hitTest($0.convert(event.locationInWindow, from: nil)) } as? PillButton
        (button?.isEnabled == true ? NSCursor.pointingHand : .arrow).set()
    }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        let dark = effectiveAppearance.isDark
        layer?.backgroundColor = NSColor(white: dark ? 0.16 : 0.98, alpha: 1).cgColor
        layer?.borderColor = NSColor(white: dark ? 1 : 0, alpha: Prefs.increasesContrast ? 0.8 : dark ? 0.28 : 0.18).cgColor
    }
}

/// Barra que se llena con el color del paisaje, en el sentido de la lectura.
private final class TimeBar: NSView {
    private let bar = CALayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 3
        layer?.masksToBounds = true
        bar.anchorPoint = .zero
        layer?.addSublayer(bar)
        heightAnchor.constraint(equalToConstant: 6).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        let dark = effectiveAppearance.isDark, color = Palette.current.tint(dark: true)
        layer?.backgroundColor = NSColor(white: dark ? 1 : 0, alpha: 0.14).cgColor
        bar.backgroundColor = (dark ? color.blended(withFraction: 0.5, of: .white) ?? color : color).cgColor
    }

    /// Lo anima macOS, sin despertar a la app en cada cuadro. Con «Reducir movimiento» avanza un paso por segundo.
    func fill(until date: Date, total: TimeInterval) {
        superview?.superview?.layoutSubtreeIfNeeded()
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
}
