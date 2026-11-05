import XCTest
import SwiftData
@testable import LifeHub

final class ItemWorkflowTests: XCTestCase {
    @MainActor func testValidationAndDecimalRoundTrip() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = LifeItemStore(context: container.mainContext)
        var draft = LifeItemDraft(category: .bill)
        XCTAssertThrowsError(try store.create(draft: draft))
        draft.title = "  Phone bill  "
        draft.amount = "12.34"
        let id = try store.create(draft: draft)
        let item = try store.item(id: id)
        XCTAssertEqual(item.title, "Phone bill")
        XCTAssertEqual(item.amount, Decimal(string: "12.34"))
        draft.amount = "-2"
        XCTAssertThrowsError(try store.update(id: id, draft: draft))
        XCTAssertEqual(try store.item(id: id).amount, Decimal(string: "12.34"))
        draft.amount = "12.345"
        XCTAssertThrowsError(try store.create(draft: draft))
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<LifeItem>()), 1)
    }

    @MainActor func testEditingDraftDoesNotMutateItemAndDeleteCleansWeather() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = LifeItemStore(context: container.mainContext)
        var draft = LifeItemDraft(category: .task)
        draft.title = "Library"
        draft.weatherEnabled = true
        let id = try store.create(draft: draft)
        var edit = LifeItemDraft(item: try store.item(id: id))
        edit.title = "Not saved"
        XCTAssertEqual(try store.item(id: id).title, "Library")
        edit.weatherEnabled = false
        try store.update(id: id, draft: edit)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<WeatherReminder>()), 0)
        try store.delete(id: id)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<LifeItem>()), 0)
    }

    @MainActor func testCompleteIsIdempotentAndRetainsHistory() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = LifeItemStore(context: container.mainContext)
        var draft = LifeItemDraft(category: .routine)
        draft.title = "Weekly cleaning"
        draft.dueDate = Date(timeIntervalSince1970: 1_800_000_000)
        let id = try store.create(draft: draft)
        try store.complete(id: id, now: draft.dueDate)
        try store.complete(id: id, now: draft.dueDate)
        let items = try container.mainContext.fetch(FetchDescriptor<LifeItem>())
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.filter(\.isCompleted).count, 1)
        XCTAssertEqual(items.first(where: { !$0.isCompleted })?.occurrenceIndex, 1)
        XCTAssertEqual(try store.item(id: id).completedAt, draft.dueDate)
    }

    @MainActor func testChangingLocationClearsOldCoordinates() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = LifeItemStore(context: container.mainContext)
        var draft = LifeItemDraft(category: .task)
        draft.title = "Walk"
        draft.weatherEnabled = true
        let id = try store.create(draft: draft)
        var edit = LifeItemDraft(item: try store.item(id: id))
        edit.weather.locationName = "Unresolved city"
        try store.update(id: id, draft: edit)
        XCTAssertNil(try store.item(id: id).weatherReminder?.latitude)
        XCTAssertNil(try store.item(id: id).weatherReminder?.longitude)
    }

    @MainActor func testDashboardBoundariesExpiryAndCompletedExclusion() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_800_014_400)
        let day = calendar.startOfDay(for: now)
        let overdue = LifeItem(title: "Overdue", category: .task, dueDate: now.addingTimeInterval(-1))
        let today = LifeItem(title: "Today", category: .task, dueDate: now.addingTimeInterval(1))
        let expiry = LifeItem(
            title: "Passport",
            category: .expiry,
            dueDate: calendar.date(byAdding: .day, value: 28, to: day)!
        )
        expiry.expiryReminderDays = 30
        let complete = LifeItem(title: "Done", category: .task, dueDate: day)
        complete.isCompleted = true
        let summary = DashboardSnapshot(items: [overdue, today, expiry, complete], now: now, calendar: calendar)
        XCTAssertEqual(summary.overdue.map(\.title), ["Overdue"])
        XCTAssertEqual(summary.today.map(\.title), ["Today"])
        XCTAssertEqual(summary.upcoming.map(\.title), ["Passport"])
        XCTAssertEqual(summary.activeCount, 3)
    }

    @MainActor func testSearchCategoryAndDoneFilters() {
        let bill = LifeItem(title: "Electricity", category: .bill)
        bill.notes = "Quarterly payment"
        let task = LifeItem(title: "Electricity reading", category: .task)
        let done = LifeItem(title: "Old payment", category: .bill)
        done.isCompleted = true
        done.completedAt = .now
        XCTAssertEqual(
            ItemQueries.filtered([bill, task, done], search: " PAYMENT ", filter: .category(.bill), sort: .dueDate)
                .map(\.id),
            [bill.id]
        )
        XCTAssertEqual(
            ItemQueries.filtered([bill, task, done], search: "", filter: .done, sort: .dueDate).map(\.id),
            [done.id]
        )
    }
}

extension ItemWorkflowTests {
    @MainActor func testAllCategoriesAndWeatherSurviveStoreReopenAndCascadeDelete() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("test.store")
        var ids: [UUID] = []
        do {
            let container = try Persistence.makeContainer(storeURL: url)
            let store = LifeItemStore(context: container.mainContext)
            for category in LifeCategory.allCases {
                var draft = LifeItemDraft(category: category)
                draft.title = category.rawValue
                draft.amount = "123.45"
                draft.notes = "Saved note"
                draft.weatherEnabled = category == .task || category == .routine
                draft.weather.activityDate = draft.dueDate.addingTimeInterval(5400)
                draft.weather.message = "Umbrella"
                draft.reminderEnabled = true
                ids.append(try store.create(draft: draft))
            }
        }
        let reopened = try Persistence.makeContainer(storeURL: url)
        let store = LifeItemStore(context: reopened.mainContext)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<LifeItem>()), 4)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<WeatherReminder>()), 2)
        for id in ids {
            let item = try store.item(id: id)
            XCTAssertEqual(item.notes, "Saved note")
            XCTAssertEqual(item.reminderOffsetMinutes, 60)
            if let rule = item.weatherReminder {
                XCTAssertEqual(rule.activityDate.timeIntervalSince(item.dueDate), 5400, accuracy: 0.001)
                XCTAssertEqual(rule.message, "Umbrella")
            }
            try store.delete(id: id)
        }
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<WeatherReminder>()), 0)
    }

    @MainActor func testMidnightSevenDayAndTimezoneBoundaries() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Australia/Melbourne")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 3, hour: 23, minute: 59))!
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 10, day: 4))!
        let item = LifeItem(title: "Midnight", category: .task, dueDate: nextDay)
        XCTAssertEqual(ItemQueries.group(item, now: now, calendar: calendar), .upcoming)
        XCTAssertEqual(ItemQueries.group(item, now: nextDay, calendar: calendar), .today)
        XCTAssertEqual(ItemQueries.group(item, now: nextDay.addingTimeInterval(1), calendar: calendar), .overdue)
        item.dueDate = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: now))!
        XCTAssertEqual(ItemQueries.group(item, now: now, calendar: calendar), .upcoming)
        item.dueDate = calendar.date(byAdding: .day, value: 8, to: calendar.startOfDay(for: now))!
        XCTAssertEqual(ItemQueries.group(item, now: now, calendar: calendar), .later)
        var utc = calendar
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        item.dueDate = nextDay
        XCTAssertEqual(ItemQueries.group(item, now: now, calendar: utc), .today)
    }
}

extension ItemWorkflowTests {
    @MainActor func testEditingActivityPreservesMonthlyDueAnchor() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current

        func date(_ month: Int, _ day: Int, _ hour: Int = 10) -> Date {
            calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour))!
        }
        let container = try Persistence.makeContainer(inMemory: true)
        let store = LifeItemStore(context: container.mainContext)
        var draft = LifeItemDraft(category: .routine)
        draft.title = "Month end"
        draft.recurrence = .monthly
        draft.dueDate = date(1, 31)
        draft.weatherEnabled = true
        draft.weather.activityDate = date(1, 30)
        draft.weather.timeZoneIdentifier = TimeZone.current.identifier
        let first = try store.create(draft: draft)
        try store.complete(id: first, now: date(1, 31))
        let feb = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<LifeItem>()).first { !$0.isCompleted })
        var edit = LifeItemDraft(item: feb)
        edit.weather.activityDate = date(2, 27, 14)
        try store.update(id: feb.id, draft: edit)
        try store.complete(id: feb.id, now: date(2, 28))
        let march = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<LifeItem>()).first { !$0.isCompleted })
        XCTAssertEqual(march.dueDate, date(3, 31))
        XCTAssertEqual(march.weatherReminder?.activityDate, date(3, 27, 14))
    }
}
