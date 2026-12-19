import AppKit

protocol BreakWindowsDelegate: AnyObject {
    func breakWindowsDidPostpone()
}

/// Muestra la pausa a pantalla completa en todas las pantallas.
final class BreakWindows {
    weak var delegate: BreakWindowsDelegate?
    private var windows: [NSWindow] = []
    private var views: [BreakContentView] = []

    var isShowing: Bool { !windows.isEmpty }

    func show(title: String, message: String, background: NSColor, text: NSColor,
              backdropOpacity: CGFloat, canPostpone: Bool, postponeLabel: String,
              total: TimeInterval, remaining: TimeInterval) {
        close()
        // El fondo de alrededor es una versión oscurecida del color, para que la tarjeta destaque.
        let backdrop = (background.blended(withFraction: 0.55, of: .black) ?? background)
            .withAlphaComponent(backdropOpacity)
        for screen in NSScreen.screens {
            let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.setFrame(screen.frame, display: false)
            w.level = .screenSaver
            w.isOpaque = false
            w.backgroundColor = backdrop
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.isReleasedWhenClosed = false
            w.hidesOnDeactivate = false

            let v = BreakContentView(title: title, message: message, background: background, text: text,
                                     postponeLabel: postponeLabel, total: total)
            v.onPostpone = { [weak self] in self?.delegate?.breakWindowsDidPostpone() }
            v.update(remaining: remaining, canPostpone: canPostpone)
            w.contentView = v
            w.orderFrontRegardless()
            windows.append(w)
            views.append(v)
        }
        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeKey()
    }

    func update(remaining: TimeInterval, canPostpone: Bool) {
        views.forEach { $0.update(remaining: remaining, canPostpone: canPostpone) }
    }

    /// Solo para pruebas: describe los botones visibles y pulsa uno si está visible.
    func debugVisibleButtons() -> [String] { views.first?.visibleButtons() ?? [] }
    @discardableResult
    func debugPress(_ title: String) -> Bool { views.first?.press(titlePrefix: title) ?? false }

    /// Desvanece las ventanas y avisa al terminar.
    func fadeOut(duration: TimeInterval = 0.5, completion: @escaping () -> Void) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
            windows.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: completion)
    }

    func close() {
        windows.forEach { $0.orderOut(nil); $0.contentView = nil }
        windows.removeAll()
        views.removeAll()
    }
}

/// Botón en forma de píldora, legible sobre el color de la tarjeta.
private final class PillButton: NSButton {
    private let filled: Bool

    init(title: String, filled: Bool, card: NSColor, text: NSColor) {
        self.filled = filled
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 22
        if filled {
            layer?.backgroundColor = text.cgColor
        } else {
            layer?.backgroundColor = text.withAlphaComponent(0.14).cgColor
            layer?.borderColor = text.withAlphaComponent(0.85).cgColor
            layer?.borderWidth = 1.5
        }
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: filled ? card : text,
            .font: NSFont.systemFont(ofSize: 19, weight: .bold),
            .paragraphStyle: style,
        ])
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 44).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize {
        let s = super.intrinsicContentSize
        return NSSize(width: s.width + 52, height: 44)
    }

    override func mouseDown(with event: NSEvent) {
        alphaValue = 0.7
        super.mouseDown(with: event)
        alphaValue = 1
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

private final class BreakContentView: NSView {
    var onPostpone: (() -> Void)?

    private let total: TimeInterval
    private let countdown = NSTextField(labelWithString: "")
    private let progressFill = NSView()
    private var progressWidth: NSLayoutConstraint!
    private let postponeButton: PillButton
    private var buttonRow: NSStackView!
    private static let trackWidth: CGFloat = 300

    init(title: String, message: String, background: NSColor, text: NSColor,
         postponeLabel: String, total: TimeInterval) {
        self.total = max(1, total)
        postponeButton = PillButton(title: postponeLabel, filled: false, card: background, text: text)
        super.init(frame: .zero)

        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = background.cgColor
        card.layer?.cornerRadius = 22
        card.shadow = {
            let s = NSShadow()
            s.shadowColor = NSColor.black.withAlphaComponent(0.35)
            s.shadowBlurRadius = 30
            s.shadowOffset = NSSize(width: 0, height: -8)
            return s
        }()
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 36, weight: .bold)
        let messageLabel = NSTextField(wrappingLabelWithString: message)
        messageLabel.font = .systemFont(ofSize: 24, weight: .medium)
        messageLabel.alignment = .center
        messageLabel.preferredMaxLayoutWidth = 480
        countdown.font = .monospacedDigitSystemFont(ofSize: 64, weight: .semibold)
        for l in [titleLabel, messageLabel, countdown] { l.textColor = text }

        // Barra de progreso: se vacía a medida que pasa la pausa.
        let track = NSView()
        track.wantsLayer = true
        track.layer?.backgroundColor = text.withAlphaComponent(0.25).cgColor
        track.layer?.cornerRadius = 3
        track.translatesAutoresizingMaskIntoConstraints = false
        progressFill.wantsLayer = true
        progressFill.layer?.backgroundColor = text.cgColor
        progressFill.layer?.cornerRadius = 3
        progressFill.translatesAutoresizingMaskIntoConstraints = false
        track.addSubview(progressFill)
        progressWidth = progressFill.widthAnchor.constraint(equalToConstant: Self.trackWidth)

        postponeButton.target = self
        postponeButton.action = #selector(postponeTapped)
        let buttons = NSStackView(views: [postponeButton])
        buttonRow = buttons
        buttons.spacing = 12

        let stack = NSStackView(views: [titleLabel, messageLabel, countdown, track, buttons])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 16
        stack.setCustomSpacing(28, after: track)
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 560),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 44),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -40),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 36),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -36),
            track.widthAnchor.constraint(equalToConstant: Self.trackWidth),
            track.heightAnchor.constraint(equalToConstant: 6),
            progressFill.leadingAnchor.constraint(equalTo: track.leadingAnchor),
            progressFill.topAnchor.constraint(equalTo: track.topAnchor),
            progressFill.bottomAnchor.constraint(equalTo: track.bottomAnchor),
            progressWidth,
            buttons.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(remaining: TimeInterval, canPostpone: Bool) {
        let finished = remaining <= 0
        countdown.stringValue = finished ? "¡Listo!" : formatDuration(remaining)
        countdown.setAccessibilityLabel(finished ? "Pausa completada" : "Quedan \(Int(remaining.rounded(.up))) segundos")
        progressWidth.constant = Self.trackWidth * CGFloat(max(0, min(1, remaining / total)))
        // Posponer solo mientras dura la pausa y si queda alguna posposición.
        postponeButton.isHidden = finished || !canPostpone
        // Sin botón, la fila entera desaparece y la tarjeta se ajusta (sin hueco abajo).
        buttonRow.isHidden = postponeButton.isHidden
        // No hay botón de saltar ni de terminar: la pausa se cierra sola al llegar a cero.
    }

    func visibleButtons() -> [String] {
        allButtons().filter { !$0.isHiddenOrHasHiddenAncestor }.map(\.title)
    }

    func press(titlePrefix: String) -> Bool {
        guard let b = allButtons().first(where: { $0.title.hasPrefix(titlePrefix) && !$0.isHiddenOrHasHiddenAncestor })
        else { return false }
        b.performClick(nil)
        return true
    }

    private func allButtons() -> [NSButton] {
        func walk(_ v: NSView) -> [NSButton] { v.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? walk($0) } }
        return walk(self)
    }

    @objc private func postponeTapped() { onPostpone?() }
}
