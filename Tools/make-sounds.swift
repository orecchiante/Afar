// Genera sonidos afinados para el inicio y el final de la pausa (WAV, 44,1 kHz, mono, 16 bits).
// Uso: swift Tools/make-sounds.swift <carpeta>
import Foundation

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let rate = 44_100.0

/// Una nota: frecuencia, momento de inicio, volumen, caída y armónicos (múltiplos enteros = afinado).
struct Note {
    var freq: Double
    var start: Double
    var gain: Double = 1
    var decay: Double
    var harmonics: [(Double, Double)] = [(1, 1)]   // (múltiplo, amplitud)
    var attack: Double = 0.012                     // segundos hasta el volumen máximo
    var detune: Double = 0                         // segunda voz ligeramente desafinada: «brillo» suave
}

/// `fadeOut`: segundos finales que bajan hasta el silencio, para que no se corte de golpe.
func render(_ notes: [Note], duration: Double, fadeOut: Double = 0) -> [Double] {
    let n = Int(rate * duration)
    var out = [Double](repeating: 0, count: n)
    for note in notes {
        let s0 = Int(note.start * rate)
        for i in s0..<n {
            let t = Double(i - s0) / rate
            let attack = min(1, t / note.attack)     // sin golpe seco
            let env = attack * exp(-t / note.decay)
            if env < 0.0005 && t > 0.1 { break }
            var v = 0.0
            for (k, (mult, amp)) in note.harmonics.enumerated() {
                // los armónicos altos se apagan antes, como en un instrumento real
                let hEnv = exp(-t * Double(k) * 0.9)
                v += amp * hEnv * sin(2 * .pi * note.freq * mult * t)
                if note.detune != 0 {
                    v += amp * hEnv * 0.5 * sin(2 * .pi * (note.freq + note.detune) * mult * t)
                }
            }
            out[i] += note.gain * env * v
        }
    }
    let fade = Int(rate * fadeOut)
    for i in 0..<fade { out[n - 1 - i] *= Double(i) / Double(fade) }
    let peak = out.map(abs).max() ?? 1
    return out.map { $0 / peak * 0.85 }
}

func writeWav(_ samples: [Double], _ name: String) {
    var data = Data()
    func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    let pcm = samples.map { Int16(max(-1, min(1, $0)) * 32_767) }
    let bytes = UInt32(pcm.count * 2)
    data.append("RIFF".data(using: .ascii)!); u32(36 + bytes)
    data.append("WAVEfmt ".data(using: .ascii)!); u32(16); u16(1); u16(1)
    u32(UInt32(rate)); u32(UInt32(rate) * 2); u16(2); u16(16)
    data.append("data".data(using: .ascii)!); u32(bytes)
    pcm.forEach { u16(UInt16(bitPattern: $0)) }
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    try! data.write(to: url)
    print("→ \(url.path)")
}

// Notas (Hz)
let A4 = 440.0, B4 = 493.88, D5 = 587.33, A5 = 880.0
let C5 = 523.25, E5 = 659.25, G5 = 783.99, E4 = 329.63, C6 = 1046.5

// 1. Cuenco: una nota grave y larga (Mi), armónicos limpios y un leve batido que «respira».
writeWav(render([
    Note(freq: E4, start: 0, decay: 1.6, harmonics: [(1, 1), (2, 0.35), (3, 0.12), (4, 0.05)], detune: 1.1),
], duration: 4.0), "cuenco.wav")

// 2. Campanilla: «ding-dong» de dos notas (Mi → Do), como un timbre amable.
let bell: [(Double, Double)] = [(1, 1), (2, 0.25), (3, 0.08)]
writeWav(render([
    Note(freq: E5, start: 0, decay: 0.9, harmonics: bell),
    Note(freq: C5, start: 0.42, decay: 1.2, harmonics: bell),
], duration: 3.0), "campanilla.wav")

// 3. Acorde: Do-Mi-Sol-Do subiendo, suave (tipo kalimba).
let kal: [(Double, Double)] = [(1, 1), (2, 0.12), (4, 0.05)]
writeWav(render([
    Note(freq: C5, start: 0.00, gain: 0.9, decay: 0.8, harmonics: kal),
    Note(freq: E5, start: 0.13, gain: 0.85, decay: 0.8, harmonics: kal),
    Note(freq: G5, start: 0.26, gain: 0.8, decay: 0.9, harmonics: kal),
    Note(freq: C6, start: 0.39, gain: 0.7, decay: 1.3, harmonics: kal),
], duration: 3.0), "acorde.wav")

// 4. Madera: dos toques cortos y secos de marimba (La → Re).
let wood: [(Double, Double)] = [(1, 1), (4, 0.22), (10, 0.04)]
writeWav(render([
    Note(freq: A4, start: 0, gain: 0.9, decay: 0.28, harmonics: wood, attack: 0.004),
    Note(freq: D5, start: 0.2, decay: 0.42, harmonics: wood, attack: 0.004),
], duration: 2.0), "madera.wav")

// 5. Brisa: tres notas que entran despacio y se funden, sin golpe inicial.
let air: [(Double, Double)] = [(1, 1), (2, 0.1)]
writeWav(render([
    Note(freq: A4, start: 0, gain: 0.8, decay: 1.1, harmonics: air, attack: 0.35, detune: 0.8),
    Note(freq: E5, start: 0.3, gain: 0.7, decay: 1.1, harmonics: air, attack: 0.35, detune: 0.9),
    Note(freq: A5, start: 0.6, gain: 0.4, decay: 1.2, harmonics: air, attack: 0.4, detune: 1.1),
], duration: 4.0), "brisa.wav")

// Finales de la pausa: el mismo instrumento con la melodía al revés, para reconocer cuál es cuál.
// Se llaman igual que su inicio, con «-final».

// Cuenco: es una sola nota, así que el final suena una quinta más arriba (Si) y más corto.
writeWav(render([
    Note(freq: B4, start: 0, decay: 1.1, harmonics: [(1, 1), (2, 0.35), (3, 0.12), (4, 0.05)], detune: 1.1),
], duration: 3.0, fadeOut: 0.4), "cuenco-final.wav")

// Campanilla: Do → Mi.
writeWav(render([
    Note(freq: C5, start: 0, decay: 0.9, harmonics: bell),
    Note(freq: E5, start: 0.42, decay: 1.0, harmonics: bell),
], duration: 3.0, fadeOut: 0.4), "campanilla-final.wav")

// Acorde: Do-Sol-Mi-Do bajando.
writeWav(render([
    Note(freq: C6, start: 0.00, gain: 0.7, decay: 0.8, harmonics: kal),
    Note(freq: G5, start: 0.13, gain: 0.8, decay: 0.8, harmonics: kal),
    Note(freq: E5, start: 0.26, gain: 0.85, decay: 0.9, harmonics: kal),
    Note(freq: C5, start: 0.39, gain: 0.9, decay: 1.1, harmonics: kal),
], duration: 3.0, fadeOut: 0.4), "acorde-final.wav")

// Madera: Re → La.
writeWav(render([
    Note(freq: D5, start: 0, gain: 0.9, decay: 0.28, harmonics: wood, attack: 0.004),
    Note(freq: A4, start: 0.2, decay: 0.42, harmonics: wood, attack: 0.004),
], duration: 2.0, fadeOut: 0.4), "madera-final.wav")

// Brisa: de la nota más aguda a la más grave.
writeWav(render([
    Note(freq: A5, start: 0, gain: 0.4, decay: 0.8, harmonics: air, attack: 0.3, detune: 1.1),
    Note(freq: E5, start: 0.3, gain: 0.7, decay: 0.8, harmonics: air, attack: 0.3, detune: 0.9),
    Note(freq: A4, start: 0.6, gain: 0.8, decay: 0.8, harmonics: air, attack: 0.3, detune: 0.8),
], duration: 3.5, fadeOut: 0.4), "brisa-final.wav")
