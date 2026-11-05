//C4 Verifies the extension against hand-checked dates and real model records.
import XCTest
@testable import LifeHub

final class C4InsightsTests: XCTestCase {
    private var calendar: Calendar {
        var melbourneCalendar = Calendar(identifier: .gregorian)
        melbourneCalendar.timeZone = TimeZone(identifier: "Australia/Melbourne")!
        return melbourneCalendar
    }

    private func date(_ day: Int, month: Int = 10, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    @MainActor private func done(_ title: String, _ category: LifeCategory, _ completedAt: Date?) -> LifeItem {
        let item = LifeItem(title: title, category: category, dueDate: date(1))
        item.isCompleted = true
        item.completedAt = completedAt
        return item
    }

    //C4 Counts, bars, categories and drilldown must all describe the same filtered records.
    @MainActor func testCategorySelectionAndDayDrilldownAgreeWithTotals() {
        let bill = done("Rent", .bill, date(6, hour: 13))
        let task = done("Study", .task, date(6, hour: 14))
        let second = done("Phone", .bill, date(7))
        let snapshot = InsightsSnapshot(
            items: [bill, task, second],
            now: date(8, hour: 12),
            calendar: calendar,
            period: .thisWeek,
            category: .bill
        )
        XCTAssertEqual(snapshot.totalCompleted, 2)
        XCTAssertEqual(snapshot.days.map(\.count), [0, 1, 1, 0, 0, 0, 0])
        XCTAssertEqual(snapshot.categoryTimeliness.map(\.category), [.bill])
        XCTAssertEqual(snapshot.categoryTimeliness.map(\.counts.total), [2])
        XCTAssertEqual(snapshot.records(on: date(6, hour: 23)).map(\.id), [bill.id])
        XCTAssertTrue(snapshot.records(on: date(4)).isEmpty)
        XCTAssertEqual(snapshot.records(on: nil).map(\.id), [second.id, bill.id])
    }

    //C4 Thirty-day windows use local days, including the spring DST transition.
    @MainActor func testThirtyDayWindowAndEarlierPeriodHaveExclusiveBounds() {
        let now = date(8, hour: 12)
        let snapshot = InsightsSnapshot(
            items: [
                done("Before", .task, date(8, month: 9, hour: 23)), done("First", .task, date(9, month: 9)),
                done("Last", .task, now), done("Future", .task, now.addingTimeInterval(1)), done("Missing", .task, nil)
            ],
            now: now,
            calendar: calendar,
            period: .lastThirtyDays
        )
        XCTAssertEqual(snapshot.periodStart, date(9, month: 9))
        XCTAssertEqual(snapshot.periodEnd, date(9))
        XCTAssertEqual(snapshot.days.count, 30)
        XCTAssertEqual(snapshot.totalCompleted, 2)
        XCTAssertTrue(snapshot.days.allSatisfy { calendar.component(.hour, from: $0.date) == 0 })
        let previous = InsightsSnapshot(
            items: [],
            now: now,
            calendar: calendar,
            period: .lastThirtyDays,
            periodOffset: -1
        )
        XCTAssertEqual(previous.periodStart, date(10, month: 8))
        XCTAssertEqual(previous.periodEnd, date(9, month: 9))
    }

    //C4 Future paging is clamped and seven-day history does not overlap.
    @MainActor func testRollingHistoryAndPositiveOffsetClamp() {
        let previous = InsightsSnapshot(
            items: [],
            now: date(8),
            calendar: calendar,
            period: .lastSevenDays,
            periodOffset: -1
        )
        XCTAssertEqual(previous.periodStart, date(25, month: 9))
        XCTAssertEqual(previous.periodEnd, date(2))
        let current = InsightsSnapshot(items: [], now: date(8), calendar: calendar, period: .thisWeek, periodOffset: 1)
        XCTAssertEqual(current.periodStart, date(5))
    }

    //C4 Choosing an older day must reveal its annotation rather than leave it off-screen.
    @MainActor func testSelectedHistoricalDayRevealsAnInRangeViewport() {
        let summary = InsightsSnapshot(items: [], now: date(8), calendar: calendar, period: .lastThirtyDays)
        XCTAssertEqual(summary.viewportStart(revealing: date(9, month: 9), currentStart: date(2)), date(9, month: 9))
        XCTAssertEqual(summary.viewportStart(revealing: date(22, month: 9), currentStart: date(2)), date(19, month: 9))
        XCTAssertEqual(summary.viewportStart(revealing: date(6), currentStart: date(2)), date(2))
    }

    //C4 At midnight, an expired selected day must remain distinct from an all-days request.
    @MainActor func testRollingSelectionExpiresAcrossMidnightWithoutExpandingHistory() {
        for period in [InsightPeriod.lastSevenDays, .lastThirtyDays] {
            let first = period == .lastSevenDays ? date(2) : date(9, month: 9)
            let expired = done("Oldest completion", .task, first)
            let retained = done("Still in range", .bill, date(8, hour: 12))
            let before = InsightsSnapshot(
                items: [expired, retained],
                now: date(8, hour: 23),
                calendar: calendar,
                period: period
            )
            XCTAssertEqual(before.records(on: first).map(\.id), [expired.id])
            let after = InsightsSnapshot(items: [expired, retained], now: date(9), calendar: calendar, period: period)
            XCTAssertNil(after.selectedDay(for: first))
            XCTAssertTrue(after.records(on: first).isEmpty)
            XCTAssertEqual(after.records(on: nil).map(\.id), [retained.id])
            XCTAssertEqual(after.selectedDay(for: date(8)), date(8))
        }
    }

    //C4 A recurring completion counts once; its active next occurrence is not completion history.
    @MainActor func testRecurringHistoryAndDataChangesRemainConsistent() {
        let first = done("Weekly walk", .routine, date(6))
        let next = LifeItem(title: "Weekly walk", category: .routine, dueDate: date(13))
        let before = InsightsSnapshot(items: [first, next], now: date(8), calendar: calendar, period: .thisWeek)
        XCTAssertEqual(before.totalCompleted, 1)
        XCTAssertEqual(before.records(on: nil).map(\.id), [first.id])
        let after = InsightsSnapshot(items: [next], now: date(8), calendar: calendar, period: .thisWeek)
        XCTAssertEqual(after.totalCompleted, 0)
        XCTAssertTrue(after.records(on: nil).isEmpty)
    }
}
