import XCTest
@testable import AfarCore

final class DayPartTests: XCTestCase {
    func testLimits() {
        let expected: [(Int, DayPart)] = [(0, .night), (5, .night), (6, .morning), (10, .morning), (11, .midday), (17, .midday),
                                          (18, .evening), (20, .evening), (21, .night), (23, .night)]
        for (hour, part) in expected { XCTAssertEqual(DayPart.at(hour: hour), part, "A las \(hour)") }
    }

    func testUsesTheCalendarOfTheMac() {
        var santiago = Calendar(identifier: .gregorian)
        santiago.timeZone = TimeZone(secondsFromGMT: -3 * 3600)!
        let date = Date(timeIntervalSince1970: 12 * 3600) // mediodía en Londres, 9 de la mañana en Santiago
        XCTAssertEqual(DayPart.at(date, calendar: santiago), .morning)
    }
}
