import AppKit

/// Aviso pequeño, arriba al centro, unos segundos antes de la pausa. No quita el teclado ni recibe clics.
/// Es una ayudante aparte (`--warn`), que se cierra al llegar la hora.
final class WarningHelperDelegate: NSObject, NSApplicationDelegate {
    private let label = NSTextField(labelWithString: "")
    private var panel: NSPanel?
    private var timer: Timer?
    private var parentWatcher: DispatchSourceProcess?
    private let date = Date(timeIntervalSince1970: TimeInterval(Helper.value(after: Helper.atArg) ?? "") ?? 0)

    func applicationDidFinishLaunching(_ notification: Notification) {
        label.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        let icon = NSImageView(image: AppDelegate.menuBarIcon())
        let row = NSStackView(views: [icon, label])
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        let back = NSVisualEffectView()
        back.material = .popover
        back.state = .active
        back.wantsLayer = true
        back.layer?.cornerRadius = 20
        back.layer?.cornerCurve = .continuous
        back.layer?.masksToBounds = true
        back.addSubview(row)
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: back.centerXAnchor), row.centerYAnchor.constraint(equalTo: back.centerYAnchor),
        ])
        update()
        let size = NSSize(width: 176, height: 40)
        let area = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let p = NSPanel(contentRect: NSRect(x: area.midX - size.width / 2, y: area.maxY - size.height - 12, width: size.width, height: size.height),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = back
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.3; p.animator().alphaValue = 1 }
        panel = p
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: label.stringValue, .priority: NSAccessibilityPriorityLevel.medium.rawValue])

        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.update() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // Si la app principal se cierra, el aviso también.
        let src = DispatchSource.makeProcessSource(identifier: getppid(), eventMask: .exit, queue: .main)
        src.setEventHandler { exit(0) }
        src.resume()
        parentWatcher = src
    }

    private func update() {
        let left = Int(date.timeIntervalSinceNow.rounded(.up))
        if left < 0 { exit(0) } // la pausa ya lo tapó
        let text = left > 0 ? "Pausa en \(left) s" : "Pausa"
        if label.stringValue != text { label.stringValue = text }
    }
}
