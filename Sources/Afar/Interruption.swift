import AppKit
import CoreAudio

/// Momentos en que una pausa molestaría: una llamada (micrófono en uso), la pantalla compartida o un video,
/// un juego o una presentación a pantalla completa, o una app en la que se pidió no interrumpir.
/// Solo se consulta si están encendidos; Afar no escucha ni mira nada, y no necesita permisos.
enum Interruption {
    case call, screenShared, fullScreen
    /// Con el nombre de la app.
    case quietApp(String)

    static var current: Interruption? {
        let fake = Prefs.d.string(forKey: Prefs.debugBusy) // solo para pruebas
        if Prefs.d.bool(forKey: Prefs.waitWhileBusy) {
            if fake == "screen" || isScreenShared { return .screenShared }
            if fake == "call" || isMicrophoneInUse { return .call }
        }
        if let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier,
           Prefs.d.stringArray(forKey: Prefs.quietApps)?.contains(id) == true { return .quietApp(app.localizedName ?? id) }
        if Prefs.d.bool(forKey: Prefs.waitFullScreen), fake == "full" || isImmersed { return .fullScreen }
        return nil
    }

    /// Una llamada, aunque no se toque el Mac: quien habla sigue ahí.
    static var isOnCall: Bool {
        switch current {
        case .call, .screenShared: return true
        default: return false
        }
    }

    /// ¿Se está escribiendo ahora mismo? Solo se consulta hace cuánto se pulsó una tecla, no cuál.
    static var isTyping: Bool {
        guard Prefs.d.bool(forKey: Prefs.waitTyping) else { return false }
        return Prefs.d.bool(forKey: Prefs.debugTyping)
            || CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 3
    }

    /// La app que se está usando ocupa toda una pantalla y es un juego, o no deja que la pantalla se apague
    /// (videos y presentaciones). Escribir o navegar a pantalla completa no cuenta: ahí las pausas hacen falta.
    private static var isImmersed: Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        return (ScreenUse.keepsDisplayAwake || isGame(app)) && fillsScreen(app.processIdentifier)
    }

    private static func isGame(_ app: NSRunningApplication) -> Bool {
        let category = app.bundleURL.flatMap(Bundle.init(url:))?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
        return category?.hasSuffix("games") ?? false
    }

    /// Solo se mira el tamaño de las ventanas, que macOS da sin permisos.
    private static func fillsScreen(_ pid: pid_t) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let frames = windows.filter { $0[kCGWindowOwnerPID as String] as? pid_t == pid }
            .compactMap { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
        return NSScreen.screens.contains { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
            var area = CGDisplayBounds(id)
            // En los Mac con muesca, la pantalla completa empieza debajo de ella.
            area.size.height -= screen.safeAreaInsets.top
            area.origin.y += screen.safeAreaInsets.top
            // Un margen mínimo: la ventana puede empezar un punto más abajo de lo que dice la muesca.
            return frames.contains { $0.insetBy(dx: -2, dy: -2).contains(area) }
        }
    }

    /// Alguien captura la pantalla (videollamada, grabación) o está duplicada en un proyector.
    private static var isScreenShared: Bool {
        CGDisplayIsInMirrorSet(CGMainDisplayID()) != 0 || screenWatcher?() == true
    }

    /// macOS no ofrece esta consulta de forma pública. Si algún día desaparece, simplemente no se usa.
    private static let screenWatcher: (@convention(c) () -> Bool)? = {
        let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        return dlsym(skyLight, "SLSIsScreenWatcherPresent").map { unsafeBitCast($0, to: (@convention(c) () -> Bool).self) }
    }()

    private static var isMicrophoneInUse: Bool {
        guard #available(macOS 14.2, *) else { return false }
        return ids(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList).contains {
            number($0, kAudioProcessPropertyIsRunningInput) != 0
                && text($0, kAudioProcessPropertyBundleID) != "com.apple.CoreSpeech" // «Oye Siri» puede escuchar siempre
        }
    }

    // MARK: - Consultas a Core Audio

    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func ids(_ object: AudioObjectID, _ s: AudioObjectPropertySelector) -> [AudioObjectID] {
        var a = address(s), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &a, 0, nil, &size, &list) == noErr else { return [] }
        return Array(list.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func number(_ object: AudioObjectID, _ s: AudioObjectPropertySelector) -> UInt32 {
        var a = address(s), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &a, 0, nil, &size, &value) == noErr ? value : 0
    }

    private static func text(_ object: AudioObjectID, _ s: AudioObjectPropertySelector) -> String {
        var a = address(s), value: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &a, 0, nil, &size, &value) == noErr else { return "" }
        return value?.takeRetainedValue() as String? ?? ""
    }
}
