import AppKit
import ServiceManagement
import AfarCore

/// Proceso principal: solo el icono de la barra y el reloj. Las ventanas (pausa y ajustes) se abren
/// en procesos ayudantes que se cierran al terminar, para que este proceso no cargue con su memoria.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!

    private var scheduler: BreakScheduler!
    private var timer: Timer?
    private var breakProcess: Process?
    private var settingsProcess: Process?
    private var menuProcess: Process?
    private var warnProcess: Process?
    private var warnedFor: Date?
    private static let warnSeconds = WarningHelperDelegate.duration
    private var lastStatus = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        scheduler = BreakScheduler(settings: Prefs.breakSettings)
        let until = Date(timeIntervalSince1970: Prefs.d.double(forKey: Prefs.pausedUntil))
        if until > Date() { scheduler.pause(until: until) } // seguían detenidas al cerrarse la app
        // La primera vez se abren los ajustes, para que se sepa qué hace la app y dónde está.
        let isNew = !Prefs.d.bool(forKey: Prefs.hasLaunched) && !Prefs.d.bool(forKey: Prefs.loginItemConfigured)
        if isNew { Prefs.d.set(false, forKey: Prefs.workingHoursEnabled) } // sin horario, hasta que se elija uno
        Prefs.d.set(true, forKey: Prefs.hasLaunched)
        setUpStatusItem()
        setUpLoginItemOnFirstRun()

        listenForCommands()
        watchSleep()
        if Prefs.d.bool(forKey: Prefs.debugHooks) { installDebugHooks() }
        log("Afar iniciado. Ajustes: \(Prefs.breakSettings)")
        tick()
        if AppIcon.needsRestore { _ = launchHelper([Helper.iconArg]) { _ in } }
        if isNew { openSettings() }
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
    /// Fuera de horario o con las pausas detenidas no hay nada que vigilar. No se espera más que esto
    /// por si cambia la hora del Mac.
    private static let restInterval: TimeInterval = 600

    /// Programa la próxima revisión: cada 30 s, o justo en el momento del aviso o de la pausa si falta menos.
    private func scheduleNextTick(_ status: SchedulerStatus) {
        timer?.invalidate()
        timer = nil
        // Con los ajustes abiertos el horario puede cambiar en cualquier momento.
        let rest = settingsProcess == nil ? Self.restInterval : Self.checkInterval
        var delay = Self.checkInterval
        switch status {
        case .onBreak: return // al terminar la pausa se vuelve a programar
        case .waiting: delay = 5
        case .noMoreBreaks: break // sin aviso ni pausa que esperar
        case .paused(let until): delay = min(rest, max(0.2, until.timeIntervalSinceNow))
        case .outsideWorkingHours:
            let start = Prefs.breakSettings.nextWorkingStart(after: Date())
            delay = min(rest, max(0.2, start?.timeIntervalSinceNow ?? rest))
        case .idle, .countingDown:
            var next = scheduler.nextBreakAt
            if status == .idle, next.timeIntervalSinceNow < 0 { break } // hay que esperar a que se vuelva al Mac
            if next.timeIntervalSinceNow < 0, ScreenUse.isDisplayAsleep { break } // nadie vería la pausa
            if next.timeIntervalSinceNow < -0.5 { delay = 1; break } // esperando a que se termine de escribir
            if Prefs.d.bool(forKey: Prefs.warnBefore), next.timeIntervalSinceNow > Self.warnSeconds {
                next -= Self.warnSeconds
            }
            delay = min(delay, max(0.2, next.timeIntervalSinceNow))
        }
        let t = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.tick() }
        t.tolerance = delay < Self.checkInterval ? 0.1 : 1.5 // margen para que el Mac agrupe avisos
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = Date()
        let settings = Prefs.breakSettings
        if scheduler.tick(now: now, idleSeconds: idleSeconds,
                          isWatchingScreen: ScreenUse.isWatching || Interruption.isOnCall,
                          isBusy: Interruption.current != nil,
                          isTyping: Interruption.isTyping, settings: settings), !ScreenUse.isDisplayAsleep {
            beginBreak()
        }
        updateMenu()
    }

    /// Muestra el aviso cuando faltan segundos para la pausa, y lo quita si ya no corresponde.
    private func updateWarning(_ status: SchedulerStatus) {
        guard case .countingDown(let left) = status, left <= Self.warnSeconds + 0.3 else {
            warnProcess?.terminate()
            return
        }
        guard Prefs.d.bool(forKey: Prefs.warnBefore), left > 2, warnProcess == nil,
              warnedFor != scheduler.nextBreakAt, Interruption.current == nil else { return }
        warnedFor = scheduler.nextBreakAt
        log("Aviso previo")
        warnProcess = launchHelper([Helper.warnArg, Helper.atArg, String(scheduler.nextBreakAt.timeIntervalSince1970),
                                    Helper.canPostponeArg, scheduler.canPostponeUpcoming(settings: Prefs.breakSettings) ? "1" : "0",
                                    Helper.longArg, scheduler.nextIsLong(settings: Prefs.breakSettings) ? "1" : "0",
                                    Helper.pendingArg, scheduler.isPending ? "1" : "0"]) { [weak self] code in
            guard let self else { return }
            self.warnProcess = nil
            let settings = Helper.postponeSettings(code)
            if let settings, self.scheduler.postponeUpcoming(now: Date(), settings: settings) {
                log("POSPUESTA desde el aviso \(Int(settings.postponeSeconds)) s (usadas: \(self.scheduler.postponesUsed)/\(settings.postponeLimit))")
                self.updateMenu()
            } else if code == Helper.exitStartNow, !self.scheduler.isOnBreak {
                log("Pausa iniciada desde el aviso")
                self.beginBreak()
                self.updateMenu()
            }
        }
    }

    private func beginBreak(isTest: Bool = false) {
        let now = Date()
        let settings = Prefs.breakSettings
        let isLong = !isTest && scheduler.nextIsLong(settings: settings)
        scheduler.startBreak(now: now, isLong: isLong, isTest: isTest)
        let canPostpone = scheduler.canPostpone(settings: settings)
        log("PAUSA \(isLong ? "LARGA " : "")iniciada (posponer disponible: \(canPostpone), posposiciones usadas: \(scheduler.postponesUsed))")
        breakProcess = launchHelper([Helper.breakArg,
                                     Helper.startedArg, String(now.timeIntervalSince1970),
                                     Helper.longArg, isLong ? "1" : "0",
                                     Helper.canPostponeArg, canPostpone ? "1" : "0"]) { [weak self] code in
            self?.breakHelperFinished(code: code)
        }
        if let breakProcess {
            closeIfStuck(breakProcess, after: settings.length(isLong: isLong) + Self.breakMargin)
        } else {
            // Si la ayudante no arranca, no dejar la app atascada «en pausa».
            scheduler.endBreak(now: Date(), settings: settings)
        }
    }

    /// Lo que puede tardar de más una pausa normal: abrirse, «¡Listo!», desvanecerse y el sonido final.
    private static let breakMargin: TimeInterval = 15

    /// La pausa larga que ya terminó y sigue en pantalla a propósito, hasta que se pulse «Volver».
    private var waitingForReturn: pid_t?

    /// Si la pausa se queda pegada, la cierra para que no siga tapando la pantalla.
    /// El plazo no corre mientras el Mac está en reposo.
    private func closeIfStuck(_ process: Process, after seconds: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard process.isRunning, self?.waitingForReturn != process.processIdentifier else { return }
            log("La pausa no se cerró a tiempo: se cierra a la fuerza")
            kill(process.processIdentifier, SIGKILL) // un proceso pegado puede no atender un cierre normal
        }
    }

    private func breakHelperFinished(code: Int32) {
        breakProcess = nil
        waitingForReturn = nil
        if let settings = Helper.postponeSettings(code), scheduler.postpone(now: Date(), settings: settings) {
            log("POSPUESTA \(Int(settings.postponeSeconds)) s (usadas: \(scheduler.postponesUsed)/\(settings.postponeLimit))")
        } else {
            scheduler.endBreak(now: Date(), settings: Prefs.breakSettings)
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
            // Si se cayó o la cerró macOS, el código es el número de la señal: no es algo que se haya elegido.
            let code = proc.terminationReason == .exit ? proc.terminationStatus : Helper.exitCrashed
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
        statusItem.button?.image = Self.menuBarIcon()
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusItemClicked)
        statusItem.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    /// Faro en una sola tinta; macOS le pone el color de la barra.
    /// Los ajustes toman el color del paisaje, salvo que se haya elegido un color de acento en los Ajustes del Sistema.
    /// macOS lo lee al arrancar cada programa: si se cambia de paisaje, se ve la próxima vez que se abran.
    private static var accentArguments: [String] {
        let key = "AppleAccentColor"
        return UserDefaults.standard.object(forKey: key) == nil ? ["-" + key, String(Palette.current.nearestAccent)] : []
    }

    static func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            func shape(_ points: [(CGFloat, CGFloat)]) {
                let p = NSBezierPath()
                for (i, q) in points.enumerated() {
                    if i == 0 { p.move(to: NSPoint(x: q.0, y: q.1)) } else { p.line(to: NSPoint(x: q.0, y: q.1)) }
                }
                p.close()
                p.fill()
            }
            shape([(5.2, 1), (12.8, 1), (12.35, 4.2), (5.65, 4.2)])        // torre, en dos tramos
            shape([(5.85, 5.6), (12.15, 5.6), (11.5, 10.2), (6.5, 10.2)])
            shape([(7.4, 11.4), (10.6, 11.4), (10.6, 14), (7.4, 14)])      // linterna
            let roof = NSBezierPath()                                      // techo, redondeado como en el icono de la app
            roof.move(to: NSPoint(x: 6.4, y: 14.6))
            roof.curve(to: NSPoint(x: 11.6, y: 14.6), controlPoint1: NSPoint(x: 7.8, y: 18), controlPoint2: NSPoint(x: 10.2, y: 18))
            roof.close()
            roof.fill()
            shape([(5.8, 12.4), (5.8, 13.2), (0.8, 15), (0.8, 10.6)])      // haces de luz
            shape([(12.2, 12.4), (12.2, 13.2), (17.2, 15), (17.2, 10.6)])
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Afar"
        return image
    }

    @objc private func statusItemClicked() {
        guard menuProcess == nil, let button = statusItem.button, let window = button.window else { return }
        updateMenu()
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        var paused = false, canReset = true
        switch scheduler.status(now: Date(), settings: Prefs.breakSettings) {
        case .paused: paused = true; canReset = false
        case .outsideWorkingHours, .noMoreBreaks, .onBreak: canReset = false
        default: break
        }
        button.highlight(true)
        log("Clic en el icono")
        menuProcess = launchHelper([Helper.menuArg,
                                    Helper.xArg, String(Double(frame.minX)),
                                    Helper.yArg, String(Double(frame.minY - 4)),
                                    Helper.statusArg, statusText,
                                    Helper.pausedArg, paused ? "1" : "0",
                                    Helper.canResetArg, canReset ? "1" : "0",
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
        case .onBreak: text = L("En pausa ahora")
        case .paused(let until): text = pausedText(until)
        case .outsideWorkingHours, .noMoreBreaks:
            text = Prefs.breakSettings.nextWorkingStart(after: now).map(resumeText) ?? L("Sin horario activo")
        case .idle: text = nextBreakText(Prefs.breakSettings.frequencySeconds)
        case .waiting:
            switch Interruption.current {
            case .screenShared: text = L("En espera: pantalla compartida")
            case .fullScreen: text = L("En espera: pantalla completa")
            case .quietApp(let name): text = L("En espera: estás usando %@", name)
            case .call: text = L("En espera: llamada en curso")
            case nil: text = nextBreakText(0) // acaba de terminar lo que se esperaba: la pausa sale en unos segundos
            }
        case .countingDown(let remaining): text = nextBreakText(remaining)
        }
        statusText = text
        // Faro atenuado mientras las pausas están detenidas, para no olvidarlo.
        var stopped = false
        if case .paused = status { stopped = true }
        if let button = statusItem.button, button.appearsDisabled != stopped {
            button.appearsDisabled = stopped
            button.setAccessibilityLabel(stopped ? L("Afar, pausas detenidas") : "Afar")
        }
        updateWarning(status)
        scheduleNextTick(status)

        // Registrar solo cambios de estado (no cada segundo).
        let kind = String(describing: status).components(separatedBy: "(").first ?? ""
        if kind != lastStatus {
            lastStatus = kind
            log("Estado: \(text)")
        }
    }

    private func startBreakNow(isTest: Bool = false) {
        guard !scheduler.isOnBreak else { return }
        log(isTest ? "Pausa de prueba" : "Pausa iniciada desde el menú")
        beginBreak(isTest: isTest)
        updateMenu()
    }

    private func pauseBreaks(minutes: Int?) {
        let now = Date()
        let until = minutes.map { now.addingTimeInterval(TimeInterval($0 * 60)) }
            ?? BreakScheduler.tomorrow(after: now)
        scheduler.pause(until: until)
        Prefs.d.set(until.timeIntervalSince1970, forKey: Prefs.pausedUntil)
        log(pausedText(until))
        updateMenu()
    }

    private func resumeBreaks() {
        scheduler.resume(now: Date(), settings: Prefs.breakSettings)
        Prefs.d.removeObject(forKey: Prefs.pausedUntil)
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
            DistributedNotificationCenter.default().postNotificationName(
                Helper.commandNotification, object: Helper.showSettingsCommand, userInfo: nil, deliverImmediately: true)
            return
        }
        settingsProcess = launchHelper([Helper.settingsArg] + Self.accentArguments) { [weak self] _ in
            self?.settingsProcess = nil
            self?.tick() // aplica ya lo que se haya cambiado
        }
        updateMenu()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        breakProcess?.terminate()
        // Los ajustes se cierran solos al terminar este proceso, guardando antes lo que se estuviera escribiendo.
        menuProcess?.terminate()
        warnProcess?.terminate()
    }

    /// Órdenes que envían la ventana de ajustes y la pausa (procesos aparte).
    private func listenForCommands() {
        DistributedNotificationCenter.default().addObserver(
            forName: Helper.commandNotification, object: nil, queue: .main
        ) { [weak self] note in
            switch note.object as? String {
            case Helper.testBreakCommand: self?.startBreakNow(isTest: true)
            case Helper.waitingForReturnCommand: self?.waitingForReturn = self?.breakProcess?.processIdentifier
            default: break
            }
        }
    }

    /// Abrir Afar cuando ya está funcionando (Finder, Spotlight) muestra los ajustes.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    /// El tiempo con el Mac en reposo también es descanso: al despertar no debe saltar una pausa atrasada.
    private func watchSleep() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sleptAt = Date()
        }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, let since = self.sleptAt else { return }
            self.sleptAt = nil
            if self.scheduler.wake(now: Date(), sleptSince: since, settings: Prefs.breakSettings) {
                log("El Mac estuvo en reposo: contador reiniciado")
            }
            self.updateMenu()
        }
    }
    private var sleptAt: Date?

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

    // MARK: - Modo de prueba (solo con `defaults write io.github.orecchiante.afar debugHooks -bool true`)

    private func installDebugHooks() {
        DistributedNotificationCenter.default().addObserver(
            forName: Helper.debugNotification, object: nil, queue: .main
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

    private func resumeText(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return L("Las pausas vuelven a las %@", timeText(date)) }
        if cal.isDateInTomorrow(date) { return L("Las pausas vuelven mañana a las %@", timeText(date)) }
        return L("Las pausas vuelven el %1$@ a las %2$@", weekdayText(date), timeText(date))
    }

    private func pausedText(_ until: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(until) { return L("Pausas detenidas hasta las %@", timeText(until)) }
        if until == cal.startOfDay(for: until), cal.isDateInTomorrow(until) { return L("Pausas detenidas hasta mañana") }
        return L("Pausas detenidas hasta el %1$@ a las %2$@", weekdayText(until), timeText(until))
    }

    /// Sin segundos: el menú no avanza mientras está abierto.
    private func nextBreakText(_ seconds: TimeInterval) -> String {
        let isLong = scheduler.nextIsLong(settings: Prefs.breakSettings)
        if seconds < 60 { return L(isLong ? "Próxima pausa larga en menos de 1 min" : "Próxima pausa en menos de 1 min") }
        return L(isLong ? "Próxima pausa larga en %lld min" : "Próxima pausa en %lld min", Int((seconds / 60).rounded(.up)))
    }
}
