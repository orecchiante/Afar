import AppKit
import ServiceManagement

/// Ventana de ajustes hecha con AppKit (sin SwiftUI, para gastar muy poca memoria).
/// Cada cambio se guarda al momento en UserDefaults.
final class SettingsWindowController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    var onTestBreak: (() -> Void)?
    var onTestSound: (() -> Void)?
    var onClose: (() -> Void)?

    private var window: NSWindow?
    private var bindings: [ObjectIdentifier: (NSControl) -> Void] = [:]
    private var refreshers: [() -> Void] = []
    private let d = UserDefaults.standard

    func show() {
        if window == nil { build() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(nil)
    }

    /// Solo para pruebas.
    func close() { window?.performClose(nil) }

    func windowWillClose(_ notification: Notification) {
        // Soltar todo para que la memoria vuelva al sistema.
        window?.delegate = nil
        window = nil
        bindings.removeAll()
        refreshers.removeAll()
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() }
        DispatchQueue.main.async { [weak self] in self?.onClose?() }
    }

    // MARK: - Construcción

    private func build() {
        let grid = NSGridView()
        grid.rowSpacing = 10
        grid.columnSpacing = 12
        grid.translatesAutoresizingMaskIntoConstraints = false

        section(grid, "Pausas")
        row(grid, "Cada", number(Prefs.frequencySeconds, scale: 60, range: 1...180, unit: ("minuto", "minutos")))
        row(grid, "Duración", number(Prefs.breakLengthSeconds, scale: 1, range: 5...600, step: 5, unit: ("segundo", "segundos")))
        row(grid, "Posponer", number(Prefs.postponeSeconds, scale: 60, range: 1...30, unit: ("minuto", "minutos")))
        row(grid, "Posponer como máximo", number(Prefs.postponeLimit, scale: 1, range: 0...5,
                                                  unit: ("vez por pausa", "veces por pausa"), isInt: true))

        section(grid, "Horario activo")
        let hoursCheck = checkbox("Solo dentro de este horario", key: Prefs.workingHoursEnabled)
        row(grid, "", hoursCheck)
        let from = timePicker(Prefs.workFromMinutes)
        let to = timePicker(Prefs.workToMinutes)
        let hoursRow = hstack([from, label("a"), to, hint("(00:00 = medianoche)")])
        row(grid, "De", hoursRow)
        let days = daysControl()
        row(grid, "Días", days)
        enable([from, to, days], when: hoursCheck)

        section(grid, "Inactividad")
        let idleCheck = checkbox("Reiniciar el contador si no uso el Mac", key: Prefs.idleResetEnabled)
        row(grid, "", idleCheck)
        let idle = number(Prefs.idleResetSeconds, scale: 60, range: 1...60, unit: ("minuto sin actividad", "minutos sin actividad"))
        row(grid, "Tras", idle)
        enable(idle.subviews.compactMap { $0 as? NSControl }, when: idleCheck)

        section(grid, "Ventana de pausa")
        row(grid, "Título", textField(Prefs.breakTitle))
        row(grid, "Mensaje", textField(Prefs.breakMessage))
        row(grid, "Colores", hstack([colorWell(Prefs.backgroundColor), label("fondo"),
                                      colorWell(Prefs.textColor), label("texto")]))
        let soundCheck = checkbox("Campanilla al empezar", key: Prefs.soundEnabled)
        row(grid, "Sonido", soundCheck)
        let volume = slider(Prefs.soundVolume)
        let testSound = button("Probar sonido") { [weak self] in self?.onTestSound?() }
        row(grid, "Volumen", hstack([volume, testSound]))
        enable([volume, testSound], when: soundCheck)

        section(grid, "General")
        row(grid, "", loginCheckbox())

        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline

        let testBreak = button("Probar pausa") { [weak self] in self?.onTestBreak?() }
        let footer = hstack([hint("Los cambios se guardan al momento."), NSView(), testBreak])

        let root = NSStackView(views: [grid, footer])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 18
        root.translatesAutoresizingMaskIntoConstraints = false
        footer.widthAnchor.constraint(equalTo: grid.widthAnchor).isActive = true

        // Contenedor con márgenes alrededor de todo.
        let container = NSView()
        container.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            root.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20),
            root.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 28),
            root.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -28),
        ])

        let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        w.title = "Ajustes de Descanso"
        w.contentView = container
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        w.initialFirstResponder = nil // que no aparezca un campo resaltado al abrir
        window = w
        refreshers.forEach { $0() }
    }

    // MARK: - Piezas

    private func section(_ grid: NSGridView, _ title: String) {
        let l = NSTextField(labelWithString: title)
        l.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let r = grid.addRow(with: [l, NSGridCell.emptyContentView])
        r.mergeCells(in: NSRange(location: 0, length: 2))
        r.cell(at: 0).xPlacement = .leading
        if grid.numberOfRows > 1 { r.topPadding = 10 }
    }

    private func row(_ grid: NSGridView, _ title: String, _ view: NSView) {
        grid.addRow(with: [title.isEmpty ? NSGridCell.emptyContentView : label(title + ":"), view])
    }

    private func label(_ s: String) -> NSTextField { NSTextField(labelWithString: s) }

    private func hint(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.textColor = .secondaryLabelColor
        l.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        return l
    }

    private func hstack(_ views: [NSView]) -> NSStackView {
        let s = NSStackView(views: views)
        s.spacing = 8
        s.alignment = .centerY
        return s
    }

    private func bind(_ control: NSControl, _ handler: @escaping (NSControl) -> Void) {
        bindings[ObjectIdentifier(control)] = handler
        control.target = self
        control.action = #selector(changed(_:))
    }

    @objc private func changed(_ sender: NSControl) {
        bindings[ObjectIdentifier(sender)]?(sender)
        refreshers.forEach { $0() }
    }

    /// Campo numérico con flechas. `scale` convierte la unidad mostrada a la guardada (minutos → segundos).
    private func number(_ key: String, scale: Double, range: ClosedRange<Int>, step: Int = 1,
                        unit: (one: String, many: String), isInt: Bool = false) -> NSStackView {
        let unitLabel = label(unit.many)
        let field = NSTextField()
        field.alignment = .right
        field.widthAnchor.constraint(equalToConstant: 52).isActive = true
        let fmt = NumberFormatter()
        fmt.minimum = NSNumber(value: range.lowerBound)
        fmt.maximum = NSNumber(value: range.upperBound)
        fmt.maximumFractionDigits = 0
        field.formatter = fmt
        let stepper = NSStepper()
        stepper.minValue = Double(range.lowerBound)
        stepper.maxValue = Double(range.upperBound)
        stepper.increment = Double(step)
        stepper.valueWraps = false

        let read: () -> Int = { [d] in
            let stored = isInt ? Double(d.integer(forKey: key)) : d.double(forKey: key)
            return Int((stored / scale).rounded())
        }
        let write: (Int) -> Void = { [d] v in
            let v = min(max(v, range.lowerBound), range.upperBound)
            if isInt { d.set(v, forKey: key) } else { d.set(Double(v) * scale, forKey: key) }
        }
        bind(field) { write(($0 as! NSTextField).integerValue) }
        bind(stepper) { write(($0 as! NSStepper).integerValue) }
        refreshers.append {
            let v = read()
            if field.currentEditor() == nil { field.integerValue = v }
            stepper.integerValue = v
            unitLabel.stringValue = v == 1 ? unit.one : unit.many // «1 minuto», «5 minutos»
        }
        return hstack([field, stepper, unitLabel])
    }

    private func checkbox(_ title: String, key: String) -> NSButton {
        let b = NSButton(checkboxWithTitle: title, target: nil, action: nil)
        bind(b) { [d] in d.set(($0 as! NSButton).state == .on, forKey: key) }
        refreshers.append { [d] in b.state = d.bool(forKey: key) ? .on : .off }
        return b
    }

    private func enable(_ controls: [NSControl], when check: NSButton) {
        refreshers.append { controls.forEach { $0.isEnabled = check.state == .on } }
    }

    private func timePicker(_ key: String) -> NSDatePicker {
        let p = NSDatePicker()
        p.datePickerStyle = .textFieldAndStepper
        p.datePickerElements = .hourMinute
        p.locale = Locale(identifier: "es_ES")
        bind(p) { [d] in
            let c = Calendar.current.dateComponents([.hour, .minute], from: ($0 as! NSDatePicker).dateValue)
            d.set((c.hour ?? 0) * 60 + (c.minute ?? 0), forKey: key)
        }
        refreshers.append { [d] in
            let m = d.integer(forKey: key) % 1440
            p.dateValue = Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }
        return p
    }

    private func daysControl() -> NSSegmentedControl {
        // Lunes primero; valores de Calendar (1 = domingo).
        let days: [(Int, String)] = [(2, "L"), (3, "M"), (4, "X"), (5, "J"), (6, "V"), (7, "S"), (1, "D")]
        let seg = NSSegmentedControl(labels: days.map(\.1), trackingMode: .selectAny, target: nil, action: nil)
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

    private func textField(_ key: String) -> NSTextField {
        let f = NSTextField(string: d.string(forKey: key) ?? "")
        f.widthAnchor.constraint(equalToConstant: 300).isActive = true
        f.delegate = self
        f.identifier = NSUserInterfaceItemIdentifier(key)
        return f
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let f = obj.object as? NSTextField, let key = f.identifier?.rawValue,
              key == Prefs.breakTitle || key == Prefs.breakMessage else { return }
        d.set(f.stringValue, forKey: key)
    }

    private func colorWell(_ key: String) -> NSColorWell {
        let w = NSColorWell(style: .minimal)
        bind(w) { [d] in d.set(($0 as! NSColorWell).color.hexString, forKey: key) }
        refreshers.append { [d] in w.color = NSColor(hex: d.string(forKey: key) ?? "#16a085") }
        return w
    }

    private func slider(_ key: String) -> NSSlider {
        let s = NSSlider(value: 0.5, minValue: 0, maxValue: 1, target: nil, action: nil)
        s.widthAnchor.constraint(equalToConstant: 160).isActive = true
        bind(s) { [d] in d.set(($0 as! NSSlider).doubleValue, forKey: key) }
        refreshers.append { [d] in s.doubleValue = d.double(forKey: key) }
        return s
    }

    private func button(_ title: String, action: @escaping () -> Void) -> NSButton {
        let b = NSButton(title: title, target: nil, action: nil)
        b.bezelStyle = .rounded
        bind(b) { _ in action() }
        return b
    }

    private func loginCheckbox() -> NSButton {
        let b = NSButton(checkboxWithTitle: "Abrir al iniciar sesión", target: nil, action: nil)
        bind(b) { c in
            let on = (c as! NSButton).state == .on
            do {
                if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                log("No se pudo cambiar el inicio automático: \(error)")
            }
        }
        refreshers.append { b.state = SMAppService.mainApp.status == .enabled ? .on : .off }
        return b
    }
}
