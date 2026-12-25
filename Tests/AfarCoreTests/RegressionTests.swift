import XCTest
@testable import AfarCore

/// Casos raros que fallaban hasta la 3.20.
final class RegressionTests: XCTestCase {
    private var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Santiago")!; return c }()
    private func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }
    private var t0: Date { at(2026, 12, 16, 12) }

    /// Atrasar el reloj del Mac no debe dejar horas sin pausas.
    func testClockSetBack() {
        let s = BreakSettings(), sch = BreakScheduler(settings: BreakSettings(), now: t0)
        let back = t0 - 3 * 3600
        sch.tick(now: back, idleSeconds: 0, settings: s, calendar: cal)
        XCTAssertLessThanOrEqual(sch.nextBreakAt.timeIntervalSince(back), s.frequencySeconds)
    }

    /// Una llamada de voz larga sin tocar el Mac no es una ausencia: la pausa pendiente sigue pendiente.
    func testLongCallWithoutTouchingIsNotAnAbsence() {
        let s = BreakSettings(), sch = BreakScheduler(settings: BreakSettings(), now: t0)
        for minutes in [5.0, 10, 20] {
            sch.tick(now: t0 + 900 + minutes * 60, idleSeconds: minutes * 60, isWatchingScreen: true, isBusy: true, settings: s, calendar: cal)
        }
        XCTAssertTrue(sch.isWaiting)
    }

    /// Con «Reiniciar el contador si no uso el Mac» apagado, abrir la tapa tras una noche no debe traer una pausa al instante.
    func testWakeAfterNightWithIdleResetOff() {
        var s = BreakSettings(); s.idleResetEnabled = false
        let sch = BreakScheduler(settings: s, now: t0)
        sch.wake(now: t0 + 9 * 3600, sleptSince: t0 + 600, settings: s)
        XCTAssertFalse(sch.tick(now: t0 + 9 * 3600 + 1, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testUntilTomorrowOnLongDay() { // sábado 4 de abril de 2026 dura 25 horas
        let now = at(2026, 4, 4, 0, 30)
        XCTAssertEqual(BreakScheduler.tomorrow(after: now, calendar: cal), at(2026, 4, 5, 0))
    }
    func testUntilTomorrowOnShortDay() { // el domingo 6 de septiembre de 2026 dura 23 horas
        let now = at(2026, 9, 5, 23, 30)
        XCTAssertEqual(BreakScheduler.tomorrow(after: now, calendar: cal), cal.startOfDay(for: at(2026, 9, 6, 12)))
    }

    /// «De 10:00 a 10:00»: son 24 horas, no un horario vacío.
    func testSameStartAndEnd() {
        let s = BreakSettings(workingHoursEnabled: true, workFromMinutes: 600, workToMinutes: 600)
        XCTAssertTrue(s.isWithinWorkingHours(t0, calendar: cal))
    }
}
