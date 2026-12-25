import AppKit
import AfarCore

/// Constantes compartidas entre el proceso principal y las ayudantes.
enum Helper {
    static let breakArg = "--break"
    static let settingsArg = "--settings"
    static let menuArg = "--menu"
    static let iconArg = "--icon"
    static let warnArg = "--warn"
    static let atArg = "--at"
    static let longArg = "--long"
    static let pendingArg = "--pending"
    static let canResetArg = "--can-reset"
    static let xArg = "--x"
    static let yArg = "--y"
    static let statusArg = "--status"
    static let pausedArg = "--paused"
    static let onBreakArg = "--on-break"
    static let startedArg = "--started"
    static let canPostponeArg = "--can-postpone"
    static let exitEnded: Int32 = 0
    static let exitPostponed: Int32 = 10
    static let exitStartNow: Int32 = 11
    static let commandNotification = Notification.Name("io.github.orecchiante.afar.command")
    static let testBreakCommand = "testBreak"
    static let waitingForReturnCommand = "waitingForReturn"
    static let showSettingsCommand = "showSettings"
    static let debugNotification = Notification.Name("io.github.orecchiante.afar.debug")

    /// Otros tiempos para posponer, además del elegido en los ajustes. Viajan como código de salida: 100 + los minutos.
    static let postponeMinutes = [1, 5, 15]
    static func exitPostponed(minutes: Int) -> Int32 { 100 + Int32(minutes) }

    /// Los ajustes con el tiempo que se eligió al posponer, o `nil` si el código no es de posponer.
    static func postponeSettings(_ code: Int32) -> BreakSettings? {
        var settings = Prefs.breakSettings
        if (101...130).contains(code) { // los ajustes permiten hasta 30 minutos
            settings.postponeSeconds = TimeInterval(code - 100) * 60
        } else if code != exitPostponed { return nil }
        return settings
    }

    /// Menú para posponer otro tiempo. El `tag` de cada opción son los minutos.
    static func postponeMenu(target: AnyObject, action: Selector) -> NSMenu {
        let menu = NSMenu()
        for minutes in postponeMinutes {
            let item = menu.addItem(withTitle: L("Posponer %@", L("%lld minutos", minutes)), action: action, keyEquivalent: "")
            item.target = target
            item.tag = minutes
        }
        return menu
    }

    /// Lo dice VoiceOver, si está encendido.
    static func announce(_ text: String, _ priority: NSAccessibilityPriorityLevel) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: priority.rawValue])
    }

    static func value(after flag: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// Si la app principal se cierra, la ayudante no debe quedarse huérfana.
    static func whenParentExits(_ action: @escaping () -> Void) {
        let source = DispatchSource.makeProcessSource(identifier: getppid(), eventMask: .exit, queue: .main)
        source.setEventHandler(handler: action)
        source.resume()
        parentWatcher = source
    }
    private static var parentWatcher: DispatchSourceProcess?
}

// MARK: - Ayudante de pausa

/// Muestra la pausa y termina el proceso al acabar: código 0 = terminada (sola, al llegar a cero),
/// 10 = pospuesta; 100 o más, pospuesta esos minutos menos 100.
final class BreakHelperDelegate: NSObject, NSApplicationDelegate, BreakWindowsDelegate {
    private let windows = BreakWindows()
    private var timer: Timer?
    private var sound: NSSound?
    private var startedAt = Date()
    private var canPostpone = false
    private let isLong = Helper.value(after: Helper.longArg) == "1"
    private lazy var staysOpen = isLong && Prefs.d.bool(forKey: Prefs.longBreakStays)
    private var length: TimeInterval { Prefs.breakSettings.length(isLong: isLong) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        if let s = Helper.value(after: Helper.startedArg), let t = TimeInterval(s) {
            startedAt = Date(timeIntervalSince1970: t)
        }
        canPostpone = Helper.value(after: Helper.canPostponeArg) == "1"
        let settings = Prefs.breakSettings
        let d = Prefs.d
        windows.delegate = self
        let idea = Ideas.next(isLong: isLong)
        windows.show(BreakContent(title: idea.title,
                                  message: idea.message,
                                  palette: .current,
                                  postponeLabel: L("Posponer %@", describeDuration(settings.postponeSeconds)),
                                  canPostpone: canPostpone,
                                  canFinish: isLong && !canPostpone,
                                  staysOpen: staysOpen,
                                  total: length),
                     remaining: remaining)
        sound = Sounds.play(.start)
        // Un momento después, para que no lo tape lo que VoiceOver dice al aparecer la ventana.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, !self.finishing else { return }
            Helper.announce([idea.title, idea.message, self.windows.spokenStatus].filter { !$0.isEmpty }.joined(separator: ". "), .high)
        }

        // Una revisión por segundo, justo cuando cambia el número.
        let next = startedAt.addingTimeInterval(Date().timeIntervalSince(startedAt).rounded(.up))
        let t = Timer(fire: next, interval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if d.bool(forKey: Prefs.debugHooks) { installDebugHooks() }

        Helper.whenParentExits { exit(Helper.exitEnded) }
    }

    private var remaining: TimeInterval {
        max(0, length - Date().timeIntervalSince(startedAt))
    }

    private var finishing = false

    private func tick() {
        let left = remaining
        windows.update(remaining: left)
        guard left <= 0, !finishing else { return }
        timer?.invalidate()
        Helper.announce(L("Pausa completada"), .high)
        if staysOpen {
            // El paisaje se queda hasta que se pulse «Volver». El proceso principal debe saberlo para no tomarla por pegada.
            log("Pausa completada: espera el regreso")
            DistributedNotificationCenter.default().postNotificationName(
                Helper.commandNotification, object: Helper.waitingForReturnCommand, userInfo: nil, deliverImmediately: true)
            sound?.stop()
            sound = Sounds.play(.end)
        } else {
            // Fin de la pausa: se cierra sola.
            finishing = true
            log("Pausa completada: se cierra sola")
            sound?.stop()
            sound = Sounds.play(.end)
            // El proceso espera a que acabe el sonido; el margen cubre el retraso de los audífonos.
            let soundEnd = Date().addingTimeInterval(sound.map { $0.duration + 0.3 } ?? 0)
            // Un segundo para alcanzar a leer «¡Listo!».
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [windows] in
                windows.fadeOut {
                    windows.close()
                    NSApp.hide(nil) // devuelve ya el teclado a la app que se estaba usando
                    DispatchQueue.main.asyncAfter(deadline: .now() + max(0, soundEnd.timeIntervalSinceNow)) {
                        exit(Helper.exitEnded)
                    }
                }
            }
        }
    }

    func breakWindowsDidPostpone(minutes: Int?) {
        guard canPostpone, remaining > 0, !finishing else { return }
        windows.close()
        exit(minutes.map(Helper.exitPostponed(minutes:)) ?? Helper.exitPostponed)
    }

    /// Una pausa larga se puede terminar antes: cuenta como hecha.
    func breakWindowsDidFinishEarly() {
        guard isLong, !finishing else { return }
        if remaining <= 0 { log("De vuelta de la pausa larga") }
        windows.close()
        exit(Helper.exitEnded)
    }

    /// Salida de urgencia. Cuenta como hecha: la próxima llega a su ritmo normal.
    func breakWindowsDidExit() {
        guard !finishing else { return }
        log("Pausa cerrada manteniendo Esc")
        windows.close()
        exit(Helper.exitEnded)
    }

    private func installDebugHooks() {
        DistributedNotificationCenter.default().addObserver(
            forName: Helper.debugNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let cmd = note.object as? String else { return }
            if cmd == "buttons" {
                log("DEBUG botones visibles: \(self.windows.debugVisibleButtons())")
            } else if cmd == "esc" {
                self.windows.debugEscape()
            } else if cmd == "escUp" {
                self.windows.debugEscape(.keyUp)
            } else if cmd.hasPrefix("key:"), let code = UInt16(cmd.dropFirst(4)) {
                self.windows.debugKey(code)
            } else if cmd.hasPrefix("minutes:"), let minutes = Int(cmd.dropFirst(8)) {
                self.breakWindowsDidPostpone(minutes: minutes)
            } else if cmd == "screens" {
                self.windows.debugScreenChange()
            } else if cmd.hasPrefix("press:") {
                let title = String(cmd.dropFirst(6))
                let ok = self.windows.debugPress(title)
                log("DEBUG pulsar «\(title)»: \(ok ? "pulsado" : "no hay ningún botón visible con ese nombre")")
            }
        }
    }
}

// MARK: - Ayudante de ajustes

final class SettingsHelperDelegate: NSObject, NSApplicationDelegate {
    private let controller = SettingsWindowController()
    private var sound: NSSound?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        controller.onTestBreak = {
            DistributedNotificationCenter.default().postNotificationName(
                Helper.commandNotification, object: Helper.testBreakCommand, userInfo: nil, deliverImmediately: true)
        }
        controller.onTestSound = { [weak self] in self?.testSound() }
        controller.onClose = { NSApp.terminate(nil) }
        NSApp.mainMenu = makeMenu()
        controller.show()
        // «Ajustes…» con la ventana ya abierta: es esta ayudante quien se pone delante, porque
        // macOS no deja que lo haga por ella otro proceso que está en segundo plano.
        DistributedNotificationCenter.default().addObserver(
            forName: Helper.commandNotification, object: Helper.showSettingsCommand, queue: .main
        ) { [weak self] _ in self?.controller.show() }
        if Prefs.d.bool(forKey: Prefs.debugHooks) {
            DistributedNotificationCenter.default().addObserver(
                forName: Helper.debugNotification, object: nil, queue: .main
            ) { [weak self] note in
                guard let cmd = note.object as? String else { return }
                if cmd == "dark" { NSApp.appearance = NSAppearance(named: .darkAqua) }
                self?.controller.debug(cmd)
            }
        }

        Helper.whenParentExits { NSApp.terminate(nil) }
    }

    /// Muestra: el sonido del inicio y, enseguida, el del final.
    private func testSound() {
        endSound?.cancel()
        sound?.stop()
        sound = Sounds.play(.start, force: true)
        let next = DispatchWorkItem { [weak self] in
            self?.sound?.stop()
            self?.sound = Sounds.play(.end, force: true)
        }
        endSound = next
        DispatchQueue.main.asyncAfter(deadline: .now() + (sound?.duration ?? 0) + 0.2, execute: next)
    }
    private var endSound: DispatchWorkItem?

    /// Clic en el icono del Dock.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller.show()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        controller.commitEditing()
        controller.saveIconIfPending()
        return .terminateNow
    }

    @objc private func showSettings() { controller.show() }

    /// Los menús habituales de una app de Mac. Sin ellos no funcionan copiar, pegar ni cerrar con el teclado.
    private func makeMenu() -> NSMenu {
        let main = NSMenu()
        /// Un título vacío es una línea de separación; una tecla en mayúscula lleva también ⇧.
        func submenu(_ title: String, _ items: [(String, Selector?, String)]) {
            let m = NSMenu(title: title)
            for (t, a, k) in items { m.addItem(t.isEmpty ? .separator() : NSMenuItem(title: t, action: a, keyEquivalent: k)) }
            let holder = NSMenuItem()
            holder.submenu = m
            main.addItem(holder)
        }
        let line: (String, Selector?, String) = ("", nil, "")
        submenu("Afar", [(L("Acerca de Afar"), #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""), line,
                         (L("Ajustes…"), #selector(showSettings), ","), line,
                         (L("Ocultar Afar"), #selector(NSApplication.hide(_:)), "h"),
                         (L("Ocultar otras"), #selector(NSApplication.hideOtherApplications(_:)), "h"),
                         (L("Mostrar todas"), #selector(NSApplication.unhideAllApplications(_:)), ""), line,
                         (L("Cerrar ajustes"), #selector(NSApplication.terminate(_:)), "q")])
        main.items[0].submenu?.items.first { $0.action == #selector(NSApplication.hideOtherApplications(_:)) }?
            .keyEquivalentModifierMask = [.command, .option]
        submenu(L("Edición"), [(L("Deshacer"), Selector(("undo:")), "z"), (L("Rehacer"), Selector(("redo:")), "Z"), line,
                            (L("Cortar"), #selector(NSText.cut(_:)), "x"),
                            (L("Copiar"), #selector(NSText.copy(_:)), "c"), (L("Pegar"), #selector(NSText.paste(_:)), "v"),
                            (L("Seleccionar todo"), #selector(NSText.selectAll(_:)), "a")])
        submenu(L("Ventana"), [(L("Minimizar"), #selector(NSWindow.performMiniaturize(_:)), "m"),
                            (L("Zoom"), #selector(NSWindow.performZoom(_:)), ""), line,
                            (L("Cerrar"), #selector(NSWindow.performClose(_:)), "w")])
        return main
    }
}

// MARK: - Ayudante del menú de la barra

/// Opción elegida en el menú; viaja al proceso principal como código de salida.
enum MenuChoice: Int32 {
    case none = 0, startBreak, pause30, pause60, pause120, pause240, pauseUntilTomorrow, resume, reset, settings, quit
}

/// Dibuja el menú del icono y termina en cuanto se elige algo (o se cierra).
final class MenuHelperDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var choice = MenuChoice.none

    func applicationDidFinishLaunching(_ notification: Notification) {
        let x = Double(Helper.value(after: Helper.xArg) ?? "") ?? 0
        let y = Double(Helper.value(after: Helper.yArg) ?? "") ?? 0
        let paused = Helper.value(after: Helper.pausedArg) == "1"
        let onBreak = Helper.value(after: Helper.onBreakArg) == "1"

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        let status = NSMenuItem(title: Helper.value(after: Helper.statusArg) ?? "", action: nil, keyEquivalent: "")
        status.isEnabled = false
        // Es informativo, no una opción apagada: macOS lo pondría en un gris que cuesta leer, y por eso va en una vista propia.
        let label = NSTextField(labelWithString: status.title)
        label.font = .menuFont(ofSize: 0)
        label.translatesAutoresizingMaskIntoConstraints = false
        let holder = NSView()
        holder.autoresizingMask = .width
        holder.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: 16),
            holder.trailingAnchor.constraint(greaterThanOrEqualTo: label.trailingAnchor, constant: 16),
            label.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
        ])
        holder.frame.size = NSSize(width: label.intrinsicContentSize.width + 32, height: 24)
        status.view = holder
        menu.addItem(status)
        menu.addItem(.separator())
        menu.addItem(item(L("Hacer una pausa ahora"), .startBreak, enabled: !onBreak))
        if paused {
            menu.addItem(item(L("Reanudar las pausas"), .resume))
        } else {
            let sub = NSMenu()
            for (title, c) in [(L("%lld minutos", 30), MenuChoice.pause30), (L("%lld horas", 1), .pause60), (L("%lld horas", 2), .pause120),
                               (L("%lld horas", 4), .pause240), (L("Hasta mañana"), .pauseUntilTomorrow)] {
                sub.addItem(item(title, c))
            }
            let pause = NSMenuItem(title: L("Detener las pausas"), action: nil, keyEquivalent: "")
            pause.submenu = sub
            pause.isEnabled = !onBreak
            menu.addItem(pause)
        }
        menu.addItem(item(L("Reiniciar el contador"), .reset, enabled: Helper.value(after: Helper.canResetArg) != "0"))
        menu.addItem(.separator())
        menu.addItem(item(L("Ajustes…"), .settings))
        menu.addItem(.separator())
        menu.addItem(item(L("Salir de Afar"), .quit))

        if Prefs.d.bool(forKey: Prefs.debugHooks) {
            // Modo de prueba: cerrar el menú solo.
            // Si se indica una opción de prueba, se «elige» antes de cerrar el menú.
            let forced = Prefs.d.integer(forKey: "debugMenuChoice")
            let t = Timer(timeInterval: 1.5, repeats: false) { [weak self] _ in
                if forced > 0, let item = menu.items.first(where: { $0.tag == forced && $0.isEnabled })
                    ?? menu.items.compactMap(\.submenu).flatMap(\.items).first(where: { $0.tag == forced }) {
                    self?.pick(item)
                }
                menu.cancelTracking()
            }
            RunLoop.main.add(t, forMode: .common)
        }
        NSApp.activate(ignoringOtherApps: true)
        // Justo debajo de la barra de menús. Con menos de 6 puntos de margen el Mac encoge el menú para que
        // quepa y le quita el espacio de abajo. La pantalla se busca con x e y: puede haber una sobre otra.
        var point = NSPoint(x: x, y: y)
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) {
            point.y = min(point.y, screen.visibleFrame.maxY - 6)
        }
        menu.popUp(positioning: nil, at: point, in: nil)
        exit(choice.rawValue)
    }

    func menuWillOpen(_ menu: NSMenu) {
        log("Menú visible")
    }

    private func item(_ title: String, _ c: MenuChoice, enabled: Bool = true) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: #selector(pick(_:)), keyEquivalent: "")
        i.target = self
        i.tag = Int(c.rawValue)
        i.isEnabled = enabled
        return i
    }

    @objc private func pick(_ sender: NSMenuItem) {
        choice = MenuChoice(rawValue: Int32(sender.tag)) ?? .none
    }
}
