import Foundation

/// Valores que controlan las pausas. Todo en segundos salvo el horario (minutos desde medianoche).
public struct BreakSettings: Equatable {
    public var frequencySeconds: TimeInterval
    public var breakLengthSeconds: TimeInterval
    public var postponeSeconds: TimeInterval
    public var postponeLimit: Int
    public var workingHoursEnabled: Bool
    /// Días activos, con la numeración de Calendar: 1 = domingo ... 7 = sábado.
    public var workDays: Set<Int>
    public var workFromMinutes: Int
    public var workToMinutes: Int
    public var idleResetEnabled: Bool
    public var idleResetSeconds: TimeInterval
    public var longBreakEnabled: Bool
    /// Una de cada cuántas pausas es larga.
    public var longBreakEvery: Int
    public var longBreakLengthSeconds: TimeInterval

    public init(frequencySeconds: TimeInterval = 1200,
                breakLengthSeconds: TimeInterval = 20,
                postponeSeconds: TimeInterval = 60,
                postponeLimit: Int = 1,
                workingHoursEnabled: Bool = false,
                workDays: Set<Int> = Set(1...7),
                workFromMinutes: Int = 600,
                workToMinutes: Int = 1380,
                idleResetEnabled: Bool = true,
                idleResetSeconds: TimeInterval = 600,
                longBreakEnabled: Bool = false,
                longBreakEvery: Int = 3,
                longBreakLengthSeconds: TimeInterval = 300) {
        self.frequencySeconds = frequencySeconds
        self.breakLengthSeconds = breakLengthSeconds
        self.postponeSeconds = postponeSeconds
        self.postponeLimit = postponeLimit
        self.workingHoursEnabled = workingHoursEnabled
        self.workDays = workDays
        self.workFromMinutes = workFromMinutes
        self.workToMinutes = workToMinutes
        self.idleResetEnabled = idleResetEnabled
        self.idleResetSeconds = idleResetSeconds
        self.longBreakEnabled = longBreakEnabled
        self.longBreakEvery = longBreakEvery
        self.longBreakLengthSeconds = longBreakLengthSeconds
    }

    public func length(isLong: Bool) -> TimeInterval { isLong ? longBreakLengthSeconds : breakLengthSeconds }

    /// ¿Está `date` dentro del horario activo?
    public func isWithinWorkingHours(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard workingHoursEnabled else { return true }
        let c = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        let minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let weekday = c.weekday ?? 1
        // «Hasta las 00:00» significa hasta medianoche.
        let workToMinutes = self.workToMinutes % 1440 == 0 ? 1440 : self.workToMinutes
        if workFromMinutes < workToMinutes {
            return workDays.contains(weekday) && minutes >= workFromMinutes && minutes < workToMinutes
        }
        // Horario que cruza la medianoche (p. ej. 22:00–02:00): la parte de madrugada
        // pertenece al día anterior. Con la misma hora al empezar y al terminar, son 24 horas.
        if minutes >= workFromMinutes { return workDays.contains(weekday) }
        if minutes < workToMinutes {
            let previous = weekday == 1 ? 7 : weekday - 1
            return workDays.contains(previous)
        }
        return false
    }

    /// Cuándo empieza el próximo horario activo, si hay alguno en la semana.
    public func nextWorkingStart(after date: Date, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: date)
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let start = calendar.date(bySettingHour: workFromMinutes / 60 % 24, minute: workFromMinutes % 60, second: 0, of: day),
                  start > date, isWithinWorkingHours(start, calendar: calendar) else { continue }
            return start
        }
        return nil
    }
}

public enum SchedulerStatus: Equatable {
    case onBreak
    case paused(until: Date)
    case outsideWorkingHours
    /// Aún es horario activo, pero la próxima pausa caería fuera: ya no habrá más hasta el próximo horario.
    case noMoreBreaks
    case idle
    case waiting
    case countingDown(remaining: TimeInterval)
}

/// El «reloj de cocina»: decide cuándo toca pausa. No sabe nada de ventanas ni sonidos.
public final class BreakScheduler {
    public private(set) var nextBreakAt: Date
    public private(set) var isOnBreak = false
    public private(set) var breakStartedAt: Date?
    public private(set) var postponesUsed = 0
    public private(set) var pausedUntil: Date?
    private var lastFrequency: TimeInterval
    private var lastIdleWasReset = false
    private var wasOutsideHours = false
    /// Tocaba pausa, pero se espera a que termine una llamada o deje de compartirse la pantalla.
    public private(set) var isWaiting = false
    /// La próxima pausa es la que quedó pendiente de esa espera.
    public private(set) var isPending = false
    /// La pausa en curso es larga.
    public private(set) var isLongBreak = false
    /// Pausas cortas hechas desde la última larga (o desde el último descanso de verdad).
    private var shortBreaks = 0
    private var isTestBreak = false
    /// Cuánto dura la ausencia en curso, si ya basta para valer por la próxima pausa.
    private var awaySeconds: TimeInterval?
    /// Menos que esto puede ser leer sin tocar el Mac, y no una ausencia.
    public static let shortAbsence: TimeInterval = 120
    /// Lo máximo que se puede posponer una pausa.
    public static let longestPostpone: TimeInterval = 1800
    /// Lo máximo que se espera a que se termine de escribir.
    public static let typingLimit: TimeInterval = 60
    /// Margen que se da al terminar la espera, para no saltar de golpe.
    public static let graceSeconds: TimeInterval = 10

    public init(settings: BreakSettings, now: Date = Date()) {
        nextBreakAt = now.addingTimeInterval(settings.frequencySeconds)
        lastFrequency = settings.frequencySeconds
    }

    /// Se llama cada pocos segundos. Devuelve `true` cuando hay que empezar una pausa.
    /// `isWatchingScreen` (p. ej. un video) evita tomar la falta de teclado y ratón por descanso;
    /// solo se consulta si ya se alcanzó el tiempo de inactividad. `isBusy` (una llamada, la pantalla
    /// compartida) retrasa la pausa; solo se consulta cuando ya toca. `isTyping` también, pero como
    /// mucho `typingLimit`.
    @discardableResult
    public func tick(now: Date, idleSeconds: TimeInterval,
                     isWatchingScreen: @autoclosure () -> Bool = false,
                     isBusy: @autoclosure () -> Bool = false,
                     isTyping: @autoclosure () -> Bool = false, settings: BreakSettings,
                     calendar: Calendar = .current) -> Bool {
        if isOnBreak { return false }

        if let until = pausedUntil {
            if now < until { return false }
            pausedUntil = nil
            reset(now: now, settings: settings)
        }

        // Si alguien atrasa el reloj del Mac, la próxima pausa quedaría a horas de distancia.
        if nextBreakAt.timeIntervalSince(now) > max(settings.frequencySeconds, settings.postponeSeconds, Self.longestPostpone) + 60 {
            reset(now: now, settings: settings)
        }

        if settings.frequencySeconds != lastFrequency {
            lastFrequency = settings.frequencySeconds
            reset(now: now, settings: settings)
        }

        if !settings.isWithinWorkingHours(now, calendar: calendar) {
            wasOutsideHours = true
            shortBreaks = 0
            reset(now: now, settings: settings)
            return false
        }
        if wasOutsideHours {
            // Al entrar en horario el contador empieza de cero, aunque la última revisión fuera hace rato.
            wasOutsideHours = false
            reset(now: now, settings: settings)
        }

        if settings.idleResetEnabled && idleSeconds >= settings.idleResetSeconds && !isWatchingScreen() {
            // Inactivo: reinicio silencioso. Vale por una pausa larga.
            shortBreaks = 0
            reset(now: now, settings: settings)
            lastIdleWasReset = true
            return false
        }
        lastIdleWasReset = false

        if isAway(for: idleSeconds, settings: settings), !isWatchingScreen(), !isBusy() {
            // Nadie delante: la pausa no sale ante una silla vacía. Se decide al volver.
            awaySeconds = idleSeconds
            if now >= nextBreakAt { return false }
        } else if awaySeconds != nil {
            awaySeconds = nil
            if creditAbsence(now: now, settings: settings) { return false }
        }

        guard now >= nextBreakAt else { return false }
        if isBusy() {
            isWaiting = true
            return false
        }
        if isWaiting {
            isWaiting = false
            isPending = true
            nextBreakAt = now.addingTimeInterval(Self.graceSeconds)
            return false
        }
        if now < nextBreakAt.addingTimeInterval(Self.typingLimit), isTyping() { return false }
        return true
    }

    public func status(now: Date, settings: BreakSettings, calendar: Calendar = .current) -> SchedulerStatus {
        if isOnBreak { return .onBreak }
        if let until = pausedUntil, now < until { return .paused(until: until) }
        if !settings.isWithinWorkingHours(now, calendar: calendar) { return .outsideWorkingHours }
        if isWaiting { return .waiting }
        if !settings.isWithinWorkingHours(nextBreakAt, calendar: calendar) { return .noMoreBreaks }
        if lastIdleWasReset || (awaySeconds != nil && isNear(now: now, settings: settings)) { return .idle }
        return .countingDown(remaining: max(0, nextBreakAt.timeIntervalSince(now)))
    }

    /// ¿Basta esta ausencia para valer por la próxima pausa?
    private func isAway(for seconds: TimeInterval, settings: BreakSettings) -> Bool {
        settings.idleResetEnabled && seconds >= max(Self.shortAbsence, settings.length(isLong: nextIsLong(settings: settings)))
    }

    /// Queda menos de la mitad del tiempo entre pausas.
    private func isNear(now: Date, settings: BreakSettings) -> Bool {
        nextBreakAt.timeIntervalSince(now) < settings.frequencySeconds / 2
    }

    /// Al volver de una ausencia: si la pausa ya tocaba o estaba cerca, vale por hecha. Si acababa de haber una, no cambia nada.
    private func creditAbsence(now: Date, settings: BreakSettings) -> Bool {
        guard isNear(now: now, settings: settings) else { return false }
        if nextIsLong(settings: settings) || !settings.longBreakEnabled { shortBreaks = 0 } else { shortBreaks += 1 }
        reset(now: now, settings: settings)
        return true
    }

    /// ¿La próxima pausa es larga?
    public func nextIsLong(settings: BreakSettings) -> Bool {
        settings.longBreakEnabled && shortBreaks >= settings.longBreakEvery - 1
    }

    /// `isTest`: una pausa de prueba, que no cuenta para llegar a la larga.
    public func startBreak(now: Date, isLong: Bool = false, isTest: Bool = false) {
        guard !isOnBreak else { return }
        // Una pausa a mano no reactiva las pausas detenidas («Detener las pausas» sigue en pie).
        isOnBreak = true
        isLongBreak = isLong
        isTestBreak = isTest
        isWaiting = false
        isPending = false
        breakStartedAt = now
    }

    public func canPostpone(settings: BreakSettings) -> Bool {
        isOnBreak && pausedUntil == nil && postponesUsed < settings.postponeLimit
    }

    /// Pospone la pausa en curso. Devuelve `false` si ya no quedan posposiciones.
    @discardableResult
    public func postpone(now: Date, settings: BreakSettings) -> Bool {
        guard canPostpone(settings: settings) else { return false }
        postponesUsed += 1
        isOnBreak = false
        breakStartedAt = nil
        nextBreakAt = now.addingTimeInterval(settings.postponeSeconds)
        return true
    }

    /// ¿Se puede posponer la próxima pausa antes de que empiece (desde el aviso)?
    public func canPostponeUpcoming(settings: BreakSettings) -> Bool {
        !isOnBreak && pausedUntil == nil && postponesUsed < settings.postponeLimit
    }

    /// Pospone la próxima pausa antes de que empiece. Gasta una posposición, igual que desde la pausa.
    @discardableResult
    public func postponeUpcoming(now: Date, settings: BreakSettings) -> Bool {
        guard canPostponeUpcoming(settings: settings) else { return false }
        postponesUsed += 1
        isWaiting = false
        isPending = false
        nextBreakAt = now.addingTimeInterval(settings.postponeSeconds)
        return true
    }

    public func endBreak(now: Date, settings: BreakSettings) {
        guard isOnBreak else { return }
        isOnBreak = false
        if isLongBreak || !settings.longBreakEnabled { shortBreaks = 0 } else if !isTestBreak { shortBreaks += 1 }
        breakStartedAt = nil
        reset(now: now, settings: settings)
    }

    /// Segundos que le quedan a la pausa en curso (0 cuando ha terminado).
    public func breakRemaining(now: Date, settings: BreakSettings) -> TimeInterval {
        guard let start = breakStartedAt else { return 0 }
        return max(0, settings.length(isLong: isLongBreak) - now.timeIntervalSince(start))
    }

    public func reset(now: Date, settings: BreakSettings) {
        nextBreakAt = now.addingTimeInterval(settings.frequencySeconds)
        postponesUsed = 0
        isWaiting = false
        isPending = false
        awaySeconds = nil
    }

    /// El Mac despertó. Si el reposo duró al menos el tiempo de inactividad elegido, cuenta como
    /// descanso y el contador empieza de cero, aunque la inactividad esté apagada en los ajustes: con el Mac
    /// en reposo no se estaba mirando la pantalla. Si duró menos, vale como cualquier ausencia corta.
    @discardableResult
    public func wake(now: Date, sleptSince: Date, settings: BreakSettings) -> Bool {
        let slept = now.timeIntervalSince(sleptSince)
        guard !isOnBreak else { return false }
        guard slept >= settings.idleResetSeconds else {
            return isAway(for: slept, settings: settings) && creditAbsence(now: now, settings: settings)
        }
        shortBreaks = 0
        reset(now: now, settings: settings)
        return true
    }

    /// La próxima medianoche. No vale sumar 24 horas: los días en que cambia la hora duran 23 o 25.
    public static func tomorrow(after now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86_400))
    }

    public func pause(until: Date) {
        pausedUntil = until
    }

    public func resume(now: Date, settings: BreakSettings) {
        pausedUntil = nil
        reset(now: now, settings: settings)
    }
}
