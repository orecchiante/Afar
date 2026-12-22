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
func render(_ notes: [Note], duration: Double, fadeOut: Double = 0.4) -> [Double] {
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
    // Todos con el mismo volumen percibido, sin pasar de 0,85 de pico.
    let gain = min(pow(10, (targetLoudness - loudness(out)) / 20), 0.85 / (out.map(abs).max() ?? 1))
    return out.map { $0 * gain }
}

/// Volumen percibido (LUFS, norma ITU-R BS.1770) de los 0,4 s más fuertes. El valor común es el que
/// alcanza el más suave, Madera, sin distorsionar.
let targetLoudness = -11.2
func loudness(_ x: [Double]) -> Double {
    func filter(_ x: [Double], _ b: [Double], _ a: [Double]) -> [Double] {
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        return x.map { v in
            let y = b[0] * v + b[1] * x1 + b[2] * x2 - a[0] * y1 - a[1] * y2
            (x2, x1, y2, y1) = (x1, v, y1, y)
            return y
        }
    }
    // Coeficientes de la norma, recalculados para 44,1 kHz.
    let k = tan(.pi * 1681.97 / rate), q = 0.7071752, v = pow(10, 3.99984 / 20), vb = pow(v, 0.4996667741545416), n = 1 + k / q + k * k
    let shelf = filter(x, [(v + vb * k / q + k * k) / n, 2 * (k * k - v) / n, (v - vb * k / q + k * k) / n],
                       [2 * (k * k - 1) / n, (1 - k / q + k * k) / n])
    let h = tan(.pi * 38.135 / rate), hq = 0.500327, m = 1 + h / hq + h * h
    let y = filter(shelf, [1, -2, 1], [2 * (h * h - 1) / m, (1 - h / hq + h * h) / m])
    let window = Int(rate * 0.4)
    var loudest = 0.0
    for i in stride(from: 0, through: max(0, y.count - window), by: window / 4) {
        var sum = 0.0
        for v in y[i..<min(i + window, y.count)] { sum += v * v }
        loudest = max(loudest, sum / Double(window))
    }
    return -0.691 + 10 * log10(loudest)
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

// 3. Acorde, final: Do-Mi-Sol-Do subiendo, suave (tipo kalimba).
let kal: [(Double, Double)] = [(1, 1), (2, 0.12), (4, 0.05)]
writeWav(render([
    Note(freq: C5, start: 0.00, gain: 0.9, decay: 0.8, harmonics: kal),
    Note(freq: E5, start: 0.13, gain: 0.85, decay: 0.8, harmonics: kal),
    Note(freq: G5, start: 0.26, gain: 0.8, decay: 0.9, harmonics: kal),
    Note(freq: C6, start: 0.39, gain: 0.7, decay: 1.3, harmonics: kal),
], duration: 3.0), "acorde-final.wav")

// 4. Madera, final: dos toques cortos y secos de marimba (La → Re).
let wood: [(Double, Double)] = [(1, 1), (4, 0.22), (10, 0.04)]
writeWav(render([
    Note(freq: A4, start: 0, gain: 0.9, decay: 0.28, harmonics: wood, attack: 0.004),
    Note(freq: D5, start: 0.2, decay: 0.42, harmonics: wood, attack: 0.004),
], duration: 2.0), "madera-final.wav")

// 5. Brisa, final: tres notas que suben, entran despacio y se funden, sin golpe inicial.
let air: [(Double, Double)] = [(1, 1), (2, 0.1)]
writeWav(render([
    Note(freq: A4, start: 0, gain: 0.8, decay: 1.1, harmonics: air, attack: 0.35, detune: 0.8),
    Note(freq: E5, start: 0.3, gain: 0.7, decay: 1.1, harmonics: air, attack: 0.35, detune: 0.9),
    Note(freq: A5, start: 0.6, gain: 0.4, decay: 1.2, harmonics: air, attack: 0.4, detune: 1.1),
], duration: 4.0), "brisa-final.wav")

// La otra mitad de cada pareja: el mismo instrumento con la melodía al revés.
// Regla: la melodía baja al empezar la pausa (soltar) y sube al terminar (volver).
// El final se llama igual que su inicio, con «-final».

// Cuenco: es una sola nota, así que el final suena una quinta más arriba (Si) y más corto.
writeWav(render([
    Note(freq: B4, start: 0, decay: 1.1, harmonics: [(1, 1), (2, 0.35), (3, 0.12), (4, 0.05)], detune: 1.1),
], duration: 3.0), "cuenco-final.wav")

// Campanilla, final: Do → Mi.
writeWav(render([
    Note(freq: C5, start: 0, decay: 0.9, harmonics: bell),
    Note(freq: E5, start: 0.42, decay: 1.0, harmonics: bell),
], duration: 3.0), "campanilla-final.wav")

// Acorde, inicio: Do-Sol-Mi-Do bajando.
writeWav(render([
    Note(freq: C6, start: 0.00, gain: 0.7, decay: 0.8, harmonics: kal),
    Note(freq: G5, start: 0.13, gain: 0.8, decay: 0.8, harmonics: kal),
    Note(freq: E5, start: 0.26, gain: 0.85, decay: 0.9, harmonics: kal),
    Note(freq: C5, start: 0.39, gain: 0.9, decay: 1.1, harmonics: kal),
], duration: 3.0), "acorde.wav")

// Madera, inicio: Re → La.
writeWav(render([
    Note(freq: D5, start: 0, gain: 0.9, decay: 0.28, harmonics: wood, attack: 0.004),
    Note(freq: A4, start: 0.2, decay: 0.42, harmonics: wood, attack: 0.004),
], duration: 2.0), "madera.wav")

// Brisa, inicio: de la nota más aguda a la más grave.
writeWav(render([
    Note(freq: A5, start: 0, gain: 0.4, decay: 0.8, harmonics: air, attack: 0.3, detune: 1.1),
    Note(freq: E5, start: 0.3, gain: 0.7, decay: 0.8, harmonics: air, attack: 0.3, detune: 0.9),
    Note(freq: A4, start: 0.6, gain: 0.8, decay: 0.8, harmonics: air, attack: 0.3, detune: 0.8),
], duration: 3.5), "brisa.wav")
