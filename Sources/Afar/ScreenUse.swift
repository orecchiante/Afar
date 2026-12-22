import CoreGraphics
import Foundation
import IOKit.pwr_mgt

/// ¿Se está viendo algo en pantalla sin tocar el Mac (un video, una videollamada)?
enum ScreenUse {
    static var isWatching: Bool {
        keepsDisplayAwake && CGDisplayIsAsleep(CGMainDisplayID()) == 0 && !isLocked
    }

    /// Los reproductores piden a macOS que no apague la pantalla mientras el video avanza.
    /// (Las apps que solo evitan el reposo del Mac usan otro aviso y no cuentan.)
    private static var keepsDisplayAwake: Bool {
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
