import AppKit
import AfarCore

/// Claves de UserDefaults y valores por defecto.
enum Prefs {
    static let frequencySeconds = "frequencySeconds"
    static let breakLengthSeconds = "breakLengthSeconds"
    static let postponeSeconds = "postponeSeconds"
    static let postponeLimit = "postponeLimit"
    static let workingHoursEnabled = "workingHoursEnabled"
    static let workDays = "workDays"            // texto con los días activos, p. ej. "1234567" (1 = domingo)
    static let workFromMinutes = "workFromMinutes"
    static let workToMinutes = "workToMinutes"
    static let idleResetEnabled = "idleResetEnabled"
    static let idleResetSeconds = "idleResetSeconds"
    static let soundEnabled = "soundEnabled"
    static let soundVolume = "soundVolume"
    static let breakTitle = "breakTitle"
    static let breakMessage = "breakMessage"
    static let soundName = "soundName"
    static let landscape = "landscape"
    static let customColor = "customColor"
    /// Versión de color de la costa. Las de los demás lugares se guardan en «colors.» más el lugar.
    static let coastColors = "coastColors"
    static let warnBefore = "warnBefore"
    static let waitWhileBusy = "waitWhileBusy"
    static let waitFullScreen = "waitFullScreen"
    static let waitTyping = "waitTyping"
    /// Identificadores de las apps en las que la pausa espera.
    static let quietApps = "quietApps"
    static let varyText = "varyText"
    /// Qué texto toca en la próxima pausa, corta o larga.
    static let nextIdea = "nextIdea"
    static let nextLongIdea = "nextLongIdea"
    static let longBreakStays = "longBreakStays"
    static let longBreakEnabled = "longBreakEnabled"
    static let longBreakEvery = "longBreakEvery"
    static let longBreakSeconds = "longBreakSeconds"
    /// Hasta cuándo están detenidas las pausas (segundos desde 1970), para recordarlo si la app se reinicia.
    static let pausedUntil = "pausedUntil"
    /// La última pestaña abierta en los ajustes.
    static let settingsPane = "settingsPane"
    static let hasLaunched = "hasLaunched"
    static let loginItemConfigured = "loginItemConfigured"
    /// Solo para pruebas: simula este tiempo de inactividad (segundos). 0 = desactivado.
    static let debugIdleSeconds = "debugIdleSeconds"
    /// Solo para pruebas: «call», «screen» o «full» simulan una llamada, la pantalla compartida o un video a pantalla completa.
    static let debugBusy = "debugBusy"
    /// Solo para pruebas: actúa como si se estuviera escribiendo.
    static let debugTyping = "debugTyping"
    /// Solo para pruebas: actúa como con «Reducir movimiento».
    static let debugReduceMotion = "debugReduceMotion"
    /// Solo para pruebas: actúa como con «Aumentar contraste».
    static let debugIncreaseContrast = "debugIncreaseContrast"
    /// Solo para pruebas: alto disponible de la pantalla, para simular una más chica.
    static let debugScreenHeight = "debugScreenHeight"
    /// Solo para pruebas: permite pulsar botones de la pausa desde fuera.
    static let debugHooks = "debugHooks"

    static func registerDefaults() {
        // Quien ya había escrito su propio texto lo conserva.
        let saved = Bundle.main.bundleIdentifier.flatMap(d.persistentDomain(forName:)) ?? [:]
        let hasOwnText = saved[breakTitle] != nil || saved[breakMessage] != nil
        UserDefaults.standard.register(defaults: [
            frequencySeconds: 1200.0,
            breakLengthSeconds: 20.0,
            postponeSeconds: 60.0,
            postponeLimit: 1,
            workingHoursEnabled: false,
            workDays: "1234567",
            workFromMinutes: 600,
            workToMinutes: 1380,
            idleResetEnabled: true,
            idleResetSeconds: 600.0,
            soundEnabled: true,
            warnBefore: true,
            waitWhileBusy: true,
            waitFullScreen: true,
            waitTyping: true,
            varyText: !hasOwnText,
            longBreakStays: false,
            longBreakEnabled: false,
            longBreakEvery: 3,
            longBreakSeconds: 300.0,
            soundVolume: 0.5,
            breakTitle: L("Descansa los ojos"),
            breakMessage: L("Mira a más de 6 metros y parpadea varias veces"),
            soundName: Sounds.own[0].id,
            landscape: Palette.coast.id,
            customColor: Palette.defaultCustomColor,
            debugIdleSeconds: 0.0,
        ])
        // Hasta la 3.13 el horario venía encendido: quien ya usaba Afar lo conserva.
        if saved[hasLaunched] != nil, saved[workingHoursEnabled] == nil { d.set(true, forKey: workingHoursEnabled) }
        // Hasta la 3.9, los colores de la costa se guardaban como si cada uno fuera un paisaje.
        let old = d.string(forKey: landscape) ?? ""
        if old == Palette.customID || Palette.coast.colors.contains(where: { $0.id == old }) {
            d.set(old, forKey: coastColors)
            d.set(Palette.coast.id, forKey: landscape)
        }
    }

    static var d: UserDefaults { .standard }

    /// «Aumentar contraste», en los ajustes de Accesibilidad del Mac.
    static var increasesContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast || d.bool(forKey: debugIncreaseContrast)
    }

    static var breakSettings: BreakSettings {
        /// Un valor dañado (texto, cero, negativo) se cambia por el de fábrica; uno enorme, por el máximo.
        func seconds(_ key: String, _ range: ClosedRange<Double>, normal: Double) -> Double {
            let v = d.double(forKey: key)
            return v >= range.lowerBound ? min(v, range.upperBound) : normal
        }
        return BreakSettings(
            frequencySeconds: seconds(frequencySeconds, 10...10_800, normal: 1200),
            breakLengthSeconds: seconds(breakLengthSeconds, 1...600, normal: 20),
            postponeSeconds: seconds(postponeSeconds, 5...BreakScheduler.longestPostpone, normal: 60),
            postponeLimit: max(0, d.integer(forKey: postponeLimit)),
            workingHoursEnabled: d.bool(forKey: workingHoursEnabled),
            workDays: Set((d.string(forKey: workDays) ?? "").compactMap { $0.wholeNumberValue }),
            workFromMinutes: d.integer(forKey: workFromMinutes),
            workToMinutes: d.integer(forKey: workToMinutes),
            idleResetEnabled: d.bool(forKey: idleResetEnabled),
            idleResetSeconds: seconds(idleResetSeconds, 10...86_400, normal: 600),
            longBreakEnabled: d.bool(forKey: longBreakEnabled),
            longBreakEvery: max(2, d.integer(forKey: longBreakEvery)),
            longBreakLengthSeconds: seconds(longBreakSeconds, 1...1800, normal: 300)
        )
    }
}

extension NSColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        if s.count != 6 { v = 0x2b5da8 }
        self.init(srgbRed: CGFloat((v >> 16) & 0xff) / 255,
                  green: CGFloat((v >> 8) & 0xff) / 255,
                  blue: CGFloat(v & 0xff) / 255, alpha: 1)
    }

    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? self
        return String(format: "#%02x%02x%02x",
                      Int(round(c.redComponent * 255)),
                      Int(round(c.greenComponent * 255)),
                      Int(round(c.blueComponent * 255)))
    }
}

func formatDuration(_ seconds: TimeInterval) -> String {
    let s = Int(seconds.rounded(.up))
    return String(format: "%d:%02d", locale: .current, s / 60, s % 60)
}

/// Escribe una línea en la salida estándar (útil para pruebas y diagnóstico).
private let logTimeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss.SSS"
    return f
}()

func log(_ message: String) {
    print("[\(logTimeFormatter.string(from: Date()))] \(message)")
    fflush(stdout)
}
