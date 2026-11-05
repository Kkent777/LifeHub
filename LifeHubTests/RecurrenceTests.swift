import XCTest
@testable import LifeHub

final class RecurrenceTests: XCTestCase {
    private let melbourne = TimeZone(identifier: "Australia/Melbourne")!
    private let utc = TimeZone(secondsFromGMT: 0)!

    private func instant(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }

    func testMonthlyClampsWithoutLosingOriginalDay() {
        let anchor = instant("2025-01-31T09:15:00Z")
        XCTAssertEqual(
            RecurrenceCalculator.date(anchor: anchor, recurrence: .monthly, index: 1, timeZone: utc),
            instant("2025-02-28T09:15:00Z")
        )
        XCTAssertEqual(
            RecurrenceCalculator.date(anchor: anchor, recurrence: .monthly, index: 2, timeZone: utc),
            instant("2025-03-31T09:15:00Z")
        )
    }

    func testYearlyRestoresLeapDay() {
        let anchor = instant("2024-02-29T12:00:00Z")
        XCTAssertEqual(
            RecurrenceCalculator.date(anchor: anchor, recurrence: .yearly, index: 1, timeZone: utc),
            instant("2025-02-28T12:00:00Z")
        )
        XCTAssertEqual(
            RecurrenceCalculator.date(anchor: anchor, recurrence: .yearly, index: 4, timeZone: utc),
            instant("2028-02-29T12:00:00Z")
        )
    }

    func testNextSkipsDecadesAndIsStrictlyAfterCutoff() throws {
        let anchor = instant("2000-01-01T09:00:00Z")
        let cutoff = instant("2050-01-01T09:00:00Z")
        let result = try XCTUnwrap(
            RecurrenceCalculator.next(anchor: anchor, recurrence: .daily, after: cutoff, minimumIndex: 0, timeZone: utc)
        )
        XCTAssertEqual(result.date, instant("2050-01-02T09:00:00Z"))
        XCTAssertEqual(result.index, 18_264)
    }

    func testNextRespectsMinimumIndexAndRepeatedCallsChooseSameOccurrence() throws {
        let anchor = instant("2025-01-31T09:15:00Z")
        let cutoff = instant("2025-02-01T00:00:00Z")
        let first = try XCTUnwrap(
            RecurrenceCalculator.next(
                anchor: anchor,
                recurrence: .monthly,
                after: cutoff,
                minimumIndex: 4,
                timeZone: utc
            )
        )
        let second = try XCTUnwrap(
            RecurrenceCalculator.next(
                anchor: anchor,
                recurrence: .monthly,
                after: cutoff,
                minimumIndex: 4,
                timeZone: utc
            )
        )
        XCTAssertEqual(first.date, instant("2025-05-31T09:15:00Z"))
        XCTAssertEqual(first.index, 4)
        XCTAssertEqual(second.date, first.date)
        XCTAssertEqual(second.index, first.index)
    }

    func testDailyUsesNextValidTimeInMelbourneSpringGapThenRestoresClock() {
        // Local 02:30 on October 3; October 4 skips from 02:00 to 03:00.
        let anchor = instant("2026-10-02T16:30:00Z")
        XCTAssertEqual(
            RecurrenceCalculator.date(anchor: anchor, recurrence: .daily, index: 1, timeZone: melbourne),
            instant("2026-10-03T16:00:00Z")
        )
        XCTAssertEqual(
            RecurrenceCalculator.date(anchor: anchor, recurrence: .daily, index: 2, timeZone: melbourne),
            instant("2026-10-04T15:30:00Z")
        )
    }

    func testDailyChoosesFirstRepeatedTimeInMelbourneAutumn() {
        let anchor = instant("2026-04-03T15:30:00Z")
        XCTAssertEqual(
            RecurrenceCalculator.date(anchor: anchor, recurrence: .daily, index: 1, timeZone: melbourne),
            instant("2026-04-04T15:30:00Z")
        )
    }

    func testWeeklyPreservesLocalClockAcrossDST() {
        let anchor = instant("2026-09-27T23:00:00Z")  // Monday 09:00.
        XCTAssertEqual(
            RecurrenceCalculator.date(anchor: anchor, recurrence: .weekly, index: 1, timeZone: melbourne),
            instant("2026-10-04T22:00:00Z")
        )
    }

    func testNoneAndInvalidIndices() {
        let anchor = instant("2026-01-01T00:00:00Z")
        XCTAssertEqual(RecurrenceCalculator.date(anchor: anchor, recurrence: .none, index: 0, timeZone: utc), anchor)
        XCTAssertNil(RecurrenceCalculator.date(anchor: anchor, recurrence: .none, index: 1, timeZone: utc))
        XCTAssertNil(RecurrenceCalculator.date(anchor: anchor, recurrence: .daily, index: -1, timeZone: utc))
        XCTAssertNil(RecurrenceCalculator.date(anchor: anchor, recurrence: .weekly, index: Int.max, timeZone: utc))
        XCTAssertNil(
            RecurrenceCalculator.next(anchor: anchor, recurrence: .none, after: anchor, minimumIndex: 0, timeZone: utc)
        )
    }

    func testNextCanReturnAnchorWhenCutoffPrecedesIt() throws {
        let anchor = instant("2026-01-01T00:00:00Z")
        let result = try XCTUnwrap(
            RecurrenceCalculator.next(
                anchor: anchor,
                recurrence: .monthly,
                after: anchor.addingTimeInterval(-1),
                minimumIndex: 0,
                timeZone: utc
            )
        )
        XCTAssertEqual(result.date, anchor)
        XCTAssertEqual(result.index, 0)
    }
}
