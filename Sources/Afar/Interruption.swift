import CoreAudio
import CoreGraphics
import Foundation

/// Momentos en que una pausa molestaría: una llamada (micrófono en uso) o la pantalla compartida.
/// Solo se consulta si están encendidos; Afar no escucha ni mira nada, y no necesita permisos.
enum Interruption {
    case call, screenShared

    static var current: Interruption? {
        guard Prefs.d.bool(forKey: Prefs.waitWhileBusy) else { return nil }
        switch Prefs.d.string(forKey: Prefs.debugBusy) { // solo para pruebas
        case "call": return .call
        case "screen": return .screenShared
        default: break
        }
        if isScreenShared { return .screenShared }
        return isMicrophoneInUse ? .call : nil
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
