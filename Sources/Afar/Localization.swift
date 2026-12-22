import Foundation

/// Texto en el idioma del Mac. La clave es el texto en español; las traducciones están en
/// `Resources/Localizable.xcstrings`. Si falta el idioma, macOS usa el inglés.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let text = Bundle.main.localizedString(forKey: key, value: nil, table: nil)
    return arguments.isEmpty ? text : String(format: text, locale: .current, arguments: arguments)
}

/// «3 minutos» o «45 segundos».
func describeDuration(_ seconds: TimeInterval) -> String {
    let s = Int(seconds)
    return s % 60 == 0 ? L("%lld minutos", s / 60) : L("%lld segundos", s)
}

/// Solo la palabra de la unidad, para ponerla junto a un campo con el número: «minuto» o «minutos».
func unitName(_ text: String) -> String { String(text.drop { !$0.isLetter }) }

/// La hora como la muestra el Mac: «14:30» o «2:30 p. m.».
func timeText(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

/// «lunes».
func weekdayText(_ date: Date) -> String { date.formatted(.dateTime.weekday(.wide)) }
