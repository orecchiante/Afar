import AppKit
import AfarCore

protocol BreakWindowsDelegate: AnyObject {
    func breakWindowsDidPostpone()
}

/// Lo que muestra una pausa.
struct BreakContent {
    var title: String
    var message: String
    var palette: Palette
    var postponeLabel: String
    var canPostpone: Bool
    var total: TimeInterval
}

/// Muestra la pausa a pantalla completa en todas las pantallas.
final class BreakWindows {
    weak var delegate: BreakWindowsDelegate?
    private var windows: [NSWindow] = []
    private var views: [BreakContentView] = []

    func show(_ content: BreakContent, remaining: TimeInterval, fadeIn: TimeInterval = 0.6) {
        close()
        for screen in NSScreen.screens {
            let w = BreakWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.setFrame(screen.frame, display: false)
            w.level = .screenSaver
            w.backgroundColor = content.palette.nearRidge
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.isReleasedWhenClosed = false
            w.hidesOnDeactivate = false
            w.alphaValue = fadeIn > 0 ? 0 : 1

            let v = BreakContentView(content)
            v.onPostpone = { [weak self] in self?.delegate?.breakWindowsDidPostpone() }
            v.update(remaining: remaining)
            w.contentView = v
            w.orderFrontRegardless()
            v.landscape.startSunset(remaining: remaining, total: content.total)
            windows.append(w)
            views.append(v)
        }
        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeKey()
        if fadeIn > 0 { fade(to: 1, duration: fadeIn) }
    }

    func update(remaining: TimeInterval) {
        views.forEach { $0.update(remaining: remaining) }
    }

    /// Solo para pruebas: describe los botones visibles y pulsa uno si está visible.
    func debugVisibleButtons() -> [String] { views.first?.visibleButtons() ?? [] }
    @discardableResult
    func debugPress(_ title: String) -> Bool { views.first?.press(titlePrefix: title) ?? false }

    /// Desvanece las ventanas y avisa al terminar.
    func fadeOut(completion: @escaping () -> Void) { fade(to: 0, duration: 0.6, completion: completion) }

    private func fade(to alpha: CGFloat, duration: TimeInterval, completion: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
            windows.forEach { $0.animator().alphaValue = alpha }
        }, completionHandler: completion)
    }

    func close() {
        windows.forEach { $0.orderOut(nil); $0.contentView = nil }
        windows.removeAll()
        views.removeAll()
    }
}

/// Recibe el teclado durante la pausa, para que lo que se escriba no llegue a la app de detrás.
private final class BreakWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) {} // sin pitido
}

/// Botón translúcido sobre el paisaje.
private final class GhostButton: NSButton {
    init(title: String) {
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 20
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
        attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: NSColor.white,
            .font: NSFont.systemFont(ofSize: 16, weight: .medium),
        ])
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 40).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize {
        NSSize(width: super.intrinsicContentSize.width + 40, height: 40)
    }

    override func mouseDown(with event: NSEvent) {
        alphaValue = 0.7
        super.mouseDown(with: event)
        alphaValue = 1
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

/// El paisaje con el texto abajo a la izquierda, sobre la loma oscura; el cielo queda despejado.
final class BreakContentView: NSView {
    var onPostpone: (() -> Void)?
    let landscape: LandscapeView
    private let countdown = NSTextField(labelWithString: "")
    private let postponeButton: NSButton
    private let canPostpone: Bool

    init(_ content: BreakContent) {
        landscape = LandscapeView(palette: content.palette)
        postponeButton = GhostButton(title: content.postponeLabel)
        canPostpone = content.canPostpone
        super.init(frame: .zero)
        wantsLayer = true

        // Letra ancha en el título: se extiende como el horizonte.
        let title = NSTextField(wrappingLabelWithString: content.title)
        title.font = .systemFont(ofSize: 46, weight: .semibold, width: .expanded)
        let message = NSTextField(wrappingLabelWithString: content.message)
        message.font = .systemFont(ofSize: 23, weight: .regular)
        message.textColor = NSColor.white.withAlphaComponent(0.86)
        countdown.font = .monospacedDigitSystemFont(ofSize: 46, weight: .light)
        countdown.alignment = .right
        for l in [title, countdown] { l.textColor = .white }
        for l in [title, message] {
            l.isSelectable = false
            l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        title.isHidden = content.title.isEmpty
        message.isHidden = content.message.isEmpty

        postponeButton.target = self
        postponeButton.action = #selector(postponeTapped)

        let text = NSStackView(views: [title, message, postponeButton])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 8
        text.setCustomSpacing(24, after: message)

        for v in [landscape, text, countdown] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            landscape.topAnchor.constraint(equalTo: topAnchor),
            landscape.bottomAnchor.constraint(equalTo: bottomAnchor),
            landscape.leadingAnchor.constraint(equalTo: leadingAnchor),
            landscape.trailingAnchor.constraint(equalTo: trailingAnchor),
            text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 72),
            text.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -64),
            text.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.62),
            countdown.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -72),
            countdown.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -58),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(remaining: TimeInterval) {
        let finished = remaining <= 0
        countdown.stringValue = finished ? "¡Listo!" : formatDuration(remaining)
        countdown.setAccessibilityLabel(finished ? "Pausa completada" : "Quedan \(Int(remaining.rounded(.up))) segundos")
        // Posponer solo mientras dura la pausa y si queda alguna posposición.
        // No hay botón de saltar: la pausa se cierra sola al llegar a cero.
        postponeButton.isHidden = finished || !canPostpone
    }

    func visibleButtons() -> [String] { postponeButton.isHidden ? [] : [postponeButton.title] }

    func press(titlePrefix: String) -> Bool {
        guard !postponeButton.isHidden, postponeButton.title.hasPrefix(titlePrefix) else { return false }
        postponeButton.performClick(nil)
        return true
    }

    @objc private func postponeTapped() { onPostpone?() }
}
