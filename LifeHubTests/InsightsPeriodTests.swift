import XCTest
@testable import LifeHub

final class InsightsPeriodTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 1  // Insights deliberately uses Monday even in Sunday-first locales.
        return calendar
    }

    private func date(_ day: Int, month: Int = 10, hour: Int = 0, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    @MainActor private func completed(_ category: LifeCategory, at date: Date?) -> LifeItem {
        let item = LifeItem(title: "Finished", category: category, dueDate: self.date(1))
        item.isCompleted = true
        item.completedAt = date
        return item
    }

    // Catches rolling seven-day windows being mislabeled as this calendar week.
    @MainActor func testThisWeekUsesMondayThroughSundayAndExcludesFutureCompletionTimes() {
        let now = date(8, hour: 12)  // Thursday; this week starts Monday 5 October.
        let pending = LifeItem(title: "Pending", category: .bill, dueDate: date(1))
        pending.completedAt = date(6)
        let snapshot = InsightsSnapshot(
            items: [
                completed(.task, at: date(4, hour: 23, minute: 59)), completed(.task, at: date(5)),
                completed(.bill, at: now), completed(.routine, at: now.addingTimeInterval(1)),
                completed(.expiry, at: date(11)), completed(.task, at: nil), pending
            ],
            now: now,
            calendar: calendar,
            period: .thisWeek
        )

        XCTAssertEqual(snapshot.days.map(\.date), [5, 6, 7, 8, 9, 10, 11].map { date($0) })
        XCTAssertEqual(snapshot.days.map(\.count), [1, 0, 0, 1, 0, 0, 0])
        XCTAssertEqual(snapshot.totalCompleted, 2)
        XCTAssertEqual(snapshot.categoryTimeliness.map(\.counts.total), [1, 1, 0, 0])
        XCTAssertEqual(snapshot.active, 1)
        XCTAssertEqual(snapshot.overdue, 1)
    }

    // Catches inclusive end bounds, due-date grouping, and active-category distribution.
    @MainActor func testLastWeekCountsCompletedAtWithinPreviousMondaySundayOnly() {
        let snapshot = InsightsSnapshot(
            items: [
                completed(.task, at: date(27, month: 9, hour: 23, minute: 59)),
                completed(.bill, at: date(28, month: 9)), completed(.routine, at: date(4, hour: 23, minute: 59)),
                completed(.routine, at: date(5)), LifeItem(title: "Active bill", category: .bill)
            ],
            now: date(8, hour: 12),
            calendar: calendar,
            period: .lastWeek
        )

        XCTAssertEqual(snapshot.days.first?.date, date(28, month: 9))
        XCTAssertEqual(snapshot.days.last?.date, date(4))
        XCTAssertEqual(snapshot.days.map(\.count), [1, 0, 0, 0, 0, 0, 1])
        XCTAssertEqual(snapshot.totalCompleted, 2)
        XCTAssertEqual(snapshot.categoryTimeliness.map(\.counts.total), [0, 1, 0, 1])
    }

    @MainActor func testEmptyPeriodHasSevenZeroBarsAndZeroCategoryDistribution() {
        let snapshot = InsightsSnapshot(items: [], now: date(8), calendar: calendar, period: .thisWeek)
        XCTAssertEqual(snapshot.days.map(\.count), [0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(snapshot.totalCompleted, 0)
        XCTAssertEqual(snapshot.categoryTimeliness.map(\.counts.total), [0, 0, 0, 0])
    }

    // Catches elapsed-24-hour arithmetic across daylight saving.
    @MainActor func testWeekBarsUseLocalCalendarDaysAcrossDaylightSaving() {
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = TimeZone(identifier: "Australia/Melbourne")!
        let now = localCalendar.date(from: DateComponents(year: 2026, month: 10, day: 8, hour: 12))!
        let snapshot = InsightsSnapshot(items: [], now: now, calendar: localCalendar, period: .lastWeek)
        XCTAssertEqual(snapshot.days.map { localCalendar.component(.day, from: $0.date) }, [28, 29, 30, 1, 2, 3, 4])
        XCTAssertTrue(snapshot.days.allSatisfy { localCalendar.component(.hour, from: $0.date) == 0 })
    }
}
