import AppKit
import AfarCore

/// Aviso pequeño, arriba al centro de cada pantalla, unos segundos antes de la pausa. No quita el teclado.
/// Es una ayudante aparte (`--warn`), que se cierra al llegar la hora: código 10 = se eligió posponer.
final class WarningHelperDelegate: NSObject, NSApplicationDelegate {
    private var panels: [NSPanel] = []
    private var labels: [NSTextField] = []
    private var buttons: [NSButton] = []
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
        // Ancho fijo, el del texto más largo, para que nada se mueva al cambiar.
        let widest = [text(10), text(0)].map { string -> CGFloat in
            label.stringValue = string
            return label.intrinsicContentSize.width
        }.max() ?? 0
        label.widthAnchor.constraint(equalToConstant: widest.rounded(.up)).isActive = true
        labels.append(label)

        let row = NSStackView(views: [NSImageView(image: AppDelegate.menuBarIcon()), label])
        row.spacing = 8
        if canPostpone {
            let duration = describeDuration(Prefs.breakSettings.postponeSeconds)
            let button = FirstClickButton(title: "Posponer", target: self, action: #selector(postpone))
            button.bezelStyle = .rounded
            button.toolTip = "Posponer \(duration)"
            button.setAccessibilityLabel("Posponer \(duration)")
            row.addArrangedSubview(button)
            row.setCustomSpacing(14, after: label)
            buttons.append(button)
        }
        row.translatesAutoresizingMaskIntoConstraints = false
        let back = WarningBackground()
        back.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: back.leadingAnchor, constant: 18),
            row.centerYAnchor.constraint(equalTo: back.centerYAnchor),
        ])

        let size = NSSize(width: row.fittingSize.width + 18 + (canPostpone ? 10 : 18), height: 44)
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
        left > 0 ? "\(isPending ? "Pausa pendiente" : "Pausa") en \(left) s" : "Empieza la pausa"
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

/// Responde al primer clic aunque se esté usando otra app.
private final class FirstClickButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Fondo sólido con borde fino: se distingue igual sobre ventanas claras y oscuras.
private final class WarningBackground: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        NSColor(white: dark ? 0.2 : 0.98, alpha: 1).setFill()
        shape.fill()
        (dark ? NSColor(white: 1, alpha: 0.28) : NSColor(white: 0, alpha: 0.18)).setStroke()
        shape.stroke()
    }
}
