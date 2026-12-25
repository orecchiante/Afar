import AppKit
import AfarCore

protocol BreakWindowsDelegate: AnyObject {
    func breakWindowsDidPostpone()
    func breakWindowsDidFinishEarly()
    /// Se mantuvo pulsado Esc para salir.
    func breakWindowsDidExit()
}

/// Lo que muestra una pausa.
struct BreakContent {
    var title: String
    var message: String
    var palette: Palette
    var postponeLabel: String
    var canPostpone: Bool
    /// En una pausa larga que ya no se puede posponer, el botón la termina.
    var canFinish = false
    /// Al llegar a cero se queda en pantalla, con el botón «Volver».
    var staysOpen = false
    var total: TimeInterval
}

/// Muestra la pausa a pantalla completa en todas las pantallas.
final class BreakWindows {
    weak var delegate: BreakWindowsDelegate?
    private var windows: [NSWindow] = []
    private var views: [BreakContentView] = []
    private var shownAt = Date()
    private var content: BreakContent?
    private var endsAt = Date()
    /// Las pantallas que cubren las ventanas de ahora.
    private var covered: [NSRect] = []
    private var isFadingOut = false
    private var exitHold: Timer?
    /// Cuánto hay que mantener pulsado Esc para salir de una pausa que no se puede posponer.
    private static let exitHoldSeconds: TimeInterval = 2

    init() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) {
            [weak self] _ in self?.coverScreens()
        }
    }

    func show(_ content: BreakContent, remaining: TimeInterval, fadeIn: TimeInterval = 0.6) {
        close()
        shownAt = Date()
        self.content = content
        open(content, remaining: remaining, fadeIn: fadeIn)
    }

    /// Si a mitad de la pausa se conecta un monitor o cambia la resolución, vuelve a cubrirlo todo y el tiempo sigue igual.
    private func coverScreens() {
        guard let content, !windows.isEmpty, !isFadingOut, !NSScreen.screens.isEmpty, covered != NSScreen.screens.map(\.frame) else { return }
        let old = windows
        windows = []
        views = []
        open(content, remaining: max(0, endsAt.timeIntervalSinceNow), fadeIn: 0)
        old.forEach { $0.orderOut(nil); $0.contentView = nil } // después de abrir las nuevas, para que no se vea el escritorio
    }

    private func open(_ content: BreakContent, remaining: TimeInterval, fadeIn: TimeInterval) {
        endsAt = Date().addingTimeInterval(remaining)
        covered = NSScreen.screens.map(\.frame)
        // El texto va solo en la pantalla que se está usando; en las demás, el paisaje.
        let main = NSScreen.main ?? NSScreen.screens.first
        for screen in [main].compactMap({ $0 }) + NSScreen.screens.filter({ $0 != main }) {
            let w = BreakWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.setFrame(screen.frame, display: false)
            w.colorSpace = .sRGB // el de los colores del paisaje: así no se preparan tablas para convertirlos al de cada pantalla
            w.level = .screenSaver
            w.backgroundColor = content.palette.nearRidge
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.isReleasedWhenClosed = false
            w.hidesOnDeactivate = false
            w.alphaValue = fadeIn > 0 ? 0 : 1

            let v = BreakContentView(content, width: screen.frame.width, showsText: screen == main)
            w.onEscape = { [weak self] in self?.escapePressed() }
            w.onEscapeReleased = { [weak self] in self?.cancelExit() }
            v.onPostpone = { [weak self, weak v] in
                if content.canFinish || v?.isWaitingForReturn == true { self?.delegate?.breakWindowsDidFinishEarly() } else { self?.delegate?.breakWindowsDidPostpone() }
            }
            v.update(remaining: remaining)
            w.title = content.title // lo lee VoiceOver
            w.contentView = v
            w.onTab = { [weak v] in v?.focusButton() }
            w.orderFrontRegardless()
            v.landscape.start(remaining: remaining, total: content.total)
            windows.append(w)
            views.append(v)
        }
        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeKey()
        windows.first?.makeFirstResponder(nil) // ningún botón elegido: la barra espaciadora podría venir de lo que se escribía
        if fadeIn > 0 { fade(to: 1, duration: fadeIn) }
    }

    func update(remaining: TimeInterval) {
        views.forEach { $0.update(remaining: remaining) }
    }

    /// Esc pulsa el botón que se vea. Al principio se ignora: podría venir de lo que se estaba haciendo al saltar la pausa.
    /// Si no hay botón, mantenerlo pulsado cierra la pausa: siempre debe haber una salida, por si surge una urgencia.
    private func escapePressed() {
        guard let view = views.first, !isFadingOut else { return }
        if view.hasButton {
            if Date().timeIntervalSince(shownAt) > 1.5 { view.postponeIfAvailable() }
            return
        }
        cancelExit()
        view.isExiting = true
        let t = Timer(timeInterval: Self.exitHoldSeconds, repeats: false) { [weak self] _ in
            guard let self, !self.isFadingOut else { return }
            self.delegate?.breakWindowsDidExit()
        }
        RunLoop.main.add(t, forMode: .common)
        exitHold = t
    }

    private func cancelExit() {
        exitHold?.invalidate()
        exitHold = nil
        views.first?.isExiting = false
    }

    /// Solo para pruebas: pulsa Esc en la ventana de la pausa, o lo suelta.
    func debugEscape(_ type: NSEvent.EventType = .keyDown) {
        guard let w = windows.first, let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: w.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
            isARepeat: false, keyCode: BreakWindow.escapeKey) else { return }
        w.sendEvent(e)
    }

    /// Solo para pruebas: pulsa una tecla cualquiera.
    func debugKey(_ code: UInt16) {
        let text = [36: "\r", 48: "\t", 49: " "][code] ?? ""
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let w = windows.first, let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: w.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code) else { return }
            w.sendEvent(e)
        }
    }

    /// Lo que falta y cómo salir, para VoiceOver.
    var spokenStatus: String { views.first?.spokenStatus ?? "" }

    /// Solo para pruebas: describe los botones visibles y pulsa uno si está visible.
    func debugVisibleButtons() -> [String] { views.first?.visibleButtons() ?? [] }
    @discardableResult
    func debugPress(_ title: String) -> Bool { views.first?.press(titlePrefix: title) ?? false }

    /// Solo para pruebas: deja las ventanas como si la pantalla hubiera crecido y las vuelve a ajustar.
    func debugScreenChange() {
        windows.forEach { $0.setFrame(NSRect(x: $0.frame.minX, y: $0.frame.minY, width: $0.frame.width * 0.8, height: $0.frame.height * 0.8), display: true) }
        covered = []
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        }
    }

    /// Desvanece las ventanas y avisa al terminar.
    func fadeOut(completion: @escaping () -> Void) {
        isFadingOut = true
        fade(to: 0, duration: 0.6, completion: completion)
    }

    private func fade(to alpha: CGFloat, duration: TimeInterval, completion: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
            windows.forEach { $0.animator().alphaValue = alpha }
        }, completionHandler: completion)
    }

    func close() {
        cancelExit()
        windows.forEach { $0.orderOut(nil); $0.contentView = nil }
        windows.removeAll()
        views.removeAll()
    }
}

/// Recibe el teclado durante la pausa, para que lo que se escriba no llegue a la app de detrás.
private final class BreakWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    static let escapeKey: UInt16 = 53
    var onEscape: (() -> Void)?
    var onEscapeReleased: (() -> Void)?
    /// Tab elige el botón.
    var onTab: (() -> Void)?
    override func keyDown(with event: NSEvent) { // sin pitido
        guard !event.isARepeat else { return }
        switch event.keyCode {
        case Self.escapeKey: onEscape?()
        case 48: onTab?()
        default: break
        }
    }
    override func keyUp(with event: NSEvent) { if event.keyCode == Self.escapeKey { onEscapeReleased?() } }
    override func resignKey() { // sin el teclado no llegaría el aviso de que se soltó
        super.resignKey()
        onEscapeReleased?()
    }
}

/// Botón translúcido sobre el paisaje.
private final class GhostButton: NSButton {
    private let scale: CGFloat

    init(title: String, scale: CGFloat) {
        self.scale = scale
        super.init(frame: .zero)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 22 * scale
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
        layer?.borderColor = .white
        focusRingType = .none // lo marca el borde
        showBorder()
        show(title)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 44 * scale).isActive = true
    }

    private var isFocused = false { didSet { showBorder() } }
    private func showBorder() { layer?.borderWidth = isFocused ? 3 * scale : Prefs.increasesContrast ? 1.5 * scale : 0 }
    override var acceptsFirstResponder: Bool { isEnabled }
    /// Con el botón elegido, lo pulsan la barra espaciadora o Intro. Lo demás (Esc, Tab) es cosa de la ventana.
    override func keyDown(with event: NSEvent) {
        if [49, 36, 76].contains(event.keyCode), !event.isARepeat { performClick(nil) } else { window?.keyDown(with: event) }
    }
    override func becomeFirstResponder() -> Bool {
        isFocused = super.becomeFirstResponder()
        return isFocused
    }
    override func resignFirstResponder() -> Bool {
        isFocused = false
        return super.resignFirstResponder()
    }

    func show(_ title: String) {
        self.title = title
        let label = NSMutableAttributedString(string: title, attributes: [
            .foregroundColor: NSColor.white,
            .font: NSFont.systemFont(ofSize: 17 * scale, weight: .medium),
        ])
        label.append(NSAttributedString(string: "   "))
        label.append(NSAttributedString(attachment: Self.escapeKey(scale)))
        attributedTitle = label
        setAccessibilityLabel(title)
        invalidateIntrinsicContentSize()
    }

    /// «esc» dibujado como una tecla.
    private static func escapeKey(_ scale: CGFloat) -> NSTextAttachment {
        let ink = NSColor.white.withAlphaComponent(Prefs.increasesContrast ? 1 : 0.85)
        let text = NSAttributedString(string: "esc", attributes: [.foregroundColor: ink, .font: NSFont.systemFont(ofSize: 13 * scale, weight: .medium)])
        let size = text.size(), box = NSSize(width: size.width + 14 * scale, height: 22 * scale)
        let key = NSTextAttachment()
        key.image = NSImage(size: box, flipped: false) { rect in
            let edge = NSBezierPath(roundedRect: rect.insetBy(dx: scale / 2, dy: scale / 2), xRadius: 6 * scale, yRadius: 6 * scale)
            ink.withAlphaComponent(ink.alphaComponent * 0.6).setStroke()
            edge.lineWidth = scale
            edge.stroke()
            text.draw(at: NSPoint(x: 7 * scale, y: (box.height - size.height) / 2))
            return true
        }
        key.bounds = NSRect(x: 0, y: -5 * scale, width: box.width, height: box.height)
        return key
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize {
        NSSize(width: super.intrinsicContentSize.width + 44 * scale, height: 44 * scale)
    }

    override func mouseDown(with event: NSEvent) {
        alphaValue = 0.7
        super.mouseDown(with: event)
        alphaValue = 1
    }

    override func resetCursorRects() { if isEnabled { addCursorRect(bounds, cursor: .pointingHand) } }
}

/// El paisaje con el texto abajo a la izquierda, sobre la loma oscura; el cielo queda despejado.
final class BreakContentView: NSView {
    var onPostpone: (() -> Void)?
    let landscape: LandscapeView
    private let countdown = NSTextField(labelWithString: "")
    private let digitFont, unitFont: NSFont
    private let postponeButton: GhostButton
    /// Cómo salir, cuando no hay ningún botón que lo permita.
    private let exitHint = NSTextField(labelWithString: L("Mantén pulsado esc para salir"))
    private static var hintColor: NSColor { .white.withAlphaComponent(Prefs.increasesContrast ? 1 : 0.7) }
    /// Mientras se mantiene Esc, la indicación se enciende.
    var isExiting = false { didSet { exitHint.textColor = isExiting ? .white : Self.hintColor } }
    private let staysOpen: Bool
    private(set) var isWaitingForReturn = false
    private var hasFinished = false
    private let postponeCutoff: TimeInterval
    private var postponeAvailable = false

    /// `width`: ancho de la pantalla en puntos; en las grandes el texto crece.
    init(_ content: BreakContent, width: CGFloat, showsText: Bool = true) {
        let scale = max(1, min(1.6, width / 1800))
        // Al final ya no tiene sentido posponer. En pausas muy cortas el margen es menor.
        postponeCutoff = min(5, content.total * 0.25)
        staysOpen = content.staysOpen
        digitFont = .monospacedDigitSystemFont(ofSize: 64 * scale, weight: .light)
        unitFont = .systemFont(ofSize: 30 * scale, weight: .regular)
        landscape = LandscapeView(palette: content.palette)
        landscape.showsCourse = true
        postponeButton = GhostButton(title: content.canFinish ? L("Terminar la pausa") : content.postponeLabel, scale: scale)
        super.init(frame: .zero)
        wantsLayer = true
        landscape.isMirrored = userInterfaceLayoutDirection == .rightToLeft // el texto va siempre sobre la loma

        // Letra ancha en el título: se extiende como el horizonte.
        let title = NSTextField(wrappingLabelWithString: content.title)
        title.font = .systemFont(ofSize: 46 * scale, weight: .semibold, width: .expanded)
        let message = NSTextField(wrappingLabelWithString: content.message)
        message.font = .systemFont(ofSize: 28 * scale, weight: .regular)
        message.textColor = NSColor.white.withAlphaComponent(Prefs.increasesContrast ? 1 : 0.86)
        countdown.font = digitFont
        for l in [title, countdown] { l.textColor = .white }
        for l in [title, message] {
            l.isSelectable = false
            l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        title.isHidden = content.title.isEmpty
        message.isHidden = content.message.isEmpty

        postponeButton.isHidden = !content.canPostpone && !content.canFinish
        postponeButton.target = self
        postponeButton.action = #selector(postponeTapped)
        exitHint.font = .systemFont(ofSize: 15 * scale, weight: .medium)
        exitHint.textColor = Self.hintColor
        exitHint.isHidden = !postponeButton.isHidden

        // Los segundos van junto a lo que hay que leer. Ancho fijo, para que el botón no se mueva al cambiar el número.
        let widest = [content.total, 10].map { seconds -> CGFloat in
            showTime(seconds)
            return countdown.intrinsicContentSize.width
        }.max() ?? 0
        countdown.widthAnchor.constraint(greaterThanOrEqualToConstant: widest.rounded(.up)).isActive = true
        let controls = NSStackView(views: [countdown, postponeButton, exitHint])
        controls.spacing = 40 * scale
        controls.alignment = .centerY

        let text = NSStackView(views: [title, message, controls])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 8 * scale
        text.setCustomSpacing(14 * scale, after: message)
        text.isHidden = !showsText

        for v in [landscape, text] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            landscape.topAnchor.constraint(equalTo: topAnchor),
            landscape.bottomAnchor.constraint(equalTo: bottomAnchor),
            landscape.leadingAnchor.constraint(equalTo: leadingAnchor),
            landscape.trailingAnchor.constraint(equalTo: trailingAnchor),
            text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 72 * scale),
            text.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -52 * scale),
            text.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.62),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(remaining: TimeInterval) {
        let finished = remaining <= 0
        if finished { countdown.stringValue = L("¡Listo!") } else { showTime(remaining) }
        countdown.setAccessibilityLabel(finished ? L("Pausa completada") : L("Quedan %@", L("%lld segundos", Int(remaining.rounded(.up)))))
        // Posponer solo si queda alguna posposición y no está por terminar. El botón se vuelve transparente
        // en vez de ocultarse: así conserva su lugar y el texto no salta.
        // No hay botón de saltar: la pausa se cierra sola al llegar a cero, salvo la larga que espera el regreso.
        if finished, !hasFinished {
            hasFinished = true
            landscape.glowOnce()
        }
        if finished { exitHint.alphaValue = 0 } // conserva su lugar, para que el texto no salte
        if finished, staysOpen, !isWaitingForReturn {
            isWaitingForReturn = true
            postponeButton.show(L("Volver"))
        }
        postponeAvailable = !postponeButton.isHiddenOrHasHiddenAncestor && (remaining > postponeCutoff || isWaitingForReturn)
        guard postponeButton.isEnabled != postponeAvailable else { return }
        show(postponeButton, postponeAvailable)
    }

    private func showTime(_ remaining: TimeInterval) {
        if remaining > 59 { countdown.stringValue = formatDuration(remaining) } else { countdown.attributedStringValue = secondsText(Int(remaining.rounded(.up))) }
    }

    /// «17 s», con la unidad más pequeña que el número y escrita como en cada idioma.
    private func secondsText(_ seconds: Int) -> NSAttributedString {
        let text = Measurement(value: Double(seconds), unit: UnitDuration.seconds).formatted(.measurement(width: .narrow))
        let all = NSMutableAttributedString(string: text, attributes: [.font: unitFont, .foregroundColor: NSColor.white.withAlphaComponent(0.86)])
        if let digits = text.range(of: seconds.formatted()) {
            all.addAttributes([.font: digitFont, .foregroundColor: NSColor.white], range: NSRange(digits, in: text))
        }
        return all
    }

    private func show(_ button: GhostButton, _ visible: Bool) {
        if !visible, window?.firstResponder === button { window?.makeFirstResponder(nil) }
        button.isEnabled = visible
        button.alphaValue = visible ? 1 : 0
        button.setAccessibilityHidden(!visible)
        window?.invalidateCursorRects(for: button)
    }

    func focusButton() {
        if postponeAvailable { window?.makeFirstResponder(postponeButton) }
    }

    var spokenStatus: String {
        let exit = postponeAvailable ? "\(postponeButton.title): esc" : exitHint.isHiddenOrHasHiddenAncestor ? "" : exitHint.stringValue
        return [countdown.accessibilityLabel() ?? "", exit].filter { !$0.isEmpty }.joined(separator: ". ")
    }

    var hasButton: Bool { postponeAvailable }
    func postponeIfAvailable() { if postponeAvailable { onPostpone?() } }

    func visibleButtons() -> [String] { postponeAvailable ? [postponeButton.title] : [] }

    func press(titlePrefix: String) -> Bool {
        guard postponeAvailable, postponeButton.title.hasPrefix(titlePrefix) else { return false }
        postponeButton.performClick(nil)
        return true
    }

    @objc private func postponeTapped() { postponeIfAvailable() }
}
