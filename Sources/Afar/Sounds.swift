import AppKit

/// Sonidos para el inicio y el final de la pausa: los propios de Afar y los del Mac.
enum Sounds {
    enum Moment { case start, end }

    static let own: [(id: String, name: String)] = [
        ("campanilla", "Campanilla"), ("cuenco", "Cuenco"), ("acorde", "Acorde"),
        ("madera", "Madera"), ("brisa", "Brisa"),
    ]
    private static let systemPrefix = "mac:"
    private static let systemFolder = URL(fileURLWithPath: "/System/Library/Sounds")

    static var system: [(id: String, name: String)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: systemFolder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "aiff" }
            .map { $0.deletingPathExtension().lastPathComponent }.sorted()
            .map { (systemPrefix + $0, $0) }
    }

    /// Archivo del sonido; si el elegido ya no existe, la campanilla. Los propios tienen un final
    /// aparte («-final»); los del Mac suenan igual al empezar y al terminar.
    static func url(for id: String, _ moment: Moment) -> URL? {
        if id.hasPrefix(systemPrefix) {
            let u = systemFolder.appendingPathComponent(String(id.dropFirst(systemPrefix.count)) + ".aiff")
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        let suffix = moment == .end ? "-final" : ""
        return Bundle.main.url(forResource: id + suffix, withExtension: "wav")
            ?? Bundle.main.url(forResource: own[0].id + suffix, withExtension: "wav")
    }

    /// Hace sonar el sonido elegido. Hay que conservar el resultado mientras suena.
    static func play(_ moment: Moment, force: Bool = false) -> NSSound? {
        guard force || Prefs.d.bool(forKey: Prefs.soundEnabled),
              let url = url(for: Prefs.d.string(forKey: Prefs.soundName) ?? "", moment),
              let sound = NSSound(contentsOf: url, byReference: true) else { return nil }
        sound.volume = Float(Prefs.d.double(forKey: Prefs.soundVolume))
        let playing = sound.play()
        log("Sonido \(url.lastPathComponent): \(playing ? "sonando" : "no suena") (volumen \(sound.volume))")
        return sound
    }
}
