import AppKit
import ServiceManagement
import DescansoCore

/// Proceso principal: solo el icono de la barra y el reloj. Las ventanas (pausa y ajustes) se abren
/// en procesos ayudantes que se cierran al terminar, para que este proceso no cargue con su memoria.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!

    private var scheduler: BreakScheduler!
    private var timer: Timer?
    private var breakProcess: Process?
    private var settingsProcess: Process?
    private var menuProcess: Process?
    private var lastStatus = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        scheduler = BreakScheduler(settings: Prefs.breakSettings)
        setUpStatusItem()
        setUpLoginItemOnFirstRun()

        listenForCommands()
        if Prefs.d.bool(forKey: Prefs.debugHooks) { installDebugHooks() }
        log("Descanso iniciado. Ajustes: \(Prefs.breakSettings)")
        tick()
    }

    // MARK: - Reloj

    private var idleSeconds: TimeInterval {
        let fake = Prefs.d.double(forKey: Prefs.debugIdleSeconds)
        if fake > 0 { return fake }
        let anyInput = CGEventType(rawValue: ~0)!
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    /// Cada cuánto se revisa la hora, la inactividad y el horario.
    private static let checkInterval: TimeInterval = 30

    /// Programa la próxima revisión: cada 30 s, o justo en el momento de la pausa si falta menos.
    private func scheduleNextTick() {
        timer?.invalidate()
        var delay = Self.checkInterval
        if !scheduler.isOnBreak {
            let untilBreak = scheduler.nextBreakAt.timeIntervalSinceNow
            if untilBreak < delay { delay = max(0.2, untilBreak) }
        }
        let t = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.tick() }
        t.tolerance = delay < Self.checkInterval ? 0.1 : 1.5 // margen para que el Mac agrupe avisos
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = Date()
        let settings = Prefs.breakSettings
        if scheduler.tick(now: now, idleSeconds: idleSeconds, settings: settings) {
            beginBreak()
        }
        updateMenu()
    }

    private func beginBreak() {
        let now = Date()
        let settings = Prefs.breakSettings
        scheduler.startBreak(now: now)
        let canPostpone = scheduler.canPostpone(settings: settings)
        log("PAUSA iniciada (posponer disponible: \(canPostpone), posposiciones usadas: \(scheduler.postponesUsed))")
        breakProcess = launchHelper([Helper.breakArg,
                                     Helper.startedArg, String(now.timeIntervalSince1970),
                                     Helper.canPostponeArg, canPostpone ? "1" : "0"]) { [weak self] code in
            self?.breakHelperFinished(code: code)
        }
        if breakProcess == nil {
            // Si la ayudante no arranca, no dejar la app atascada «en pausa».
            scheduler.endBreak(now: Date(), settings: settings)
        }
    }

    private func breakHelperFinished(code: Int32) {
        breakProcess = nil
        let settings = Prefs.breakSettings
        if code == Helper.exitPostponed, scheduler.postpone(now: Date(), settings: settings) {
            log("POSPUESTA \(Int(settings.postponeSeconds)) s (usadas: \(scheduler.postponesUsed)/\(settings.postponeLimit))")
        } else {
            scheduler.endBreak(now: Date(), settings: settings)
            log("PAUSA terminada")
        }
        updateMenu()
    }

    /// Lanza este mismo programa en modo ayudante y avisa cuando termina (con su código de salida).
    private func launchHelper(_ arguments: [String], onExit: @escaping (Int32) -> Void) -> Process? {
        guard let exe = Bundle.main.executableURL else { return nil }
        let p = Process()
        p.executableURL = exe
        p.arguments = arguments
        p.terminationHandler = { proc in
            let code = proc.terminationStatus
            DispatchQueue.main.async { onExit(code) }
        }
        do {
            try p.run()
            return p
        } catch {
            log("No se pudo abrir la ayudante: \(error)")
            return nil
        }
    }

    // MARK: - Menú (lo dibuja una ayudante para no cargar este proceso)

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Descanso")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusItemClicked)
        statusItem.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    @objc private func statusItemClicked() {
        guard menuProcess == nil, let button = statusItem.button, let window = button.window else { return }
        updateMenu()
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        let paused: Bool
        if case .paused = scheduler.status(now: Date(), settings: Prefs.breakSettings) { paused = true } else { paused = false }
        button.highlight(true)
        log("Clic en el icono")
        menuProcess = launchHelper([Helper.menuArg,
                                    Helper.xArg, String(Double(frame.minX)),
                                    Helper.yArg, String(Double(frame.minY - 4)),
                                    Helper.statusArg, statusText,
                                    Helper.pausedArg, paused ? "1" : "0",
                                    Helper.onBreakArg, scheduler.isOnBreak ? "1" : "0"]) { [weak self] code in
            self?.menuProcess = nil
            self?.statusItem.button?.highlight(false)
            self?.handleMenuChoice(code)
        }
        if menuProcess == nil { button.highlight(false) }
    }

    private func handleMenuChoice(_ code: Int32) {
        guard let choice = MenuChoice(rawValue: code) else {
            log("Menú: código desconocido \(code)")
            return
        }
        if choice != .none { log("Menú: elegido \(choice)") }
        switch choice {
        case .none: break
        case .startBreak: startBreakNow()
        case .pause30: pauseBreaks(minutes: 30)
        case .pause60: pauseBreaks(minutes: 60)
        case .pause120: pauseBreaks(minutes: 120)
        case .pause240: pauseBreaks(minutes: 240)
        case .pauseUntilTomorrow: pauseBreaks(minutes: nil)
        case .resume: resumeBreaks()
        case .reset: resetCounter()
        case .settings: openSettings()
        case .quit: quit()
        }
    }

    private var statusText = ""

    private func updateMenu() {
        let now = Date()
        let status = scheduler.status(now: now, settings: Prefs.breakSettings)
        let text: String
        switch status {
        case .onBreak: text = "En pausa ahora"
        case .paused(let until): text = "Pausas detenidas \(untilText(until))"
        case .outsideWorkingHours: text = "Fuera del horario activo"
        case .idle: text = "Inactivo: el contador se ha reiniciado"
        case .countingDown(let remaining): text = "Próxima pausa en \(formatDuration(remaining))"
        }
        statusText = text
        scheduleNextTick()

        // Registrar solo cambios de estado (no cada segundo).
        let kind = String(describing: status).components(separatedBy: "(").first ?? ""
        if kind != lastStatus {
            lastStatus = kind
            log("Estado: \(text)")
        }
    }

    private func startBreakNow() {
        guard !scheduler.isOnBreak else { return }
        log("Pausa iniciada desde el menú")
        beginBreak()
        updateMenu()
    }

    private func pauseBreaks(minutes: Int?) {
        let now = Date()
        let until = minutes.map { now.addingTimeInterval(TimeInterval($0 * 60)) }
            ?? Calendar.current.startOfDay(for: now.addingTimeInterval(86_400))
        scheduler.pause(until: until)
        log("Pausas detenidas \(untilText(until))")
        updateMenu()
    }

    private func resumeBreaks() {
        scheduler.resume(now: Date(), settings: Prefs.breakSettings)
        log("Pausas reanudadas")
        updateMenu()
    }

    private func resetCounter() {
        scheduler.reset(now: Date(), settings: Prefs.breakSettings)
        log("Contador reiniciado desde el menú")
        updateMenu()
    }

    @objc private func openSettings() {
        if let p = settingsProcess, p.isRunning {
            NSRunningApplication(processIdentifier: p.processIdentifier)?.activate()
            return
        }
        settingsProcess = launchHelper([Helper.settingsArg]) { [weak self] _ in
            self?.settingsProcess = nil
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        breakProcess?.terminate()
        settingsProcess?.terminate()
        menuProcess?.terminate()
    }

    /// Órdenes que envía la ventana de ajustes (proceso aparte).
    private func listenForCommands() {
        DistributedNotificationCenter.default().addObserver(
            forName: Helper.commandNotification, object: nil, queue: .main
        ) { [weak self] note in
            if (note.object as? String) == Helper.testBreakCommand { self?.startBreakNow() }
        }
    }

    // MARK: - Abrir al iniciar sesión

    private func setUpLoginItemOnFirstRun() {
        // Solo desde la copia instalada, para no registrar la copia de pruebas.
        guard Bundle.main.bundlePath.hasPrefix("/Applications/"),
              !Prefs.d.bool(forKey: Prefs.loginItemConfigured) else { return }
        do {
            try SMAppService.mainApp.register()
            log("Registrado para abrirse al iniciar sesión")
        } catch {
            log("No se pudo registrar el inicio automático: \(error)")
        }
        Prefs.d.set(true, forKey: Prefs.loginItemConfigured)
    }

    // MARK: - Modo de prueba (solo con `defaults write local.fer.descanso debugHooks -bool true`)

    private func installDebugHooks() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("local.fer.descanso.debug"), object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let cmd = note.object as? String else { return }
            switch cmd {
            case "start":
                self.startBreakNow()
            case "settings":
                self.openSettings()
            case "menu":
                self.statusItemClicked() // en modo de prueba la ayudante cierra el menú sola
            case "closeSettings":
                self.settingsProcess?.terminate()
            default:
                break // los botones de la pausa los atiende la ayudante de pausa
            }
        }
        log("Modo de prueba activado")
    }

    // MARK: - Utilidades

    /// «hasta las 14:30», «hasta mañana» o «hasta el lunes a las 09:00».
    private func untilText(_ date: Date) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "HH:mm"
        if cal.isDate(date, inSameDayAs: Date()) { return "hasta las \(f.string(from: date))" }
        if date == cal.startOfDay(for: date), cal.isDateInTomorrow(date) { return "hasta mañana" }
        f.dateFormat = "EEEE 'a las' HH:mm"
        return "hasta el \(f.string(from: date))"
    }
}
