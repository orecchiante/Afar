import AppKit
import ServiceManagement
import UniformTypeIdentifiers
import AfarCore

/// Ventana de ajustes hecha con AppKit, con cuatro pestañas: Pausas, Interrupciones, Apariencia y General.
/// Cada cambio se guarda al momento en UserDefaults.
final class SettingsWindowController: NSObject, NSWindowDelegate, NSTextFieldDelegate, NSMenuDelegate {
    var onTestBreak: (() -> Void)?
    var onTestSound: (() -> Void)?
    var onClose: (() -> Void)?
    private var iconSave: DispatchWorkItem?

    private var window: NSWindow?
    private weak var quietAppsMenu: NSMenu?
    private var bindings: [ObjectIdentifier: (NSControl) -> Void] = [:]
    private var refreshers: [() -> Void] = []
    /// Mientras se construye una pestaña no se cambia el alto de la ventana: se ajusta al mostrarla.
    private var isBuildingPage = false
    private let d = UserDefaults.standard
    private static let contentWidth: CGFloat = 460
    private static let pageWidth = contentWidth + 40 // con los márgenes

    /// Abre la ventana o, si ya existe, la trae delante (aunque esté minimizada o en otro escritorio).
    func show() {
        if window == nil { build() }
        guard let window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    /// Guarda el campo que se esté escribiendo, aunque no se haya pulsado Intro.
    func commitEditing() { window?.makeFirstResponder(nil) }

    /// El Dock cambia al momento; el icono guardado espera a que se termine de elegir el color.
    private func updateIcon() {
        AppIcon.showInDock()
        iconSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveIconIfPending() }
        iconSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func saveIconIfPending() {
        guard iconSave != nil else { return }
        iconSave = nil
        AppIcon.save()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        commitEditing()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() }
        DispatchQueue.main.async { [weak self] in self?.onClose?() }
    }

    /// Solo para pruebas: «type:999» escribe en el primer campo sin pulsar Intro; también minimiza y cierra.
    func debug(_ command: String) {
        func find<V: NSView>(_: V.Type, where matches: (V) -> Bool = { _ in true }) -> V? {
            func search(_ v: NSView) -> V? {
                if let v = v as? V, matches(v) { return v }
                for sub in v.subviews { if let found = search(sub) { return found } }
                return nil
            }
            return window?.contentView.flatMap(search)
        }
        if let pane = ["pausas", "interrupciones", "appearance", "general"].firstIndex(of: command) {
            (window?.contentViewController as? NSTabViewController)?.selectedTabViewItemIndex = pane
        } else if command.hasPrefix("type:") {
            guard let field = find(NSTextField.self, where: \.isEditable) else { return }
            window?.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
            field.currentEditor()?.insertText(String(command.dropFirst(5)))
        } else if command.hasPrefix("height:"), let w = window, let h = Double(command.dropFirst(7)) {
            w.setFrame(NSRect(x: w.frame.minX, y: w.frame.maxY - h, width: w.frame.width, height: h), display: true)
        } else if command == "retina", let w = window, let area = NSScreen.screens.first(where: { $0.backingScaleFactor > 1 })?.visibleFrame {
            w.setFrameTopLeftPoint(NSPoint(x: area.minX + 60, y: area.maxY)) // para capturar con más detalle
        } else if command == "bottom" {
            if let s = find(NSScrollView.self), let page = s.documentView { page.scroll(NSPoint(x: 0, y: page.frame.height)) }
        } else if command == "size", let w = window {
            log("DEBUG tamaño \(w.frame) visible \(w.screen?.visibleFrame ?? .zero) mín \(w.contentMinSize) máx \(w.contentMaxSize) ajustable \(w.styleMask.contains(.resizable))")
        } else if command.hasPrefix("row:") {
            // Un clic de verdad en el nombre de una fila.
            guard let w = window, let f = find(NSTextField.self, where: { $0.stringValue == command.dropFirst(4) }) else { return }
            let point = f.convert(NSPoint(x: f.bounds.midX, y: f.bounds.midY), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                w.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
            }
        } else if command.hasPrefix("press:") {
            find(NSButton.self) { $0.title == command.dropFirst(6) }?.performClick(nil)
        } else if command.hasPrefix("up:") || command.hasPrefix("down:") {
            // Las flechas de un campo numérico.
            let up = command.hasPrefix("up:"), name = String(command.dropFirst(up ? 3 : 5))
            guard let s = find(NSStepper.self, where: { $0.accessibilityLabel() == name }) else { return }
            s.doubleValue += up ? s.increment : -s.increment
            s.sendAction(s.action, to: s.target)
        } else if command == "fits" {
            // Textos que no caben en su sitio (para revisar las traducciones).
            func all(_ v: NSView) -> [NSTextField] { (v as? NSTextField).map { [$0] } ?? v.subviews.flatMap(all) }
            let cut = (window?.contentView.map(all) ?? []).filter { !$0.isEditable && $0.intrinsicContentSize.width > $0.frame.width + 1 }
            log("DEBUG textos cortados: \(cut.map(\.stringValue)) ancho \(window?.frame.width ?? 0)")
        } else if command.hasPrefix("quiet:") {
            addQuietApps([String(command.dropFirst(6))])
        } else if command == "unquiet" {
            quietApps = []
        } else if command == "minimize" {
            window?.miniaturize(nil)
        } else if command == "close" {
            window?.performClose(nil)
        } else if command == "visible" {
            log("DEBUG ajustes: visible \(window?.isVisible ?? false), minimizada \(window?.isMiniaturized ?? false)")
        }
    }

    // MARK: - Construcción

    private func build() {
        let tabs = SettingsTabs()
        tabs.tabStyle = .toolbar
        tabs.addTabViewItem(tab(L("Pausas"), symbol: "timer") { [unowned self] in breaksPage() })
        tabs.addTabViewItem(tab(L("Interrupciones"), symbol: "hourglass") { [unowned self] in interruptionsPage() })
        tabs.addTabViewItem(tab(L("Apariencia"), symbol: "paintpalette") { [unowned self] in appearancePage() })
        tabs.addTabViewItem(tab(L("General"), symbol: "gearshape") { [unowned self] in generalPage() })

        let last = d.integer(forKey: Prefs.settingsPane)
        if tabs.tabViewItems.indices.contains(last) { tabs.selectedTabViewItemIndex = last }

        let w = SettingsWindow(contentViewController: tabs)
        w.colorSpace = .sRGB // el de todos los colores de Afar: sin esto se preparan tablas para convertirlos al de la pantalla
        // Como en los ajustes de cualquier app de Mac, los botones amarillo y verde van atenuados.
        w.styleMask = [.titled, .closable, .resizable]
        w.standardWindowButton(.zoomButton)?.isEnabled = false
        w.toolbarStyle = .preference
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenNone]
        w.isReleasedWhenClosed = false
        w.delegate = self
        window = w
        AppIcon.showInDock(opening: true)
        (tabs.tabViewItems[tabs.selectedTabViewItemIndex].viewController as? PageController)?.fillIfNeeded()
        w.layoutIfNeeded()
        fitToScreen()
        w.center()
        fitToScreen()
        tabs.onSelect = { [weak self, weak tabs] in
            if let tabs { self?.d.set(tabs.selectedTabViewItemIndex, forKey: Prefs.settingsPane) }
            self?.fitToScreen()
        }
        // Al cambiar de resolución, conectar un monitor o mover el Dock.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) {
            [weak self] _ in self?.fitToScreen()
        }
        w.initialFirstResponder = nil
    }

    /// Da a la ventana el alto de la pestaña abierta, sin pasar nunca del espacio libre entre la barra de menús y el Dock.
    /// Lo que no quepa se ve desplazando. El ancho es fijo; el alto se puede cambiar a mano.
    private func fitToScreen() {
        guard !isBuildingPage, let window, let content = window.contentView,
              let tabs = window.contentViewController as? NSTabViewController,
              let scroll = tabs.tabViewItems[tabs.selectedTabViewItemIndex].viewController?.view as? NSScrollView,
              let page = scroll.documentView,
              var area = (window.screen ?? NSScreen.main)?.visibleFrame.insetBy(dx: 0, dy: 8) else { return }
        let limit = Prefs.d.double(forKey: Prefs.debugScreenHeight)
        if limit > 0 { area = NSRect(x: area.minX, y: area.maxY - limit, width: area.width, height: limit) }
        let full = page.fittingSize.height
        window.contentMinSize = NSSize(width: Self.pageWidth, height: min(full, 260))
        window.contentMaxSize = NSSize(width: Self.pageWidth, height: full)
        var frame = window.frame
        let top = min(frame.maxY, area.maxY)
        frame.size.width = Self.pageWidth
        frame.size.height = min(full + frame.height - content.frame.height, area.height)
        frame.origin.y = max(top - frame.height, area.minY)
        window.setFrame(frame, display: true, animate: window.isVisible)
        page.scroll(.zero)
        scroll.flashScrollers() // señal de que hay más abajo
    }

    /// Cada pestaña se construye al abrirla: las que no se miran no gastan memoria.
    private func tab(_ title: String, symbol: String, _ sections: @escaping () -> [NSView]) -> NSTabViewItem {
        let vc = PageController { [unowned self] scroll in
            isBuildingPage = true
            defer { isBuildingPage = false }
            let old = refreshers.count
            fill(scroll, with: sections())
            refreshers[old...].forEach { $0() }
        }
        vc.title = title
        let item = NSTabViewItem(viewController: vc)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        return item
    }

    private func fill(_ scroll: NSScrollView, with sections: [NSView]) {
        let stack = NSStackView(views: sections)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        let container = PageView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
        ] + sections.map { $0.widthAnchor.constraint(equalToConstant: Self.contentWidth) })
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay // no le quita ancho al contenido
        scroll.verticalScrollElasticity = .none
        scroll.documentView = container
        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            container.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            container.widthAnchor.constraint(equalToConstant: Self.pageWidth),
        ])
    }

    private func breaksPage() -> [NSView] {
        let hours = toggle(Prefs.workingHoursEnabled, label: L("Solo dentro de un horario"))
        let from = timePicker(Prefs.workFromMinutes, label: L("Desde"))
        let to = timePicker(Prefs.workToMinutes, label: L("Hasta"))
        let days = daysControl()
        let hoursRow = row(L("Horas"), hstack([from, label(L("a")), to])), daysRow = row(L("Días"), days)
        reveal([hoursRow, daysRow], when: hours)

        let long = toggle(Prefs.longBreakEnabled, label: L("Pausa larga"))
        // Qué hace, a la vista también cuando está apagada.
        let longDetail = label("")
        let every = number(Prefs.longBreakEvery, label: L("Una pausa larga cada"), scale: 1, range: 2...12, unit: { L("%lld pausas", $0) }, isInt: true)
        let length = number(Prefs.longBreakSeconds, label: L("Duración de la pausa larga"), scale: 60, range: 1...30, unit: { L("%lld minutos", $0) })
        let everyRow = row(L("Una pausa larga cada"), every), lengthRow = row(L("Duración de la pausa larga"), length)
        let stays = toggle(Prefs.longBreakStays, label: L("Mantenerla hasta que vuelva"))
        let staysRow = row(L("Mantenerla hasta que vuelva"), stays)
        let longNote = noteLabel(L("Para levantarte y moverte un poco. Si la mantienes, sigue en pantalla hasta que pulses «Volver»."))
        let rhythm = titled(L("Ritmo"), "timer", section([
            row(L("Una pausa cada"), number(Prefs.frequencySeconds, label: L("Una pausa cada"), scale: 60, range: 1...180, step: 5, unit: { L("%lld minutos", $0) })),
            row(L("Duración de la pausa"), number(Prefs.breakLengthSeconds, label: L("Duración de la pausa"), scale: 1, range: 5...600, step: 5, unit: { L("%lld segundos", $0) })),
            row(L("Pausa larga"), long, detail: longDetail),
            everyRow,
            lengthRow,
            staysRow,
        ]), note: longNote)
        reveal([everyRow, lengthRow, staysRow, longNote], when: long)
        refreshers.append { [d] in
            longDetail.stringValue = L("Cada %@, una de %@", L("%lld pausas", max(2, d.integer(forKey: Prefs.longBreakEvery))),
                                       Self.short((d.double(forKey: Prefs.longBreakSeconds) / 60).rounded(), .minutes))
            long.setAccessibilityHelp(longDetail.stringValue)
        }

        return [
            summary(),
            rhythm,
            strictnessSection(),
            section(L("Horario"), "clock.fill", [
                row(L("Solo dentro de un horario"), hours),
                hoursRow,
                daysRow,
            ]),
        ]
    }

    /// El paisaje de ahora con lo elegido en una frase, que cambia al momento, y un botón para verlo de verdad.
    private func summary() -> NSView {
        let card = NSView(), scene = LandscapeView(palette: .current)
        scene.isMirrored = NSApp.userInterfaceLayoutDirection == .rightToLeft // la loma oscura, siempre bajo el texto
        card.wantsLayer = true
        card.layer?.cornerRadius = 12
        card.layer?.cornerCurve = .continuous
        card.layer?.masksToBounds = true
        let rhythm = label(""), hours = label(""), test = testButton(CreamButton())
        rhythm.font = .systemFont(ofSize: 17, weight: .semibold)
        hours.font = .systemFont(ofSize: 13)
        for l in [rhythm, hours] { l.textColor = .white; l.lineBreakMode = .byTruncatingTail }
        let text = NSStackView(views: [rhythm, hours])
        test.attributedTitle = NSAttributedString(string: test.title, attributes: [
            .foregroundColor: NSColor(hex: "#241016"), .font: NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .medium)])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 2
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        test.setContentCompressionResistancePriority(.required, for: .horizontal)
        for v in [scene, text, test] { v.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(v) }
        NSLayoutConstraint.activate([
            card.heightAnchor.constraint(equalToConstant: 112),
            // Más alto que la tarjeta: se ve la franja del horizonte, y la loma oscura queda bajo el texto.
            scene.heightAnchor.constraint(equalToConstant: 180),
            scene.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: 6),
            scene.leadingAnchor.constraint(equalTo: card.leadingAnchor), scene.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            text.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            text.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -11),
            test.leadingAnchor.constraint(greaterThanOrEqualTo: text.trailingAnchor, constant: 12),
            test.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            test.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
        ])
        var shown = ""
        refreshers.append { [weak self, d] in
            let length = d.double(forKey: Prefs.breakLengthSeconds), exact = length.truncatingRemainder(dividingBy: 60) == 0
            rhythm.stringValue = L("Cada %@, %@ de descanso", Self.short((d.double(forKey: Prefs.frequencySeconds) / 60).rounded(), .minutes),
                                   exact ? Self.short(length / 60, .minutes) : Self.short(length, .seconds))
            hours.stringValue = self?.scheduleText ?? ""
            hours.isHidden = hours.stringValue.isEmpty
            let key = [Prefs.landscape].compactMap(d.string) + [Palette.current.sky.hexString]
            guard shown != key.joined() else { return }
            shown = key.joined()
            scene.palette = .current
            // Con el sol o la luna dentro de la franja que se ve.
            scene.setProgress([.coast: 0.66, .mountains: 0.18, .desert: 0.25][Palette.current.scene] ?? 0.35)
        }
        return card
    }

    /// Una hora guardada en minutos desde medianoche, en el día de hoy.
    private func time(_ key: String) -> Date {
        let m = d.integer(forKey: key) % 1440
        return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
    }

    /// «Lu Ma Mi · 10:00–23:00», o nada si no hay horario.
    private var scheduleText: String {
        guard d.bool(forKey: Prefs.workingHoursEnabled) else { return "" }
        let calendar = Calendar.current, active = d.string(forKey: Prefs.workDays) ?? ""
        let days = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 }.filter { active.contains(String($0 + 1)) }
        if days.isEmpty { return L("Sin horario activo") }
        let times = [Prefs.workFromMinutes, Prefs.workToMinutes].map { timeText(time($0)) }.joined(separator: "–")
        return days.count == 7 ? times : days.map { Self.dayName(calendar.shortStandaloneWeekdaySymbols[$0]) }.joined(separator: " ") + " · " + times
    }

    /// «5 min».
    private static func short(_ value: Double, _ unit: UnitDuration) -> String {
        Measurement(value: value, unit: unit).formatted(.measurement(width: .abbreviated, usage: .asProvided))
    }

    private func testButton(_ test: NSButton = NSButton()) -> NSButton {
        test.title = L("Probar pausa")
        test.bezelStyle = .rounded
        bind(test) { [weak self] _ in
            self?.commitEditing()
            self?.onTestBreak?()
        }
        return test
    }

    /// Cuánto se deja posponer la pausa, con una tarjeta para cada caso.
    private func strictnessSection() -> NSView {
        let choices = [(5, L("Flexible")), (1, L("Equilibrada")), (0, L("Firme"))].map { limit, name in
            let c = StrictnessChoice(limit: limit, name: name)
            // Quien ya permitía dos, tres o cuatro veces conserva su número al volver a pulsar «Flexible».
            bind(c) { [d] _ in if limit <= 1 || d.integer(forKey: Prefs.postponeLimit) <= 1 { d.set(limit, forKey: Prefs.postponeLimit) } }
            return c
        }
        let cards = NSStackView(views: choices)
        cards.distribution = .fillEqually
        cards.spacing = 10
        cards.setAccessibilityElement(true)
        cards.setAccessibilityRole(.radioGroup)
        cards.setAccessibilityLabel(L("Al llegar la pausa"))
        let time = section([row(L("Posponer por"), number(Prefs.postponeSeconds, label: L("Posponer por"), scale: 60, range: 1...30, unit: { L("%lld minutos", $0) }))])
        let content = NSStackView(views: [cards, time])
        content.orientation = .vertical
        content.spacing = 10
        for v in [cards, time] { v.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true }
        refreshers.append { [weak self, d] in
            let limit = d.integer(forKey: Prefs.postponeLimit)
            for c in choices {
                c.state = c.limit == (limit > 1 ? 5 : limit) ? .on : .off // «Flexible» es más de una vez
                let times = c.limit > 1 && limit > 1 ? limit : c.limit
                c.update(palette: .current, times: times, detail: times == 0 ? L("Sin posponer") : times == 1 ? L("Posponer una vez")
                         : L("Posponer hasta %@", L("%lld veces", times)))
            }
            guard time.isHidden != (limit == 0) else { return }
            time.isHidden = limit == 0
            self?.fitToScreen()
        }
        return titled(L("Al llegar la pausa"), "hand.raised.fill", content,
                      note: L("Siempre puedes salir: si no puedes posponer, mantén pulsado esc dos segundos."))
    }

    /// Cuándo avisar, cuándo esperar y qué cuenta como ausencia.
    private func interruptionsPage() -> [NSView] {
        let idle = toggle(Prefs.idleResetEnabled, label: L("Reiniciar el contador si no uso el Mac"))
        let idleTime = number(Prefs.idleResetSeconds, label: L("Tiempo sin usarlo"), scale: 60, range: 1...60, unit: { L("%lld minutos", $0) })
        let idleRow = row(L("Después de"), idleTime)
        reveal([idleRow], when: idle)

        func option(_ title: String, _ key: String) -> NSView { row(title, toggle(key, label: title)) }
        return [
            section(L("Antes de la pausa"), "bell.fill", [option(L("Avisar 10 segundos antes"), Prefs.warnBefore)]),
            section(L("Retrasar la pausa"), "hourglass", note: L("Trabajar a pantalla completa no retrasa la pausa. Afar no escucha, no mira ni sabe qué escribes: solo consulta si el micrófono o la captura están en uso, si una app ocupa toda la pantalla o la mantiene encendida, y cuándo pulsaste la última tecla."), [
                option(L("Durante llamadas o al compartir pantalla"), Prefs.waitWhileBusy),
                option(L("Durante videos, juegos o presentaciones a pantalla completa"), Prefs.waitFullScreen),
                option(L("Mientras escribo, hasta 1 minuto"), Prefs.waitTyping),
            ]),
            quietAppsSection(),
            section(L("Inactividad"), "moon.zzz.fill", note: L("Si llevas unos minutos fuera cuando toca una pausa, cuenta como hecha. Ver un video no es una ausencia."), [
                row(L("Reiniciar el contador si no uso el Mac"), idle),
                idleRow,
            ]),
        ]
    }

    // MARK: - Apps en las que no interrumpir

    /// Una fila por app elegida y, al final, el menú para agregar otra.
    private func quietAppsSection() -> NSView {
        let list = NSStackView()
        list.orientation = .vertical
        list.spacing = 0
        let add = NSPopUpButton(frame: .zero, pullsDown: true)
        add.setAccessibilityLabel(L("Agregar una app"))
        add.menu?.delegate = self
        quietAppsMenu = add.menu
        add.addItem(withTitle: L("Elegir")) // lo que muestra el botón; las apps y sus iconos se buscan al abrir el menú

        var shown: [String]?
        refreshers.append { [weak self] in
            guard let self, shown != self.quietApps else { return }
            let isFirst = shown == nil
            shown = self.quietApps
            list.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for id in self.quietApps {
                let (r, line) = (self.quietAppRow(id), NSBox())
                line.boxType = .separator
                for v in [r, line] { list.addArrangedSubview(v) }
                r.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true
                line.widthAnchor.constraint(equalTo: list.widthAnchor, constant: -28).isActive = true
            }
            list.isHidden = self.quietApps.isEmpty
            if !isFirst { self.fitToScreen() }
        }
        let card = CardView(), stack = NSStackView(views: [list, row(L("Agregar una app"), add)])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor), stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor), stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        ] + stack.arrangedSubviews.map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
        return titled(L("Apps en las que no interrumpir"), "macwindow", card,
                      note: L("La pausa espera mientras una de ellas es la app que estás usando. Sirve, por ejemplo, para clases en línea."))
    }

    private var quietApps: [String] {
        get { d.stringArray(forKey: Prefs.quietApps) ?? [] }
        set { d.set(newValue, forKey: Prefs.quietApps); refreshers.forEach { $0() } }
    }

    private static func appInfo(_ id: String) -> (name: String, icon: NSImage) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
            return (id, NSWorkspace.shared.icon(for: .applicationBundle)) // ya no está instalada
        }
        return (FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""),
                NSWorkspace.shared.icon(forFile: url.path))
    }

    private func quietAppRow(_ id: String) -> NSView {
        let app = Self.appInfo(id)
        let remove = SmallIconButton(image: NSImage(systemSymbolName: "minus.circle.fill", accessibilityDescription: nil)!, target: nil, action: nil)
        remove.isBordered = false
        NSLayoutConstraint.activate([remove.widthAnchor.constraint(equalToConstant: 15), remove.heightAnchor.constraint(equalToConstant: 15)])
        remove.contentTintColor = .secondaryLabelColor
        remove.toolTip = L("Quitar %@", app.name)
        remove.setAccessibilityLabel(L("Quitar %@", app.name))
        remove.identifier = NSUserInterfaceItemIdentifier(id)
        remove.target = self
        remove.action = #selector(removeQuietApp(_:))
        return row(app.name, remove, icon: app.icon)
    }

    @objc private func removeQuietApp(_ sender: NSButton) {
        quietApps.removeAll { $0 == sender.identifier?.rawValue }
    }

    /// Las apps abiertas, que suelen ser las que se buscan, y «Otra app…» para elegir entre todas.
    private func fillQuietAppsMenu() {
        guard let menu = quietAppsMenu else { return }
        menu.removeAllItems()
        menu.addItem(withTitle: L("Elegir"), action: nil, keyEquivalent: "") // lo que muestra el botón
        let chosen = quietApps + [Bundle.main.bundleIdentifier ?? ""]
        let ids = Set(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleIdentifier))
        let apps = ids.subtracting(chosen).map { ($0, Self.appInfo($0)) }
            .sorted { $0.1.name.localizedStandardCompare($1.1.name) == .orderedAscending }
        for (id, app) in apps {
            let item = menu.addItem(withTitle: app.name, action: #selector(addQuietApp(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.image = app.icon
            item.image?.size = NSSize(width: 16, height: 16)
        }
        if !apps.isEmpty { menu.addItem(.separator()) }
        menu.addItem(withTitle: L("Otra app…"), action: #selector(chooseQuietApp), keyEquivalent: "").target = self
    }

    func menuNeedsUpdate(_ menu: NSMenu) { if menu === quietAppsMenu { fillQuietAppsMenu() } }

    @objc private func addQuietApp(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { addQuietApps([id]) }
    }

    @objc private func chooseQuietApp() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = L("Agregar")
        panel.beginSheetModal(for: window) { [weak self] answer in
            if answer == .OK { self?.addQuietApps(panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }) }
        }
    }

    private func addQuietApps(_ ids: [String]) {
        let new = ids.filter { !quietApps.contains($0) && $0 != Bundle.main.bundleIdentifier }
        if !new.isEmpty { quietApps += new }
    }

    /// Lo que es de la app y no de las pausas.
    private func generalPage() -> [NSView] {
        let version = label(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
        version.textColor = .quietText
        version.isSelectable = true

        return [
            section(L("Inicio"), "power", [row(L("Abrir al iniciar sesión"), loginToggle())]),
            section(L("Acerca de Afar"), "info", [row(L("Versión"), version)]),
        ]
    }

    private func appearancePage() -> [NSView] {
        let sound = toggle(Prefs.soundEnabled, label: L("Sonar al empezar y al terminar"))
        let picker = soundPicker()
        let listen = NSButton(image: NSImage(systemSymbolName: "play.fill", accessibilityDescription: L("Escuchar"))!, target: nil, action: nil)
        listen.bezelStyle = .circular
        listen.toolTip = L("Escuchar")
        bind(listen) { [weak self] _ in self?.onTestSound?() }
        let volume = NSSlider(value: 0.5, minValue: 0, maxValue: 1, target: nil, action: nil)
        volume.widthAnchor.constraint(equalToConstant: 200).isActive = true
        volume.setAccessibilityLabel(L("Volumen"))
        bind(volume) { [d] in d.set(($0 as! NSSlider).doubleValue, forKey: Prefs.soundVolume) }
        refreshers.append { [d] in volume.doubleValue = d.double(forKey: Prefs.soundVolume) }
        let soundRow = row(L("Tono"), hstack([picker, listen])), volumeRow = row(L("Volumen"), volume)
        reveal([soundRow, volumeRow], when: sound)

        let vary = toggle(Prefs.varyText, label: L("Ir cambiando el texto"))
        let title = textField(Prefs.breakTitle, label: L("Título")), message = textField(Prefs.breakMessage, label: L("Mensaje"))
        let titleRow = row(L("Título"), title), messageRow = row(L("Mensaje"), message)
        reveal([titleRow, messageRow], when: vary, isOn: false)

        return [
            landscapeSection(),
            section(L("Texto de la pausa"), "textformat", note: L("Una idea distinta en cada pausa. Apágalo para escribir la tuya."), [
                row(L("Ir cambiando el texto"), vary),
                titleRow,
                messageRow,
            ]),
            section(L("Sonido"), "speaker.wave.2.fill", [
                row(L("Sonar al empezar y al terminar"), sound),
                soundRow,
                volumeRow,
            ]),
            hstack([NSView(), testButton()]),
        ]
    }

    // MARK: - Estructura

    /// Título, tarjeta redondeada con sus filas y, si hace falta, una nota debajo.
    private func section(_ title: String, _ symbol: String, note: String? = nil, _ rows: [NSView]) -> NSStackView {
        titled(title, symbol, section(rows), note: note)
    }

    private func section(_ rows: [NSView]) -> NSView {
        let card = CardView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        for (i, r) in rows.enumerated() {
            if i > 0 {
                let line = NSBox()
                line.boxType = .separator
                stack.addArrangedSubview(line)
                line.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
            }
            stack.addArrangedSubview(r)
            r.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor), stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor), stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        ])
        return card
    }

    private func titled(_ title: String, _ symbol: String, _ content: NSView, note: String?) -> NSStackView {
        titled(title, symbol, content, note: note.map(noteLabel))
    }

    private func noteLabel(_ text: String) -> NSTextField {
        let n = NSTextField(wrappingLabelWithString: text)
        n.isSelectable = false
        n.preferredMaxLayoutWidth = Self.contentWidth
        n.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        n.textColor = .quietText
        return n
    }

    private func titled(_ title: String, _ symbol: String, _ content: NSView, note: NSTextField?) -> NSStackView {
        let l = label(title)
        l.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let badge = SectionBadge(symbol)
        refreshers.append { badge.needsDisplay = true } // sigue al paisaje elegido
        let all = NSStackView(views: [hstack([badge, l]), content])
        all.orientation = .vertical
        all.alignment = .leading
        all.spacing = 8
        content.widthAnchor.constraint(equalTo: all.widthAnchor).isActive = true
        if let note { all.addArrangedSubview(note) }
        return all
    }

    private func row(_ title: String, _ control: NSView, icon: NSImage? = nil, detail: NSTextField? = nil) -> NSView {
        let r = RowView(toggle: control as? NSSwitch)
        let name = label(title)
        var l: NSView = name
        if let detail {
            detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            detail.textColor = .quietText
            let both = NSStackView(views: [name, detail])
            both.orientation = .vertical
            both.alignment = .leading
            both.spacing = 1
            l = both
        }
        for v in [l, control] { v.translatesAutoresizingMaskIntoConstraints = false; r.addSubview(v) }
        NSLayoutConstraint.activate([
            r.heightAnchor.constraint(equalToConstant: detail == nil ? 36 : 48),
            l.leadingAnchor.constraint(equalTo: r.leadingAnchor, constant: icon == nil ? 14 : 42),
            l.centerYAnchor.constraint(equalTo: r.centerYAnchor),
            control.trailingAnchor.constraint(equalTo: r.trailingAnchor, constant: -14),
            control.centerYAnchor.constraint(equalTo: r.centerYAnchor),
            control.leadingAnchor.constraint(greaterThanOrEqualTo: l.trailingAnchor, constant: 12),
        ])
        if let icon {
            let image = NSImageView(image: icon)
            image.translatesAutoresizingMaskIntoConstraints = false
            r.addSubview(image)
            NSLayoutConstraint.activate([
                image.widthAnchor.constraint(equalToConstant: 20), image.heightAnchor.constraint(equalToConstant: 20),
                image.leadingAnchor.constraint(equalTo: r.leadingAnchor, constant: 14), image.centerYAnchor.constraint(equalTo: r.centerYAnchor),
            ])
        }
        return r
    }

    private func label(_ s: String) -> NSTextField { NSTextField(labelWithString: s) }

    private func hstack(_ views: [NSView]) -> NSStackView {
        let s = NSStackView(views: views)
        s.spacing = 8
        s.alignment = .centerY
        return s
    }

    // MARK: - Enlace con los ajustes

    private func bind(_ control: NSControl, _ handler: @escaping (NSControl) -> Void) {
        bindings[ObjectIdentifier(control)] = handler
        control.target = self
        control.action = #selector(changed(_:))
    }

    @objc private func changed(_ sender: NSControl) {
        bindings[ObjectIdentifier(sender)]?(sender)
        refreshers.forEach { $0() }
    }

    /// Muestra las vistas solo si el interruptor está como corresponde. Con cada fila se va la línea que la separa de la anterior.
    private func reveal(_ views: [NSView], when toggle: NSSwitch, isOn: Bool = true) {
        refreshers.append { [weak self] in
            let hide = (toggle.state == .on) != isOn
            guard views.contains(where: { $0.isHidden != hide }) else { return }
            for view in views {
                view.isHidden = hide
                let all = (view.superview as? NSStackView)?.arrangedSubviews ?? []
                if let i = all.firstIndex(of: view), i > 0, all[i - 1] is NSBox { all[i - 1].isHidden = hide }
            }
            self?.fitToScreen()
        }
    }

    // MARK: - Controles

    /// Campo numérico con flechas. `scale` convierte la unidad mostrada a la guardada (minutos → segundos).
    private func number(_ key: String, label name: String, scale: Double, range: ClosedRange<Int>, step: Int = 1,
                        unit: @escaping (Int) -> String, isInt: Bool = false) -> NSView {
        let field = NSTextField()
        field.alignment = NSApp.userInterfaceLayoutDirection == .rightToLeft ? .left : .right
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.cell?.sendsActionOnEndEditing = true // guardar también al salir del campo, no solo con Intro
        field.setAccessibilityLabel(name)
        field.widthAnchor.constraint(equalToConstant: 36).isActive = true
        // Fuera de rango se ajusta al guardar (sin límites aquí, que solo bloquearían el campo con un pitido).
        let fmt = NumberFormatter()
        fmt.maximumFractionDigits = 0
        field.formatter = fmt
        let stepper = NSStepper()
        stepper.minValue = Double(range.lowerBound)
        stepper.maxValue = Double(range.upperBound)
        stepper.increment = Double(step)
        stepper.valueWraps = false
        stepper.setAccessibilityLabel(name)
        let unitLabel = label("")
        unitLabel.textColor = .quietText
        unitLabel.widthAnchor.constraint(equalToConstant: Self.unitWidth).isActive = true

        let read: () -> Int = { [d] in
            let stored = isInt ? Double(d.integer(forKey: key)) : d.double(forKey: key)
            return Int((stored / scale).rounded())
        }
        let write: (Int) -> Void = { [d] v in
            let v = min(max(v, range.lowerBound), range.upperBound)
            if isInt { d.set(v, forKey: key) } else { d.set(Double(v) * scale, forKey: key) }
        }
        bind(field) {
            let f = $0 as! NSTextField
            if !f.stringValue.isEmpty { write(f.integerValue) }
            f.integerValue = read()
        }
        bind(stepper) { [weak self] in
            let v = ($0 as! NSStepper).integerValue, shown = read()
            if field.currentEditor() != nil { self?.commitEditing() }
            // De 5 en 5 se va al múltiplo siguiente: de 22 a 25, no a 27. Escribiendo vale cualquier número.
            let now = read()
            if v != shown { write(v > shown ? (now / step + 1) * step : (now - 1) / step * step) }
        }
        refreshers.append {
            let v = read()
            if field.currentEditor() == nil { field.integerValue = v }
            stepper.integerValue = v
            unitLabel.stringValue = unitName(unit(v))
        }
        return hstack([FieldBox(field), unitLabel, stepper])
    }

    private func toggle(_ key: String, label name: String) -> NSSwitch {
        let s = NSSwitch()
        s.controlSize = .small
        s.setAccessibilityLabel(name)
        bind(s) { [d] in d.set(($0 as! NSSwitch).state == .on, forKey: key) }
        refreshers.append { [d] in s.state = d.bool(forKey: key) ? .on : .off }
        return s
    }

    private func loginToggle() -> NSSwitch {
        let s = NSSwitch()
        s.controlSize = .small
        s.setAccessibilityLabel(L("Abrir al iniciar sesión"))
        bind(s) { c in
            let on = (c as! NSSwitch).state == .on
            do {
                if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                log("No se pudo cambiar el inicio automático: \(error)")
            }
            // macOS puede exigir que se apruebe a mano: abrir justo esa pantalla.
            if on, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
        refreshers.append { s.state = SMAppService.mainApp.status == .enabled ? .on : .off }
        return s
    }

    private func timePicker(_ key: String, label name: String) -> NSView {
        let p = NSDatePicker()
        p.datePickerStyle = .textField
        p.datePickerElements = .hourMinute
        p.isBordered = false
        p.isBezeled = false
        p.drawsBackground = false
        p.focusRingType = .none
        p.setAccessibilityLabel(name)
        p.toolTip = L("%@ es medianoche", timeText(Calendar.current.startOfDay(for: Date())))
        bind(p) { [d] in
            let c = Calendar.current.dateComponents([.hour, .minute], from: ($0 as! NSDatePicker).dateValue)
            d.set((c.hour ?? 0) * 60 + (c.minute ?? 0), forKey: key)
        }
        refreshers.append { [weak self] in if let self { p.dateValue = self.time(key) } }
        return FieldBox(p)
    }

    /// «Lu», «Mo», «Пн»: dos letras. En portugués se repetirían, y en árabe e hindi las palabras no se cortan así.
    private static func dayName(_ short: String) -> String {
        switch Bundle.main.preferredLocalizations.first ?? "" {
        case "ar", "hi": return short
        case "pt-BR": return String(short.prefix(3)).capitalized
        default: return String(short.prefix(2)).capitalized
        }
    }

    /// El mismo ancho para todas las unidades, para que los campos queden en columna.
    private static let unitWidth: CGFloat = {
        let texts = ["%lld minutos", "%lld segundos", "%lld veces", "%lld pausas"].flatMap { key in [1, 3, 20].map { unitName(L(key, $0)) } }
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        return max(62, (texts.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0).rounded(.up) + 5)
    }()

    private func daysControl() -> NSSegmentedControl {
        // El primer día es el que usa el Mac; valores de Calendar (1 = domingo).
        let calendar = Calendar.current
        let days = (0..<7).map { i -> (Int, String) in
            let day = (calendar.firstWeekday - 1 + i) % 7
            return (day + 1, Self.dayName(calendar.shortStandaloneWeekdaySymbols[day]))
        }
        let seg = NSSegmentedControl(labels: days.map(\.1), trackingMode: .selectAny, target: nil, action: nil)
        seg.setAccessibilityLabel(L("Días"))
        bind(seg) { [d] c in
            let s = c as! NSSegmentedControl
            let on = days.indices.filter { s.isSelected(forSegment: $0) }.map { days[$0].0 }
            d.set(on.sorted().map(String.init).joined(), forKey: Prefs.workDays)
        }
        refreshers.append { [d] in
            let active = d.string(forKey: Prefs.workDays) ?? ""
            for (i, day) in days.enumerated() { seg.setSelected(active.contains(String(day.0)), forSegment: i) }
        }
        return seg
    }

    private func textField(_ key: String, label name: String) -> NSView {
        let f = NSTextField(string: d.string(forKey: key) ?? "")
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.cell?.isScrollable = true
        f.cell?.wraps = false
        f.setAccessibilityLabel(name)
        f.widthAnchor.constraint(equalToConstant: 310).isActive = true
        f.delegate = self
        f.identifier = NSUserInterfaceItemIdentifier(key)
        return FieldBox(f)
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let f = obj.object as? NSTextField, let key = f.identifier?.rawValue,
              key == Prefs.breakTitle || key == Prefs.breakMessage else { return }
        d.set(f.stringValue, forKey: key)
    }

    private func soundPicker() -> NSPopUpButton {
        let p = NSPopUpButton()
        p.setAccessibilityLabel(L("Tono"))
        func add(_ s: (id: String, name: String)) {
            p.addItem(withTitle: s.name)
            p.lastItem?.representedObject = s.id
        }
        Sounds.own.forEach(add)
        p.menu?.addItem(.sectionHeader(title: L("Del Mac")))
        Sounds.system.forEach(add)
        bind(p) { [weak self] in
            guard let id = ($0 as! NSPopUpButton).selectedItem?.representedObject as? String else { return }
            self?.d.set(id, forKey: Prefs.soundName)
            self?.onTestSound?() // se oye al elegirlo
        }
        refreshers.append { [d] in
            let id = d.string(forKey: Prefs.soundName)
            p.select(p.itemArray.first { $0.representedObject as? String == id } ?? p.itemArray.first)
        }
        return p
    }

    /// Vista previa grande y, debajo, una muestra por lugar y otra por cada versión de color del lugar elegido.
    private func landscapeSection() -> NSView {
        let preview = LandscapeView(palette: .current)
        preview.layer?.cornerRadius = 10
        preview.layer?.cornerCurve = .continuous
        preview.heightAnchor.constraint(equalToConstant: 156).isActive = true
        /// El lugar elegido; ninguno si es «Según la hora».
        func place() -> Palette.Place? {
            let id = d.string(forKey: Prefs.landscape)
            return id == Palette.automaticID ? nil : Palette.places.first { $0.id == id } ?? Palette.coast
        }

        let places = [(Palette.automaticID, L("Según la hora"))] + Palette.places.map { ($0.id, $0.name) }
        let placeSwatches = places.map { id, name in
            let s = LandscapeSwatch()
            s.show(id, name)
            bind(s) { [d] in d.set(($0 as! LandscapeSwatch).id, forKey: Prefs.landscape) }
            return s
        }
        // Todos los lugares tienen el mismo número de colores: las muestras se reutilizan.
        let colorSwatches = (0...Palette.coast.colors.count).map { _ in
            let s = LandscapeSwatch()
            bind(s) { [d] in if let p = place() { d.set(($0 as! LandscapeSwatch).id, forKey: p.colorsKey) } }
            return s
        }
        let well = NSColorWell(style: .minimal)
        well.setAccessibilityLabel(L("Color del paisaje personalizado"))
        bind(well) { [d] in
            guard let p = place() else { return }
            d.set(($0 as! NSColorWell).color.hexString, forKey: p.customKey)
            d.set(Palette.customID, forKey: p.colorsKey)
        }

        let placeRow = swatchRow(placeSwatches), colorRow = swatchRow(colorSwatches)
        // El selector de color va encima de su muestra, para no descentrar la fila al aparecer.
        well.translatesAutoresizingMaskIntoConstraints = false
        colorRow.addSubview(well)
        NSLayoutConstraint.activate([
            well.centerXAnchor.constraint(equalTo: colorSwatches.last!.centerXAnchor),
            well.centerYAnchor.constraint(equalTo: colorSwatches.last!.topAnchor, constant: 25),
        ])
        let colorBox = NSStackView(views: [label(L("Colores")), colorRow])
        colorBox.orientation = .vertical
        colorBox.alignment = .leading
        colorBox.spacing = 8
        let note = noteLabel("")

        var shown = ""
        refreshers.append { [weak self] in
            let p = place()
            for s in placeSwatches {
                s.palettes = s.id == Palette.automaticID ? DayPart.allCases.map(Palette.at) : [.named(s.id)]
                s.state = s.id == p?.id ?? Palette.automaticID ? .on : .off
            }
            if let p {
                for (s, color) in zip(colorSwatches, p.colors.map { ($0.id, $0.name) } + [(Palette.customID, L("Tu color"))]) {
                    s.show(color.0, color.1)
                    s.palettes = [p.palette(color.0)]
                    s.state = color.0 == p.chosen ? .on : .off
                }
                well.color = NSColor(hex: p.customColor)
            }
            well.isHidden = p?.chosen != Palette.customID
            let key = p.map { $0.id + $0.chosen + $0.customColor } ?? Palette.automaticID
            guard shown != key else { return } // no redibujar si no cambió
            if !shown.isEmpty { self?.updateIcon() } // al abrir la pestaña el icono ya es el que corresponde
            shown = key
            note.stringValue = p == nil
                ? L("Cordillera por la mañana, lago de día, costa al atardecer y desierto de noche. El icono de Afar no cambia.")
                : L("También cambia el icono de Afar.")
            preview.palette = .current
            preview.setProgress(preview.bestMoment)
            if colorBox.isHidden != (p == nil) {
                colorBox.isHidden = p == nil
                self?.fitToScreen()
            }
        }
        let content = NSStackView(views: [preview, placeRow, colorBox])
        content.orientation = .vertical
        content.alignment = .centerX
        content.spacing = 12
        for v in [preview, placeRow, colorBox] { v.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true }
        colorRow.widthAnchor.constraint(equalTo: colorBox.widthAnchor).isActive = true
        return titled(L("Paisaje"), "mountain.2.fill", content, note: note)
    }

    private func swatchRow(_ swatches: [LandscapeSwatch]) -> NSStackView {
        let row = NSStackView(views: swatches)
        row.distribution = .equalSpacing
        row.alignment = .top
        return row
    }
}

/// Pestañas que no dejan un campo seleccionado al cambiar.
private final class SettingsTabs: NSTabViewController {
    var onSelect: (() -> Void)?

    override func tabView(_ tabView: NSTabView, willSelect tabViewItem: NSTabViewItem?) {
        view.window?.makeFirstResponder(nil) // guarda lo que se estuviera escribiendo
        super.tabView(tabView, willSelect: tabViewItem)
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        DispatchQueue.main.async { [weak self] in
            self?.view.window?.makeFirstResponder(nil)
            self?.onSelect?()
        }
    }
}

/// No elige ningún campo al abrirse. Si lo hiciera aparecería resaltado y macOS cargaría el autorrelleno, con otra ventana oculta.
private final class SettingsWindow: NSWindow {
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool { super.makeFirstResponder(isVisible ? responder : nil) }
}

/// Pestaña que se construye justo antes de mostrarse. No sirve hacerlo en `loadView`: macOS lo llama
/// también para la primera pestaña, aunque se abra otra.
private final class PageController: NSViewController {
    private var fill: ((NSScrollView) -> Void)?
    init(fill: @escaping (NSScrollView) -> Void) {
        self.fill = fill
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() { view = NSScrollView(frame: NSRect(x: 0, y: 0, width: 500, height: 400)) }
    override func viewWillAppear() {
        super.viewWillAppear()
        fillIfNeeded()
    }
    func fillIfNeeded() {
        guard let fill, let scroll = view as? NSScrollView else { return }
        self.fill = nil
        autoreleasepool { fill(scroll) }
    }
}

/// Contenido de una pestaña. Se cuenta desde arriba, para que al desplazar empiece por el principio.
private final class PageView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Piezas dibujadas

/// Icono de 15 puntos que se puede pulsar en 28 × 28, el tamaño que recomienda Apple. El margen no cuenta al alinearlo.
private final class SmallIconButton: NSButton {
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets(top: 6.5, left: 6.5, bottom: 6.5, right: 6.5) }
}

/// Icono de una sección, sobre el color del paisaje elegido.
private final class SectionBadge: NSView {
    private let symbol: String
    init(_ symbol: String) { self.symbol = symbol; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override var intrinsicContentSize: NSSize { NSSize(width: 22, height: 22) }

    override func draw(_ dirtyRect: NSRect) {
        let color = NSColor.controlAccentColor // el mismo de los interruptores
        let shape = NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6)
        NSGradient(starting: color, ending: color.blended(withFraction: 0.18, of: .white) ?? color)?.draw(in: shape, angle: 90)
        let style = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold).applying(.init(paletteColors: [.white]))
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(style) else { return }
        image.draw(in: NSRect(x: bounds.midX - image.size.width / 2, y: bounds.midY - image.size.height / 2,
                              width: image.size.width, height: image.size.height))
    }
}

/// Fila de ajustes. Si tiene un interruptor, se puede pulsar en cualquier parte de ella.
private final class RowView: NSView {
    private weak var toggle: NSSwitch?
    init(toggle: NSSwitch?) { self.toggle = toggle; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit is NSTextField && toggle != nil ? self : hit // el nombre no se queda con el clic
    }
    override func mouseDown(with event: NSEvent) { if toggle == nil { super.mouseDown(with: event) } }
    override func mouseUp(with event: NSEvent) {
        guard let toggle else { return super.mouseUp(with: event) }
        guard toggle.isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        toggle.performClick(nil)
    }
}

private extension NSColor {
    /// Borde con «Aumentar contraste».
    static let strongLine = NSColor(name: nil) { NSColor(white: $0.isDark ? 1 : 0, alpha: 0.6) }
    /// Texto secundario. El gris de macOS se lee poco en modo claro (3:1); este pasa de 4,5:1.
    static let quietText = NSColor(name: nil) { Prefs.increasesContrast ? .labelColor : $0.isDark ? .secondaryLabelColor : NSColor(white: 0, alpha: 0.65) }
}

/// Fondo de una sección. Se adapta solo a claro y oscuro.
private final class CardView: NSView {
    override var wantsUpdateLayer: Bool { true }
    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
    required init?(coder: NSCoder) { fatalError() }
    override func updateLayer() {
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor.quaternarySystemFill.cgColor
        layer?.borderWidth = Prefs.increasesContrast ? 1 : 0
        layer?.borderColor = NSColor.strongLine.cgColor
    }
}

/// Campo con esquinas redondeadas y borde de color al escribir en él.
private final class FieldBox: NSView {
    private let field: NSControl
    private var observer: NSKeyValueObservation?
    private var focused = false { didSet { if focused != oldValue { needsDisplay = true } } }

    init(_ field: NSControl) {
        self.field = field
        super.init(frame: .zero)
        wantsLayer = true
        field.translatesAutoresizingMaskIntoConstraints = false
        addSubview(field)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
            field.centerYAnchor.constraint(equalTo: centerYAnchor),
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observer = window?.observe(\.firstResponder) { [weak self] w, _ in
            // En la siguiente vuelta: al avisar, el editor de texto todavía no sabe a qué campo pertenece.
            DispatchQueue.main.async {
                guard let self else { return }
                let r = w.firstResponder
                self.focused = r === self.field || (r as? NSText)?.delegate === self.field
            }
        }
    }

    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
        layer?.borderWidth = focused ? 2 : 1
        layer?.borderColor = (focused ? NSColor.controlAccentColor : Prefs.increasesContrast ? .strongLine : .separatorColor).cgColor
    }
}

/// Botón claro, para que destaque sobre la loma oscura. Pinta su propio fondo: el del sistema pierde el color
/// cuando la ventana queda detrás de otra, y el texto oscuro no se leería.
private final class CreamButton: NSButton {
    private static let shape = { (r: NSRect) in NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6) }
    override var isBordered: Bool { get { false } set {} }
    override var intrinsicContentSize: NSSize { NSSize(width: attributedTitle.size().width.rounded(.up) + 24, height: 24) }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { Self.shape(bounds).fill() }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(hex: isHighlighted ? "#d9cba8" : "#f6ebcf").setFill()
        Self.shape(bounds).fill()
        let size = attributedTitle.size()
        attributedTitle.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}

/// Opción con dibujo: la elegida lleva un borde. Quien hereda pone su dibujo en `scene`.
private class PictureChoice: NSButton {
    let scene: NSView
    private let radius: CGFloat
    override var state: NSControl.StateValue { didSet { needsDisplay = true } }

    init(scene: NSView, radius: CGFloat) {
        self.scene = scene
        self.radius = radius
        super.init(frame: .zero)
        setButtonType(.radio)
        wantsLayer = true
        scene.wantsLayer = true
        scene.layer?.masksToBounds = true
        scene.layer?.cornerRadius = radius - 2
        scene.layer?.cornerCurve = .continuous
    }
    required init?(coder: NSCoder) { fatalError() }

    private func outline(_ r: NSRect) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius) }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { outline(bounds).fill() }

    override func draw(_ dirtyRect: NSRect) {
        guard state == .on else { return }
        NSColor.controlAccentColor.setStroke()
        let ring = outline(scene.frame.insetBy(dx: -2, dy: -2))
        ring.lineWidth = 2
        ring.stroke()
    }
}

/// Tarjeta para elegir cuánto se deja posponer: el paisaje en pequeño, con las veces que deja.
private final class StrictnessChoice: PictureChoice {
    /// Veces que deja posponer: 0, 1 o más.
    let limit: Int
    private let landscape = LandscapeView(palette: .current)
    private let marks = NSStackView()
    private let detail = NSTextField(wrappingLabelWithString: "")
    private var drawn = ""

    init(limit: Int, name: String) {
        self.limit = limit
        super.init(scene: landscape, radius: 10)
        title = name
        marks.spacing = 4
        let caption = NSTextField(labelWithString: name)
        caption.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detail.textColor = .quietText
        for l in [caption, detail] { l.alignment = .center; l.isSelectable = false; l.setAccessibilityElement(false) }
        detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for v in [scene, marks, caption, detail] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scene.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            scene.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            scene.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            scene.heightAnchor.constraint(equalToConstant: 70),
            marks.leadingAnchor.constraint(equalTo: scene.leadingAnchor, constant: 7),
            marks.bottomAnchor.constraint(equalTo: scene.bottomAnchor, constant: -7),
            caption.topAnchor.constraint(equalTo: scene.bottomAnchor, constant: 8),
            caption.centerXAnchor.constraint(equalTo: centerXAnchor),
            detail.topAnchor.constraint(equalTo: caption.bottomAnchor, constant: 1),
            detail.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            detail.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            bottomAnchor.constraint(greaterThanOrEqualTo: caption.bottomAnchor, constant: 16),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func update(palette: Palette, times: Int, detail text: String) {
        let key = "\(palette.scene)\(palette.sky.hexString)\(palette.nearRidge.hexString)\(times)\(text)"
        guard key != drawn else { return }
        drawn = key
        detail.stringValue = text
        setAccessibilityLabel(title + ". " + text)
        landscape.palette = palette
        landscape.setProgress(landscape.bestMoment)
        marks.arrangedSubviews.forEach { $0.removeFromSuperview() }
        marks.addArrangedSubview(Self.mark(times == 0 ? nil : "×\(times)"))
    }

    /// «×5»; sin texto, un candado.
    private static func mark(_ text: String?) -> NSView {
        let content: NSView
        if let text {
            let l = NSTextField(labelWithString: text)
            l.font = .systemFont(ofSize: 14, weight: .semibold)
            l.textColor = .white
            content = l
        } else {
            let i = NSImageView(image: NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)!)
            i.symbolConfiguration = .init(pointSize: 12, weight: .semibold)
            i.contentTintColor = .white
            content = i
        }
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 12
        pill.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.24).cgColor
        content.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(content)
        NSLayoutConstraint.activate([
            pill.heightAnchor.constraint(equalToConstant: 24),
            pill.widthAnchor.constraint(equalTo: content.widthAnchor, constant: 18),
            content.centerXAnchor.constraint(equalTo: pill.centerXAnchor), content.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
        ])
        return pill
    }
}

/// Muestra pequeña de un paisaje, o de varios en franjas; la elegida lleva un borde.
private final class LandscapeSwatch: PictureChoice {
    private(set) var id = ""
    private let caption = NSTextField(labelWithString: "")
    private static let width: CGFloat = 84
    private var drawn = ""
    var palettes: [Palette] = [] {
        didSet {
            let key = palettes.map { $0.scene.rawValue + $0.sky.hexString + $0.zenith.hexString + $0.nearRidge.hexString }.joined()
            guard key != drawn else { return }
            drawn = key
            scene.layer?.contents = autoreleasepool { Self.picture(palettes) }
        }
    }

    /// Los paisajes en franjas, como imagen: a este tamaño ocupa 55 KB, y las capas de tantos paisajes a la vez, varios MB.
    /// Cada franja deja ver un trozo distinto del suyo, dibujado al tamaño de la muestra entera.
    private static func picture(_ palettes: [Palette]) -> CGImage? {
        let full = NSSize(width: width - 6, height: 44), strip = full.width / CGFloat(palettes.count), scale: CGFloat = 2
        guard let ctx = CGContext(data: nil, width: Int(full.width * scale), height: Int(full.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        for (i, palette) in palettes.enumerated() {
            let view = LandscapeView(palette: palette)
            view.frame.size = full
            view.setProgress(palette.scene == .coast ? 0 : view.bestMoment)
            ctx.saveGState()
            ctx.clip(to: CGRect(x: strip * CGFloat(i), y: 0, width: strip, height: full.height))
            ctx.translateBy(x: strip * CGFloat(i) - (palettes.count == 1 ? 0 : (full.width - strip) * 0.6), y: 0)
            view.layer?.render(in: ctx)
            ctx.restoreGState()
        }
        return ctx.makeImage()
    }

    init() {
        super.init(scene: NSView(), radius: 9)
        caption.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        caption.setAccessibilityElement(false)
        for v in [scene, caption] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Self.width), heightAnchor.constraint(equalToConstant: 68),
            scene.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            scene.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            scene.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            scene.heightAnchor.constraint(equalToConstant: 44),
            caption.centerXAnchor.constraint(equalTo: centerXAnchor),
            caption.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ id: String, _ name: String) {
        self.id = id
        guard name != title else { return }
        title = name
        caption.stringValue = name
        toolTip = name
        setAccessibilityLabel(name)
    }
}
