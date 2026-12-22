import AppKit
import AudioToolbox

/// Sonidos para el inicio y el final de la pausa: los propios de Afar y los del Mac.
enum Sounds {
    enum Moment { case start, end }

    static let own: [(id: String, name: String)] = [
        ("campanilla", L("Campanilla")), ("cuenco", L("Cuenco")), ("acorde", L("Acorde")),
        ("madera", L("Madera")), ("brisa", L("Brisa")),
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
    /// aparte («-final»); los del Mac se preparan en `louder`.
    static func url(for id: String, _ moment: Moment) -> URL? {
        if id.hasPrefix(systemPrefix) {
            let u = systemFolder.appendingPathComponent(String(id.dropFirst(systemPrefix.count)) + ".aiff")
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        let suffix = moment == .end ? "-final" : ""
        return Bundle.main.url(forResource: id + suffix, withExtension: "wav")
            ?? Bundle.main.url(forResource: own[0].id + suffix, withExtension: "wav")
    }

    private static func load(_ url: URL, _ moment: Moment) -> NSSound? {
        if url.pathExtension == "aiff", let data = louder(url, twice: moment == .end), let sound = NSSound(data: data) { return sound }
        return NSSound(contentsOf: url, byReference: true)
    }

    /// Los sonidos del Mac vienen mucho más bajos que los propios: se suben hasta 0,85 de pico.
    /// Al terminar la pausa se tocan dos veces, para distinguir el final del inicio. Devuelve un WAV.
    static func louder(_ url: URL, twice: Bool) -> Data? {
        var opened: ExtAudioFileRef?
        guard ExtAudioFileOpenURL(url as CFURL, &opened) == noErr, let file = opened else { return nil }
        defer { ExtAudioFileDispose(file) }
        let rate = 44_100, channels = 2
        var format = AudioStreamBasicDescription(
            mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: UInt32(4 * channels), mFramesPerPacket: 1, mBytesPerFrame: UInt32(4 * channels),
            mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
        guard ExtAudioFileSetProperty(file, kExtAudioFileProperty_ClientDataFormat,
                                      UInt32(MemoryLayout.size(ofValue: format)), &format) == noErr else { return nil }
        var samples: [Float] = [], block = [Float](repeating: 0, count: 8192 * channels)
        while true {
            var frames: UInt32 = 8192
            let status = block.withUnsafeMutableBytes { raw in
                var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(
                    mNumberChannels: UInt32(channels), mDataByteSize: UInt32(raw.count), mData: raw.baseAddress))
                return ExtAudioFileRead(file, &frames, &list)
            }
            guard status == noErr else { return nil }
            if frames == 0 { break }
            samples += block[0..<Int(frames) * channels]
        }
        if twice {
            let gap = min(samples.count, rate / 2 * channels) // la repetición entra a los 0,5 s, sobre la cola de la primera
            let once = samples
            samples += [Float](repeating: 0, count: gap)
            for i in once.indices { samples[gap + i] += once[i] }
        }
        guard let peak = samples.map(abs).max(), peak > 0 else { return nil }
        let gain = 0.85 / peak * 32_767
        var wav = Data()
        func add<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        wav.append(Data("RIFF".utf8)); add(36 + bytes)
        wav.append(Data("WAVEfmt ".utf8)); add(UInt32(16)); add(UInt16(1)); add(UInt16(channels))
        add(UInt32(rate)); add(UInt32(rate * channels * 2)); add(UInt16(channels * 2)); add(UInt16(16))
        wav.append(Data("data".utf8)); add(bytes)
        samples.forEach { add(Int16($0 * gain)) }
        return wav
    }

    /// Hace sonar el sonido elegido. Hay que conservar el resultado mientras suena.
    static func play(_ moment: Moment, force: Bool = false) -> NSSound? {
        guard force || Prefs.d.bool(forKey: Prefs.soundEnabled),
              let url = url(for: Prefs.d.string(forKey: Prefs.soundName) ?? "", moment),
              let sound = load(url, moment) else { return nil }
        sound.volume = Float(Prefs.d.double(forKey: Prefs.soundVolume))
        let playing = sound.play()
        log("Sonido \(url.lastPathComponent): \(playing ? "sonando" : "no suena") (volumen \(sound.volume))")
        return sound
    }
}
