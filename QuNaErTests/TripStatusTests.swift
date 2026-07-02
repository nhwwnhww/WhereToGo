import XCTest
@testable import QuNaEr

final class TripStatusTests: XCTestCase {
    func testUpcomingTripStatusAndPresentation() {
        let trip = makeTrip(start: date(2026, 7, 10), end: date(2026, 7, 12))
        let referenceDate = date(2026, 7, 8)

        XCTAssertEqual(trip.status(relativeTo: referenceDate), .upcoming)
        XCTAssertEqual(trip.daysRemaining(relativeTo: referenceDate), 2)
        XCTAssertEqual(trip.durationDays, 3)
        XCTAssertEqual(
            TripStatusFormatter.presentation(for: trip, relativeTo: referenceDate).fullText,
            "未开始：还有 2 天出发"
        )
    }

    func testOngoingTripStatusAndPresentation() {
        let trip = makeTrip(start: date(2026, 7, 10), end: date(2026, 7, 12))
        let referenceDate = date(2026, 7, 11)

        XCTAssertEqual(trip.status(relativeTo: referenceDate), .ongoing)
        XCTAssertEqual(trip.daysRemaining(relativeTo: referenceDate), 1)
        XCTAssertEqual(trip.durationDays, 3)
        XCTAssertEqual(
            TripStatusFormatter.presentation(for: trip, relativeTo: referenceDate).fullText,
            "进行中：第 2 天 / 共 3 天"
        )
    }

    func testCompletedTripStatusAndPresentation() {
        let trip = makeTrip(start: date(2026, 7, 10), end: date(2026, 7, 12))
        let referenceDate = date(2026, 7, 14)

        XCTAssertEqual(trip.status(relativeTo: referenceDate), .completed)
        XCTAssertNil(trip.daysRemaining(relativeTo: referenceDate))
        XCTAssertEqual(trip.durationDays, 3)
        XCTAssertEqual(
            TripStatusFormatter.presentation(for: trip, relativeTo: referenceDate).fullText,
            "已结束：已结束 2 天"
        )
    }

    func testSingleDayTripStatusAndPresentation() {
        let trip = makeTrip(start: date(2026, 7, 10), end: date(2026, 7, 10))
        let referenceDate = date(2026, 7, 10)

        XCTAssertEqual(trip.status(relativeTo: referenceDate), .ongoing)
        XCTAssertEqual(trip.daysRemaining(relativeTo: referenceDate), 0)
        XCTAssertEqual(trip.durationDays, 1)
        XCTAssertEqual(
            TripStatusFormatter.presentation(for: trip, relativeTo: referenceDate).fullText,
            "进行中：第 1 天 / 共 1 天"
        )
    }

    private func makeTrip(start: Date, end: Date) -> Trip {
        Trip(name: "Test Trip", startDate: start, endDate: end)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.calendar = Calendar.current
        components.timeZone = Calendar.current.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12

        guard let date = Calendar.current.date(from: components) else {
            XCTFail("Unable to build test date")
            return Date(timeIntervalSince1970: 0)
        }

        return date
    }
}
