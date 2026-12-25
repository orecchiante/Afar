import CoreGraphics
import Foundation
import IOKit.pwr_mgt

/// ¿Se está viendo algo en pantalla sin tocar el Mac (un video, una videollamada)?
enum ScreenUse {
    static var isWatching: Bool {
        keepsDisplayAwake && !isDisplayAsleep && !isLocked
    }

    /// La pantalla está apagada: por inactividad, o porque macOS despertó el Mac un momento con la tapa cerrada.
    static var isDisplayAsleep: Bool { CGDisplayIsAsleep(CGMainDisplayID()) != 0 }

    /// Los reproductores piden a macOS que no apague la pantalla mientras el video avanza.
    /// (Las apps que solo evitan el reposo del Mac usan otro aviso y no cuentan.)
    static var keepsDisplayAwake: Bool {
        var copied: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&copied) == kIOReturnSuccess,
              let status = copied?.takeRetainedValue() as? [String: Int] else { return false }
        return [kIOPMAssertPreventUserIdleDisplaySleep, kIOPMAssertionTypeNoDisplaySleep]
            .contains { status[$0 as String, default: 0] > 0 }
    }

    private static var isLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}
