import XCTest
@testable import AfarCore

final class BreakSchedulerTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return c
    }()

    /// Jueves 17-12-2026 a la hora indicada.
    func at(_ h: Int, _ m: Int = 0, day: Int = 17) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }

    let s = BreakSettings(workingHoursEnabled: true)

    func testBreakAfterTwentyMinutes() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertFalse(sch.tick(now: t0 + 1199, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: t0 + 1200, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testPostponeOnlyOnce() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertTrue(sch.tick(now: t0 + 1200, idleSeconds: 0, settings: s, calendar: cal))
        sch.startBreak(now: t0 + 1200)
        XCTAssertTrue(sch.canPostpone(settings: s))
        XCTAssertTrue(sch.postpone(now: t0 + 1205, settings: s))
        // Vuelve 60 s después.
        XCTAssertFalse(sch.tick(now: t0 + 1264, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: t0 + 1265, idleSeconds: 0, settings: s, calendar: cal))
        sch.startBreak(now: t0 + 1265)
        XCTAssertFalse(sch.canPostpone(settings: s))
        XCTAssertFalse(sch.postpone(now: t0 + 1266, settings: s))
        XCTAssertTrue(sch.isOnBreak)
        // Al terminar la pausa se recupera la posposición para la siguiente.
        sch.endBreak(now: t0 + 1290, settings: s)
        XCTAssertTrue(sch.tick(now: t0 + 1290 + 1200, idleSeconds: 0, settings: s, calendar: cal))
        sch.startBreak(now: t0 + 2490)
        XCTAssertTrue(sch.canPostpone(settings: s))
    }

    func testPostponeFromWarningSharesLimit() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertTrue(sch.postponeUpcoming(now: t0 + 1192, settings: s))
        XCTAssertFalse(sch.tick(now: t0 + 1251, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertFalse(sch.canPostponeUpcoming(settings: s))
        XCTAssertFalse(sch.postponeUpcoming(now: t0 + 1251, settings: s))
        XCTAssertTrue(sch.tick(now: t0 + 1252, idleSeconds: 0, settings: s, calendar: cal))
        sch.startBreak(now: t0 + 1252)
        XCTAssertFalse(sch.canPostpone(settings: s)) // ya se usó en el aviso
        XCTAssertFalse(sch.postponeUpcoming(now: t0 + 1253, settings: s)) // no toca una pausa en curso
        XCTAssertTrue(sch.isOnBreak)
        sch.endBreak(now: t0 + 1272, settings: s)
        XCTAssertTrue(sch.canPostponeUpcoming(settings: s))
    }

    func testPendingAfterWaiting() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        sch.tick(now: t0 + 1200, idleSeconds: 0, isBusy: true, settings: s, calendar: cal)
        XCTAssertFalse(sch.isPending)
        sch.tick(now: t0 + 1300, idleSeconds: 0, isBusy: false, settings: s, calendar: cal)
        XCTAssertTrue(sch.isPending)
        XCTAssertTrue(sch.postponeUpcoming(now: t0 + 1302, settings: s))
        XCTAssertFalse(sch.isPending)
    }

    func testNoBreaksOutsideWorkingHours() {
        let t0 = at(9, 30)
        let sch = BreakScheduler(settings: s, now: t0)
        for i in stride(from: 0, through: 1799, by: 1) {
            XCTAssertFalse(sch.tick(now: t0 + Double(i), idleSeconds: 0, settings: s, calendar: cal))
        }
        // 10:00 en punto (la app programa ahí una revisión): empieza a contar desde cero.
        XCTAssertFalse(sch.tick(now: at(10), idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: at(10), settings: s, calendar: cal), .countingDown(remaining: 1200))
        XCTAssertFalse(sch.tick(now: at(10, 19), idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: at(10, 20), idleSeconds: 0, settings: s, calendar: cal))
        // 23:00 en adelante: nada.
        let late = BreakScheduler(settings: s, now: at(22, 59))
        XCTAssertFalse(late.tick(now: at(23, 30), idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertEqual(late.status(now: at(23, 30), settings: s, calendar: cal), .outsideWorkingHours)
    }

    func testWorkingHoursEdges() {
        XCTAssertFalse(s.isWithinWorkingHours(at(9, 59), calendar: cal))
        XCTAssertTrue(s.isWithinWorkingHours(at(10, 0), calendar: cal))
        XCTAssertTrue(s.isWithinWorkingHours(at(22, 59), calendar: cal))
        XCTAssertFalse(s.isWithinWorkingHours(at(23, 0), calendar: cal))
        var noThursday = s
        noThursday.workDays.remove(5) // jueves
        XCTAssertFalse(noThursday.isWithinWorkingHours(at(12), calendar: cal))
        var untilMidnight = s
        untilMidnight.workToMinutes = 0
        XCTAssertTrue(untilMidnight.isWithinWorkingHours(at(23, 59), calendar: cal))
        XCTAssertFalse(untilMidnight.isWithinWorkingHours(at(9, 59), calendar: cal))
        var overnight = s
        overnight.workFromMinutes = 22 * 60
        overnight.workToMinutes = 2 * 60
        XCTAssertTrue(overnight.isWithinWorkingHours(at(23), calendar: cal))
        XCTAssertTrue(overnight.isWithinWorkingHours(at(1), calendar: cal))
        XCTAssertFalse(overnight.isWithinWorkingHours(at(12), calendar: cal))
    }

    func testIdleResetsCounterSilently() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        sch.tick(now: t0 + 900, idleSeconds: 0, settings: s, calendar: cal)
        // 10 min sin tocar nada: reinicio.
        XCTAssertFalse(sch.tick(now: t0 + 1300, idleSeconds: 600, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: t0 + 1300, settings: s, calendar: cal), .idle)
        // Vuelve el usuario: cuenta 20 min completos desde el último segundo inactivo.
        XCTAssertFalse(sch.tick(now: t0 + 1301, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertFalse(sch.tick(now: t0 + 1300 + 1199, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: t0 + 1300 + 1200, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testIdleBelowThresholdDoesNotReset() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertTrue(sch.tick(now: t0 + 1200, idleSeconds: 119, settings: s, calendar: cal)) // leer un rato no es irse
    }

    func testShortAbsenceCountsAsBreak() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        // Toca la pausa y no hay nadie: no sale, ni al volver.
        XCTAssertFalse(sch.tick(now: t0 + 1200, idleSeconds: 180, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: t0 + 1200, settings: s, calendar: cal), .idle)
        XCTAssertFalse(sch.tick(now: t0 + 1230, idleSeconds: 210, settings: s, calendar: cal))
        XCTAssertFalse(sch.tick(now: t0 + 1260, idleSeconds: 1, settings: s, calendar: cal))
        XCTAssertFalse(sch.tick(now: t0 + 1260 + 1199, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: t0 + 1260 + 1200, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testAbsenceJustBeforeTheBreakCounts() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        sch.tick(now: t0 + 1100, idleSeconds: 150, settings: s, calendar: cal)
        XCTAssertFalse(sch.tick(now: t0 + 1130, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertFalse(sch.tick(now: t0 + 1200, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: t0 + 2330, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testAbsenceRightAfterABreakChangesNothing() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        sch.tick(now: t0 + 300, idleSeconds: 200, settings: s, calendar: cal)
        XCTAssertEqual(sch.status(now: t0 + 300, settings: s, calendar: cal), .countingDown(remaining: 900))
        sch.tick(now: t0 + 330, idleSeconds: 0, settings: s, calendar: cal)
        XCTAssertTrue(sch.tick(now: t0 + 1200, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testListeningOrWatchingIsNotAnAbsence() {
        let t0 = at(12)
        let call = BreakScheduler(settings: s, now: t0)
        XCTAssertFalse(call.tick(now: t0 + 1200, idleSeconds: 400, isBusy: true, settings: s, calendar: cal))
        XCTAssertEqual(call.status(now: t0 + 1200, settings: s, calendar: cal), .waiting)
        let video = BreakScheduler(settings: s, now: t0)
        XCTAssertTrue(video.tick(now: t0 + 1200, idleSeconds: 400, isWatchingScreen: true, settings: s, calendar: cal))
        var off = s
        off.idleResetEnabled = false
        let always = BreakScheduler(settings: off, now: t0)
        XCTAssertTrue(always.tick(now: t0 + 1200, idleSeconds: 400, settings: off, calendar: cal))
    }

    func testAbsenceAndLongBreaks() {
        var long = s
        long.longBreakEnabled = true
        long.longBreakEvery = 2
        let sch = BreakScheduler(settings: long, now: at(12))
        sch.tick(now: at(12, 20), idleSeconds: 180, settings: long, calendar: cal)
        sch.tick(now: at(12, 21), idleSeconds: 0, settings: long, calendar: cal)
        XCTAssertTrue(sch.nextIsLong(settings: long)) // valió por la corta
        // Tres minutos no bastan para una larga de cinco; seis, sí.
        XCTAssertTrue(sch.tick(now: at(12, 41), idleSeconds: 180, settings: long, calendar: cal))
        XCTAssertFalse(sch.tick(now: at(12, 41), idleSeconds: 360, settings: long, calendar: cal))
        XCTAssertFalse(sch.tick(now: at(12, 42), idleSeconds: 0, settings: long, calendar: cal))
        XCTAssertFalse(sch.nextIsLong(settings: long))
    }

    func testShortSleepNearTheBreakCounts() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertTrue(sch.wake(now: t0 + 1260, sleptSince: t0 + 960, settings: s))
        XCTAssertFalse(sch.tick(now: t0 + 1261, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testNoScheduleByDefault() {
        XCTAssertTrue(BreakSettings().isWithinWorkingHours(at(4), calendar: cal))
    }

    func testWatchingScreenKeepsCounting() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        // Video sin tocar el Mac: el contador sigue.
        XCTAssertFalse(sch.tick(now: t0 + 900, idleSeconds: 900, isWatchingScreen: true, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: t0 + 900, settings: s, calendar: cal), .countingDown(remaining: 300))
        XCTAssertTrue(sch.tick(now: t0 + 1200, idleSeconds: 1200, isWatchingScreen: true, settings: s, calendar: cal))
    }

    func testIdleResetsWhenVideoStops() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        sch.tick(now: t0 + 900, idleSeconds: 900, isWatchingScreen: true, settings: s, calendar: cal)
        XCTAssertFalse(sch.tick(now: t0 + 930, idleSeconds: 930, isWatchingScreen: false, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: t0 + 930, settings: s, calendar: cal), .idle)
    }

    func testWaitsWhileBusy() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertFalse(sch.tick(now: t0 + 1200, idleSeconds: 0, isBusy: true, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: t0 + 1200, settings: s, calendar: cal), .waiting)
        XCTAssertFalse(sch.tick(now: t0 + 3000, idleSeconds: 0, isBusy: true, settings: s, calendar: cal))
        // Termina la llamada: unos segundos de margen y pausa.
        XCTAssertFalse(sch.tick(now: t0 + 3005, idleSeconds: 0, isBusy: false, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: t0 + 3005, settings: s, calendar: cal), .countingDown(remaining: 10))
        XCTAssertTrue(sch.tick(now: t0 + 3015, idleSeconds: 0, isBusy: false, settings: s, calendar: cal))
    }

    func testBusyBeforeTimeDoesNotMatter() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertFalse(sch.tick(now: t0 + 600, idleSeconds: 0, isBusy: true, settings: s, calendar: cal))
        XCTAssertFalse(sch.isWaiting)
        XCTAssertTrue(sch.tick(now: t0 + 1200, idleSeconds: 0, isBusy: false, settings: s, calendar: cal))
    }

    func testResetAndManualBreakEndWaiting() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        sch.tick(now: t0 + 1200, idleSeconds: 0, isBusy: true, settings: s, calendar: cal)
        sch.reset(now: t0 + 1201, settings: s)
        XCTAssertFalse(sch.isWaiting)
        sch.tick(now: t0 + 2401, idleSeconds: 0, isBusy: true, settings: s, calendar: cal)
        XCTAssertTrue(sch.isWaiting)
        sch.startBreak(now: t0 + 2402)
        XCTAssertFalse(sch.isWaiting)
    }

    func testCounterStartsFullWhenHoursBegin() {
        // Fuera de horario se revisa pocas veces: la última pudo ser 8 minutos antes de las 10:00.
        let sch = BreakScheduler(settings: s, now: at(9))
        XCTAssertFalse(sch.tick(now: at(9, 52), idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertFalse(sch.tick(now: at(10), idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: at(10), settings: s, calendar: cal), .countingDown(remaining: 1200))
        XCTAssertFalse(sch.tick(now: at(10, 19), idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: at(10, 20), idleSeconds: 0, settings: s, calendar: cal))
    }

    func testNextWorkingStart() {
        XCTAssertEqual(s.nextWorkingStart(after: at(8), calendar: cal), at(10))
        XCTAssertEqual(s.nextWorkingStart(after: at(23, 30), calendar: cal), at(10, 0, day: 18))
        var monday = s
        monday.workDays = [2]
        XCTAssertEqual(monday.nextWorkingStart(after: at(12), calendar: cal), at(10, 0, day: 21))
        monday.workDays = []
        XCTAssertNil(monday.nextWorkingStart(after: at(12), calendar: cal))
    }

    func testPauseAndResume() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        sch.pause(until: t0 + 3600)
        XCTAssertFalse(sch.tick(now: t0 + 1200, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: t0 + 1200, settings: s, calendar: cal), .paused(until: t0 + 3600))
        // Al acabar la pausa larga, contador desde cero.
        XCTAssertFalse(sch.tick(now: t0 + 3600, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: t0 + 4800, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testNoMoreBreaksWhenNextFallsOutsideHours() {
        // Horario hasta las 23:00: a las 22:55 la próxima caería a las 23:15.
        let sch = BreakScheduler(settings: s, now: at(22, 55))
        XCTAssertEqual(sch.status(now: at(22, 59), settings: s, calendar: cal), .noMoreBreaks)
        XCTAssertFalse(sch.tick(now: at(22, 59), idleSeconds: 700, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: at(22, 59), settings: s, calendar: cal), .noMoreBreaks)
        XCTAssertFalse(sch.tick(now: at(23, 15), idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: at(23, 15), settings: s, calendar: cal), .outsideWorkingHours)
        // Justo a las 23:00 ya es fuera; un minuto antes, todavía hay pausa.
        let edge = BreakScheduler(settings: s, now: at(22, 40))
        XCTAssertEqual(edge.status(now: at(22, 41), settings: s, calendar: cal), .noMoreBreaks)
        let last = BreakScheduler(settings: s, now: at(22, 39))
        XCTAssertEqual(last.status(now: at(22, 41), settings: s, calendar: cal), .countingDown(remaining: 1080))
        // Sin horario, o con uno que cruza la medianoche, la cuenta sigue.
        var free = s
        free.workingHoursEnabled = false
        let always = BreakScheduler(settings: free, now: at(22, 55))
        XCTAssertEqual(always.status(now: at(22, 59), settings: free, calendar: cal), .countingDown(remaining: 960))
        var night = s
        night.workToMinutes = 120
        let late = BreakScheduler(settings: night, now: at(23, 50))
        XCTAssertEqual(late.status(now: at(23, 55), settings: night, calendar: cal), .countingDown(remaining: 900))
    }

    func testBreakRemaining() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        sch.startBreak(now: t0)
        XCTAssertEqual(sch.breakRemaining(now: t0 + 5, settings: s), 15)
        XCTAssertEqual(sch.breakRemaining(now: t0 + 25, settings: s), 0)
        XCTAssertFalse(sch.tick(now: t0 + 5000, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.isOnBreak, "la pausa la termina la app (al cerrarse la ventana), no el reloj")
    }

    func testWakeAfterLongSleepResetsCounter() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertTrue(sch.wake(now: t0 + 7200, sleptSince: t0 + 600, settings: s))
        XCTAssertFalse(sch.tick(now: t0 + 7200, idleSeconds: 0, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: t0 + 7200 + 1200, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testWakeAfterShortSleepKeepsCounter() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertFalse(sch.wake(now: t0 + 660, sleptSince: t0 + 600, settings: s))
        XCTAssertTrue(sch.tick(now: t0 + 1200, idleSeconds: 0, settings: s, calendar: cal))
    }

    func testManualBreakKeepsLongPause() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        sch.pause(until: t0 + 7200)
        sch.startBreak(now: t0 + 60)
        XCTAssertEqual(sch.status(now: t0 + 60, settings: s, calendar: cal), .onBreak)
        XCTAssertFalse(sch.canPostpone(settings: s))
        sch.endBreak(now: t0 + 80, settings: s)
        XCTAssertEqual(sch.status(now: t0 + 80, settings: s, calendar: cal), .paused(until: t0 + 7200))
    }

    func testWaitsForTypingButNotForever() {
        let t0 = at(12)
        let sch = BreakScheduler(settings: s, now: t0)
        XCTAssertFalse(sch.tick(now: t0 + 1200, idleSeconds: 0, isTyping: true, settings: s, calendar: cal))
        XCTAssertEqual(sch.status(now: t0 + 1200, settings: s, calendar: cal), .countingDown(remaining: 0))
        XCTAssertFalse(sch.tick(now: t0 + 1259, idleSeconds: 0, isTyping: true, settings: s, calendar: cal))
        XCTAssertTrue(sch.tick(now: t0 + 1260, idleSeconds: 0, isTyping: true, settings: s, calendar: cal))
        // Si se deja de escribir antes, la pausa llega enseguida.
        let other = BreakScheduler(settings: s, now: t0)
        XCTAssertFalse(other.tick(now: t0 + 1200, idleSeconds: 0, isTyping: true, settings: s, calendar: cal))
        XCTAssertTrue(other.tick(now: t0 + 1205, idleSeconds: 0, isTyping: false, settings: s, calendar: cal))
    }

    /// Hace una pausa completa y dice si fue larga.
    private func takeBreak(_ sch: BreakScheduler, _ settings: BreakSettings, at now: Date, isTest: Bool = false) -> Bool {
        let isLong = !isTest && sch.nextIsLong(settings: settings)
        sch.startBreak(now: now, isLong: isLong, isTest: isTest)
        sch.endBreak(now: now + settings.length(isLong: isLong), settings: settings)
        return isLong
    }

    func testOneInThreeBreaksIsLong() {
        var long = s
        long.longBreakEnabled = true
        let sch = BreakScheduler(settings: long, now: at(12))
        XCTAssertEqual((0..<6).map { takeBreak(sch, long, at: at(12, 20 + $0)) }, [false, false, true, false, false, true])
        // Apagadas (como vienen), nunca hay una larga.
        let off = BreakScheduler(settings: s, now: at(12))
        XCTAssertFalse((0..<6).map { takeBreak(off, s, at: at(12, 20 + $0)) }.contains(true))
    }

    func testLongBreakLengthAndPostpone() {
        var long = s
        long.longBreakEnabled = true
        long.longBreakEvery = 2
        let sch = BreakScheduler(settings: long, now: at(12))
        XCTAssertFalse(takeBreak(sch, long, at: at(12, 20)))
        sch.startBreak(now: at(12, 40), isLong: sch.nextIsLong(settings: long))
        XCTAssertTrue(sch.isLongBreak)
        XCTAssertEqual(sch.breakRemaining(now: at(12, 41), settings: long), 240)
        // Pospuesta, vuelve siendo larga.
        XCTAssertTrue(sch.postpone(now: at(12, 41), settings: long))
        XCTAssertTrue(sch.nextIsLong(settings: long))
    }

    func testRestAndTestsDoNotBringLongBreakCloser() {
        var long = s
        long.longBreakEnabled = true
        long.longBreakEvery = 2
        let sch = BreakScheduler(settings: long, now: at(12))
        XCTAssertFalse(takeBreak(sch, long, at: at(12, 5), isTest: true))
        XCTAssertFalse(sch.nextIsLong(settings: long))
        XCTAssertFalse(takeBreak(sch, long, at: at(12, 20)))
        XCTAssertTrue(sch.nextIsLong(settings: long))
        // Diez minutos lejos del Mac valen por la pausa larga.
        sch.tick(now: at(12, 32), idleSeconds: 600, settings: long, calendar: cal)
        XCTAssertFalse(sch.nextIsLong(settings: long))
        XCTAssertFalse(takeBreak(sch, long, at: at(12, 55)))
        XCTAssertTrue(sch.wake(now: at(14), sleptSince: at(13), settings: long))
        XCTAssertFalse(sch.nextIsLong(settings: long))
    }
}
