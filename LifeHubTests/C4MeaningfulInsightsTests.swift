//C4 Meaningful insights use saved completion events, not mutable deadlines or guessed effort.
import XCTest
import SwiftData
@testable import LifeHub

final class C4MeaningfulInsightsTests: XCTestCase {
    private var calendar: Calendar {
        var melbourneCalendar = Calendar(identifier: .gregorian)
        melbourneCalendar.timeZone = TimeZone(identifier: "Australia/Melbourne")!
        return melbourneCalendar
    }

    private func date(_ day: Int, month: Int = 10, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    @MainActor private func done(_ category: LifeCategory, at: Date, deadline: Date?) -> LifeItem {
        let completedItem = LifeItem(title: category.rawValue, category: category, dueDate: date(1))
        completedItem.isCompleted = true
        completedItem.completedAt = at
        completedItem.completedDueDate = deadline
        return completedItem
    }

    @MainActor func testCompletionFreezesDeadlineAcrossEditsAndRepeatedCompletion() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = LifeItemStore(context: container.mainContext)
        var draft = LifeItemDraft(category: .task)
        draft.title = "Deadline"
        draft.dueDate = date(6, hour: 12)
        let id = try store.create(draft: draft)
        try store.complete(id: id, now: date(6, hour: 13))
        let item = try store.item(id: id)
        draft.dueDate = date(9)
        try store.update(id: id, draft: draft)
        try store.complete(id: id, now: date(8))

        XCTAssertEqual(item.completedDueDate, date(6, hour: 12))
        XCTAssertEqual(item.completedAt, date(6, hour: 13))

        let snapshot = InsightsSnapshot(items: [item], now: date(8), calendar: calendar)

        XCTAssertEqual(snapshot.timeliness.late, 1)
        XCTAssertEqual(snapshot.timeliness.onTime, 0)
    }

    @MainActor func testDayCategoryAndDeadlineBreakdownsShareTheSameRecords() {
        let onTimeTask = done(.task, at: date(6, hour: 12), deadline: date(6, hour: 12))
        let lateBill = done(.bill, at: date(6, hour: 13), deadline: date(6, hour: 12))
        let legacy = done(.bill, at: date(7), deadline: nil)
        let snapshot = InsightsSnapshot(
            items: [onTimeTask, lateBill, legacy],
            now: date(8),
            calendar: calendar,
            period: .thisWeek
        )

        XCTAssertEqual(snapshot.totalCompleted, 3)
        XCTAssertEqual(snapshot.dailyCategories.reduce(0) { $0 + $1.count }, 3)
        XCTAssertEqual(snapshot.timeliness.onTime, 1)
        XCTAssertEqual(snapshot.timeliness.late, 1)
        XCTAssertEqual(snapshot.timeliness.unknown, 1)
        XCTAssertEqual(snapshot.timeliness.onTimeRate, 0.5)
        XCTAssertEqual(snapshot.records(on: nil, status: .late).map(\.id), [lateBill.id])
        XCTAssertEqual(snapshot.records(on: date(7), status: .unknown).map(\.id), [legacy.id])

        let bills = InsightsSnapshot(
            items: [onTimeTask, lateBill, legacy],
            now: date(8),
            calendar: calendar,
            period: .thisWeek,
            category: .bill
        )

        XCTAssertEqual(bills.totalCompleted, 2)
        XCTAssertEqual(bills.timeliness.known, 1)
        XCTAssertEqual(bills.categoryTimeliness.first { $0.category == .bill }?.counts.unknown, 1)
    }

    @MainActor func testPartialWeekComparisonUsesTheSameLocalCutoffAcrossDST() {
        let previousEarly = done(.task, at: date(1, hour: 11), deadline: date(2))
        let previousLate = done(.task, at: date(1, hour: 13), deadline: date(2))
        let current = done(.task, at: date(8, hour: 11), deadline: date(9))
        let snapshot = InsightsSnapshot(
            items: [previousEarly, previousLate, current],
            now: date(8, hour: 12),
            calendar: calendar,
            period: .thisWeek
        )

        XCTAssertEqual(snapshot.comparison.previousStart, date(28, month: 9))
        XCTAssertEqual(snapshot.comparison.previousCutoff, date(1, hour: 12))
        XCTAssertEqual(snapshot.comparison.previousTotal, 1)
        XCTAssertEqual(snapshot.comparison.countChange, 0)
        XCTAssertEqual(snapshot.comparison.rateChange, 0)
    }

    @MainActor func testFinishedHistoricalWindowComparesWholePriorWindowAndExcludesBoundary() {
        let prior = done(.bill, at: date(25, month: 9), deadline: date(26, month: 9))
        let edge = done(.bill, at: date(28, month: 9), deadline: date(29, month: 9))
        let snapshot = InsightsSnapshot(items: [prior, edge], now: date(8), calendar: calendar, period: .lastWeek)

        XCTAssertEqual(snapshot.totalCompleted, 1)
        XCTAssertEqual(snapshot.comparison.previousTotal, 1)
        XCTAssertEqual(snapshot.comparison.previousCutoff, date(28, month: 9))
    }

    @MainActor func testLegacyAndEmptyDataDoNotInventRatesOrTrends() {
        let legacy = done(.expiry, at: date(6), deadline: nil)
        let snapshot = InsightsSnapshot(items: [legacy], now: date(8), calendar: calendar)

        XCTAssertNil(snapshot.timeliness.onTimeRate)
        XCTAssertNil(snapshot.comparison.rateChange)
        XCTAssertTrue(snapshot.observations.isEmpty)

        let empty = InsightsSnapshot(items: [], now: date(8), calendar: calendar)

        XCTAssertEqual(empty.comparison.countChange, 0)
        XCTAssertNil(empty.timeliness.onTimeRate)
    }

    //C4 An unsuccessful save must not leave an apparently completed historical event.
    @MainActor func testCompletionDeadlineRollsBackWhenSaveFails() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        var draft = LifeItemDraft(category: .task)
        draft.title = "Rollback"
        draft.dueDate = date(7)
        let id = try LifeItemStore(context: container.mainContext).create(draft: draft)
        let failingStore = LifeItemStore(
            context: container.mainContext,
            persist: { _ in throw ItemError(message: "Fail save") }
        )

        XCTAssertThrowsError(try failingStore.complete(id: id, now: date(6)))

        let item = try failingStore.item(id: id)

        XCTAssertFalse(item.isCompleted)
        XCTAssertNil(item.completedAt)
        XCTAssertNil(item.completedDueDate)
    }

    //C4 Observations require enough known events and match the records a user can inspect.
    @MainActor func testObservationThresholdAndFilteredDrilldownAreConsistent() {
        let records = (0..<5).map { done(.bill, at: date(6, hour: 12 + $0), deadline: date(6, hour: 14)) }
        let snapshot = InsightsSnapshot(items: records, now: date(8), calendar: calendar)

        XCTAssertEqual(snapshot.observations.count, 1)
        XCTAssertEqual(snapshot.observations.first?.status, .late)
        XCTAssertEqual(snapshot.records(on: nil, status: .late).count, 2)
        XCTAssertTrue(snapshot.observations[0].text.contains("2 of 5"))
        XCTAssertTrue(
            InsightsSnapshot(items: Array(records.prefix(4)), now: date(8), calendar: calendar).observations.isEmpty
        )
    }

    @MainActor func testRecurringFutureOccurrenceHasNoCompletedDeadlineAndPersistenceRetainsHistory() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("c4.store")
        var id = UUID()
        do {
            let container = try Persistence.makeContainer(storeURL: url)
            let store = LifeItemStore(context: container.mainContext)
            var draft = LifeItemDraft(category: .routine)
            draft.title = "Walk"
            draft.recurrence = .weekly
            draft.dueDate = date(6)
            id = try store.create(draft: draft)
            try store.complete(id: id, now: date(6, hour: 12))
            let next = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<LifeItem>()).first { !$0.isCompleted })

            XCTAssertNil(next.completedDueDate)
        }
        let container = try Persistence.makeContainer(storeURL: url)
        let item = try LifeItemStore(context: container.mainContext).item(id: id)

        XCTAssertEqual(item.completedDueDate, date(6))
        XCTAssertEqual(
            InsightsSnapshot(
                items: try container.mainContext.fetch(FetchDescriptor<LifeItem>()),
                now: date(8),
                calendar: calendar
            )
            .totalCompleted,
            1
        )
    }
}
