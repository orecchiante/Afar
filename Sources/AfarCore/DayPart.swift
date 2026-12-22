import Foundation

/// Momento del día, para mostrar un paisaje acorde a la hora.
public enum DayPart: CaseIterable {
    case morning, midday, evening, night

    /// Horas fijas: no se pide la ubicación para calcular cuándo sale o se pone el sol.
    public static func at(hour: Int) -> DayPart {
        switch hour {
        case 6..<11: .morning
        case 11..<18: .midday
        case 18..<21: .evening
        default: .night
        }
    }

    public static func at(_ date: Date, calendar: Calendar = .current) -> DayPart {
        at(hour: calendar.component(.hour, from: date))
    }
}
