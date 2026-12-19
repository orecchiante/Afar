import AppKit
import DescansoCore

/// Constantes compartidas entre el proceso principal y las ayudantes.
enum Helper {
    static let breakArg = "--break"
    static let settingsArg = "--settings"
    static let menuArg = "--menu"
    static let xArg = "--x"
    static let yArg = "--y"
    static let statusArg = "--status"
    static let pausedArg = "--paused"
    static let onBreakArg = "--on-break"
    static let startedArg = "--started"
    static let canPostponeArg = "--can-postpone"
    static let exitEnded: Int32 = 0
    static let exitPostponed: Int32 = 10
    static let commandNotification = Notification.Name("local.fer.descanso.command")
    static let testBreakCommand = "testBreak"
    static let debugNotification = Notification.Name("local.fer.descanso.debug")

    static func value(after flag: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
}

func playBreakSound(force: Bool = false) -> NSSound? {
    guard force || Prefs.d.bool(forKey: Prefs.soundEnabled),
          let url = Bundle.main.url(forResource: "sonido", withExtension: "wav"),
          let sound = NSSound(contentsOf: url, byReference: true) else { return nil }
    sound.volume = Float(Prefs.d.double(forKey: Prefs.soundVolume))
    let playing = sound.play()
    log("Sonido: \(playing ? "sonando" : "no suena") (volumen \(sound.volume))")
    return sound
}

// MARK: - Ayudante de pausa

/// Muestra la pausa y termina el proceso al acabar: código 0 = terminada (sola, al llegar a cero), 10 = pospuesta.
final class BreakHelperDelegate: NSObject, NSApplicationDelegate, BreakWindowsDelegate {
    private let windows = BreakWindows()
    private var timer: Timer?
    private var sound: NSSound?
    private var startedAt = Date()
    private var canPostpone = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        if let s = Helper.value(after: Helper.startedArg), let t = TimeInterval(s) {
            startedAt = Date(timeIntervalSince1970: t)
        }
        canPostpone = Helper.value(after: Helper.canPostponeArg) == "1"
        let settings = Prefs.breakSettings
        let d = Prefs.d
        windows.delegate = self
        windows.show(title: d.string(forKey: Prefs.breakTitle) ?? "",
                     message: d.string(forKey: Prefs.breakMessage) ?? "",
                     background: NSColor(hex: d.string(forKey: Prefs.backgroundColor) ?? ""),
                     text: NSColor(hex: d.string(forKey: Prefs.textColor) ?? "#ffffff"),
                     backdropOpacity: CGFloat(d.double(forKey: Prefs.backdropOpacity)),
                     canPostpone: canPostpone,
                     postponeLabel: "Posponer \(describeDuration(settings.postponeSeconds))",
                     total: settings.breakLengthSeconds,
                     remaining: remaining)
        sound = playBreakSound()

        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if d.bool(forKey: Prefs.debugHooks) { installDebugHooks() }

        // Si la app principal se cierra, esta ayudante no debe quedarse huérfana.
        let parent = getppid()
        let src = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
        src.setEventHandler { exit(Helper.exitEnded) }
        src.resume()
        parentWatcher = src
    }
    private var parentWatcher: DispatchSourceProcess?

    private var remaining: TimeInterval {
        max(0, Prefs.breakSettings.breakLengthSeconds - Date().timeIntervalSince(startedAt))
    }

    private var finishing = false

    private func tick() {
        let left = remaining
        windows.update(remaining: left, canPostpone: canPostpone)
        if left <= 0 && !finishing {
            // Fin de la pausa: se cierra sola.
            finishing = true
            timer?.invalidate()
            log("Pausa completada: se cierra sola")
            windows.fadeOut { exit(Helper.exitEnded) }
        }
    }

    func breakWindowsDidPostpone() {
        guard canPostpone, remaining > 0, !finishing else { return }
        windows.close()
        exit(Helper.exitPostponed)
    }

    private func installDebugHooks() {
        DistributedNotificationCenter.default().addObserver(
            forName: Helper.debugNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let cmd = note.object as? String else { return }
            if cmd == "buttons" {
                log("DEBUG botones visibles: \(self.windows.debugVisibleButtons())")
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
        controller.onTestSound = { [weak self] in self?.sound = playBreakSound(force: true) }
        controller.onClose = { NSApp.terminate(nil) }
        controller.show()

        let src = DispatchSource.makeProcessSource(identifier: getppid(), eventMask: .exit, queue: .main)
        src.setEventHandler { NSApp.terminate(nil) }
        src.resume()
        parentWatcher = src
    }
    private var parentWatcher: DispatchSourceProcess?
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
        menu.addItem(status)
        menu.addItem(.separator())
        menu.addItem(item("Iniciar pausa ahora", .startBreak, enabled: !onBreak))
        if paused {
            menu.addItem(item("Reanudar las pausas", .resume))
        } else {
            let sub = NSMenu()
            for (title, c) in [("30 minutos", MenuChoice.pause30), ("1 hora", .pause60), ("2 horas", .pause120),
                               ("4 horas", .pause240), ("Hasta mañana", .pauseUntilTomorrow)] {
                sub.addItem(item(title, c))
            }
            let pause = NSMenuItem(title: "Pausar las pausas", action: nil, keyEquivalent: "")
            pause.submenu = sub
            pause.isEnabled = !onBreak
            menu.addItem(pause)
        }
        menu.addItem(item("Reiniciar contador", .reset, enabled: !onBreak))
        menu.addItem(.separator())
        menu.addItem(item("Ajustes…", .settings))
        menu.addItem(item("Salir", .quit))
        menu.addItem(.separator())
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let version = NSMenuItem(title: "Versión \(v)", action: nil, keyEquivalent: "")
        version.isEnabled = false
        menu.addItem(version)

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
        // Justo debajo de la barra de menús (si no, el Mac recorta el menú con una flecha).
        var point = NSPoint(x: x, y: y)
        if let screen = NSScreen.screens.first(where: { $0.frame.minX <= x && x < $0.frame.maxX }) {
            point.y = min(point.y, screen.visibleFrame.maxY - 1)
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

func describeDuration(_ seconds: TimeInterval) -> String {
    let s = Int(seconds)
    if s % 60 == 0 {
        let m = s / 60
        return m == 1 ? "1 minuto" : "\(m) minutos"
    }
    return "\(s) segundos"
}
