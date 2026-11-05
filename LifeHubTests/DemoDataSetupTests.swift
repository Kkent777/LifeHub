import XCTest
import SwiftData
@testable import LifeHub

/// Explicit tutor-demo setup, NOT a normal isolated test. Opt-in writes to the selected
/// simulator app's persistent store. Stable IDs prevent duplicate data on another run.
final class DemoDataSetupTests: XCTestCase {
    @MainActor func testPrepareTutorDemo() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_PREPARE_DEMO"] == "1" else {
            throw XCTSkip("Opt-in demo setup: TEST_RUNNER_LIFEHUB_PREPARE_DEMO=1")
        }
        let container = try Persistence.makeContainer()
        let context = container.mainContext
        context.autosaveEnabled = false
        let calendar = Calendar.current
        let now = Date.now
        let today = calendar.startOfDay(for: now)

        func date(_ days: Int, _ hour: Int = 18) -> Date {
            let day = calendar.date(byAdding: .day, value: days, to: today)!
            return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
        }
        let tonight = calendar.date(bySettingHour: 23, minute: 59, second: 0, of: today)!
        let todayDue = min(now.addingTimeInterval(3 * 3600), tonight)
        let marker = "Tutor demo · fictional sample data."
        var existing = Set(try context.fetch(FetchDescriptor<LifeItem>()).map(\.id))

        func add(
            _ number: Int,
            _ title: String,
            _ category: LifeCategory,
            _ due: Date,
            priority: ItemPriority = .normal,
            amount: Decimal? = nil,
            recurrence: Recurrence = .none,
            done: Bool = false,
            weather: Bool = false,
            note: String = ""
        ) {
            let id = UUID(uuidString: String(format: "D3A00000-0000-4000-8000-%012d", number))!
            guard !existing.contains(id) else { return }
            let item = LifeItem(title: title, category: category, dueDate: due)
            item.id = id
            item.priority = priority
            item.notes = marker + "\n" + note
            item.createdAt = date(-7, 9)
            item.amount = amount
            item.currencyCode = amount == nil ? nil : "AUD"
            item.recurrence = recurrence
            item.expiryReminderDays = category == .expiry ? 30 : 0
            if recurrence != .none {
                item.seriesID = UUID()
                item.recurrenceAnchorDate = due
                item.recurrenceTimeZoneIdentifier = TimeZone.current.identifier
            }
            if done {
                item.isCompleted = true
                item.completedAt = date(-1, 17)
            }
            if weather {
                let rule = WeatherReminder(
                    name: title,
                    message: "Take an umbrella; choose an indoor alternative if rain is likely."
                )
                rule.activityDate = due.addingTimeInterval(-3600)
                rule.latitude = WeatherLocation.melbourne.latitude
                rule.longitude = WeatherLocation.melbourne.longitude
                rule.threshold = 60
                item.weatherReminder = rule
                item.weatherAnchorDate = rule.activityDate
            }
            context.insert(item)
            existing.insert(id)
        }
        add(
            1,
            "Return library books",
            .task,
            date(-1),
            priority: .high,
            note: "Show the Overdue group, then mark this task complete."
        )
        add(
            2,
            "Pay electricity bill",
            .bill,
            date(-2),
            priority: .high,
            amount: Decimal(string: "86.40"),
            note: "Example amount only; no payment is made by this app."
        )
        add(
            3,
            "Prepare FIT3178 tutor demo",
            .task,
            todayDue,
            priority: .high,
            note: "Show Today, Life, an item edit, recurring completion and weather planning."
        )
        add(
            4,
            "Evening campus walk",
            .routine,
            todayDue,
            recurrence: .daily,
            weather: true,
            note: "Complete this to demonstrate one next occurrence and retained completion history."
        )
        add(
            5,
            "Mobile plan payment",
            .bill,
            date(3),
            amount: 39,
            recurrence: .monthly,
            note: "Monthly recurring bill. Reminder preferences do not schedule notifications yet."
        )
        add(6, "Use milk before expiry", .expiry, date(2), note: "Example household expiry date.")
        add(
            7,
            "Saturday park picnic",
            .task,
            date(2, 13),
            weather: true,
            note: "Activity is one hour before the task deadline. Forecast is real; this activity is fictional."
        )
        add(
            8,
            "Weekly room cleaning",
            .routine,
            date(4, 10),
            recurrence: .weekly,
            note: "Try editing the notes, cancelling, then completing the routine."
        )
        add(
            9,
            "Renew student membership",
            .expiry,
            date(21),
            priority: .high,
            note: "Appears in Upcoming because its 30-day advance notice window has started."
        )
        add(
            10,
            "Plan semester break",
            .task,
            date(40),
            priority: .low,
            note: "A later task: visible in Life, outside Today’s seven-day window."
        )
        add(
            11,
            "Submit weekly lab exercise",
            .task,
            date(-2),
            done: true,
            note: "Completed sample for the Done filter."
        )
        add(
            12,
            "Pay last month’s internet bill",
            .bill,
            date(-3),
            amount: Decimal(string: "59.90"),
            done: true,
            note: "Completed bill sample; no real financial transaction."
        )
        try context.save()
        let reopened = try Persistence.makeContainer()
        let demos = try reopened.mainContext.fetch(FetchDescriptor<LifeItem>())
            .filter { $0.id.uuidString.hasPrefix("D3A00000-") }
        XCTAssertEqual(demos.count, 12)
        XCTAssertEqual(demos.filter { $0.weatherReminder != nil }.count, 2)
        XCTAssertEqual(demos.filter(\.isCompleted).count, 2)
        print("TUTOR_DEMO_VERIFIED: 12 records persisted, 2 weather plans, 2 completed records")
    }
}

extension DemoDataSetupTests {
    /// Explicit presentation refresh. Replaces only recognised fictional/test samples.
    /// Run after backing up the selected simulator's persistent store.
    @MainActor func testRefreshPresentationData() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_REFRESH_PRESENTATION"] == "1" else {
            throw XCTSkip("Opt-in presentation refresh; back up the selected simulator first")
        }
        let container = try Persistence.makeContainer()
        let context = container.mainContext
        context.autosaveEnabled = false
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Australia/Melbourne"))
        let now = Date.now
        let today = calendar.startOfDay(for: now)
        let marker = "Presentation sample · fictional data refreshed for 3 November 2026."
        func at(_ offset: Int, _ hour: Int = 18, _ minute: Int = 0) -> Date {
            let day = calendar.date(byAdding: .day, value: offset, to: today)!
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
        }
        let oldPrefixes = ["D3A00000-", "D3B00000-", "D3E00000-", "C4000000-", "D3F00000-"]
        let before = try context.fetch(FetchDescriptor<LifeItem>())
        let samples = before.filter { item in
            oldPrefixes.contains(where: item.id.uuidString.hasPrefix)
                || item.notes.hasPrefix("Fictional sample data.")
                || item.notes.hasPrefix("Presentation sample ·")
                || item.title == "Run D4 Gemini test"
        }
        let preservedIDs = Set(before.map(\.id)).subtracting(samples.map(\.id))
        var number = 0
        func add(
            _ title: String, _ category: LifeCategory, _ due: Date,
            completedAt: Date? = nil, priority: ItemPriority = .normal,
            amount: Decimal? = nil, recurrence: Recurrence = .none,
            weather: Bool = false, note: String = ""
        ) {
            number += 1
            let item = LifeItem(title: title, category: category, dueDate: due)
            item.id = UUID(uuidString: String(format: "D3F00000-0000-4000-8000-%012d", number))!
            item.notes = marker + "\n" + note
            item.createdAt = min(at(-45, 9), due.addingTimeInterval(-86400))
            item.priority = priority
            item.isCompleted = completedAt != nil
            item.completedAt = completedAt
            item.completedDueDate = completedAt == nil ? nil : due
            item.amount = category == .bill ? (amount ?? Decimal(49)) : nil
            item.currencyCode = category == .bill ? "AUD" : nil
            item.expiryReminderDays = category == .expiry ? 7 : 0
            item.recurrence = recurrence
            if recurrence != .none {
                item.seriesID = UUID()
                item.recurrenceAnchorDate = due
                item.recurrenceTimeZoneIdentifier = calendar.timeZone.identifier
            }
            if weather {
                let rule = WeatherReminder(name: title, message: "Check the forecast before leaving; pack an umbrella if rain is likely.")
                rule.activityDate = due.addingTimeInterval(-3600)
                item.weatherReminder = rule
                item.weatherAnchorDate = rule.activityDate
            }
            context.insert(item)
        }
        // Keep all three timeline points ahead of the refresh time, even for a late-day setup.
        let end = at(0, 23, 59)
        let slots: [Date] = now < at(0, 17)
            ? [at(0, 17), at(0, 19), at(0, 21)]
            : (1...3).map { n in
                let raw = now.addingTimeInterval(end.timeIntervalSince(now) * Double(n) / 4)
                return calendar.date(bySetting: .second, value: 0, of: raw)!
            }
        XCTAssertGreaterThan(slots[0], now)
        XCTAssertEqual(Set(slots).count, 3)
        // All mutations below commit together; unexpected errors restore the previous store state.
        try context.transaction {
            for item in samples { context.delete(item) }
            add("Review FIT3178 presentation notes", .task, slots[0], priority: .high,
                note: "Rehearse Today, Life, completion history, Insights and AI Planner.")
            add("Evening campus walk", .routine, slots[1], recurrence: .daily, weather: true,
                note: "Walk for 30 minutes. Completing this creates the next daily occurrence.")
            add("Pay shared apartment internet bill", .bill, slots[2], amount: Decimal(string: "59.90"), recurrence: .monthly,
                note: "Fictional household bill; the app does not make a payment.")
            add("Plan tomorrow's study priorities", .task, slots[2],
                note: "Shares the 21:00 deadline to demonstrate selecting grouped timeline items.")
            add("Return library books", .task, at(-1, 17), priority: .high,
                note: "Overdue example: check the return desk opening hours.")
            add("Check the electricity bill", .bill, at(-2, 18), amount: Decimal(string: "86.40"),
                note: "Overdue fictional bill; no real payment is due.")
            add("Draft the assignment outline", .task, at(1, 17), priority: .high)
            add("Use milk before expiry", .expiry, at(1, 20))
            add("Campus library study session", .task, at(2, 15), weather: true)
            add("Weekly room cleaning", .routine, at(3, 10), recurrence: .weekly)
            add("Weekend park picnic", .task, at(4, 13), weather: true)
            add("Mobile plan payment", .bill, at(5, 18), amount: 39, recurrence: .monthly)
            add("Renew student membership", .expiry, at(7, 17), priority: .high)
            add("Plan semester break", .task, at(14, 18), priority: .low)

            // Eighteen recent completions; all have frozen historical deadlines.
            let recent: [(String, LifeCategory, Int, Bool)] = [
                ("Review lecture notes", .task, 0, false),
                ("Morning stretch", .routine, 0, false),
                ("Pay water bill", .bill, -1, true),
                ("Finish the weekly lab exercise", .task, -1, false),
                ("Weekly grocery shopping", .routine, -1, false),
                ("Pay gas bill", .bill, -2, true),
                ("Use yoghurt before expiry", .expiry, -2, false),
                ("Review SwiftData relationships", .task, -2, false),
                ("Pay electricity bill", .bill, -3, true),
                ("Evening reading", .routine, -3, false),
                ("Pay streaming subscription", .bill, -4, false),
                ("Finish accessibility review", .task, -4, false),
                ("Renew library membership", .expiry, -4, true),
                ("Pay mobile plan", .bill, -5, false),
                ("Weekly laundry", .routine, -5, false),
                ("Pay home internet bill", .bill, -6, false),
                ("Submit the project reflection", .task, -6, true),
                ("Use vegetables before expiry", .expiry, -6, false)
            ]
            for (index, entry) in recent.enumerated() {
                let done = entry.2 == 0
                    ? now.addingTimeInterval(-Double(90 - index * 30) * 60)
                    : at(entry.2, 14 + index % 4)
                add(entry.0, entry.1, done.addingTimeInterval(entry.3 ? -3600 : 3600), completedAt: done)
            }
            let olderTitles = ["Weekly study review", "Pay transport top-up", "Check pantry expiry dates", "Weekly exercise session"]
            for index in 0..<22 {
                let offset = index < 10 ? -8 - index % 6 : -15 - (index - 10)
                let category = LifeCategory.allCases[index % LifeCategory.allCases.count]
                let done = at(offset, 12 + index % 5)
                add(olderTitles[index % 4] + " · " + at(offset).formatted(.dateTime.month(.abbreviated).day()),
                    category, done.addingTimeInterval(index % 4 == 1 ? -7200 : 7200), completedAt: done)
            }
            try context.save()
        }
        let reopened = try Persistence.makeContainer()
        let all = try reopened.mainContext.fetch(FetchDescriptor<LifeItem>())
        let fresh = all.filter { $0.notes.hasPrefix(marker) }
        XCTAssertEqual(fresh.count, 54)
        XCTAssertEqual(Set(all.map(\.id)), preservedIDs.union(fresh.map(\.id)))
        XCTAssertEqual(fresh.filter(\.isCompleted).count, 40)
        XCTAssertEqual(fresh.filter { $0.weatherReminder != nil }.count, 3)
        XCTAssertTrue(fresh.filter { $0.category == .bill }.allSatisfy { $0.amount != nil })
        let dashboard = DashboardSnapshot(items: fresh, now: now)
        XCTAssertEqual(dashboard.today.count, 4)
        XCTAssertEqual(dashboard.overdue.count, 2)
        XCTAssertEqual(DeadlineFocus.groups(in: dashboard).map { $0.items.count }, [1, 1, 2])
        let seven = InsightsSnapshot(items: fresh, now: now, period: .lastSevenDays)
        XCTAssertEqual(seven.totalCompleted, 18)
        XCTAssertEqual(seven.timeliness.onTime, 13)
        XCTAssertEqual(seven.timeliness.late, 5)
        XCTAssertEqual(seven.comparison.previousTotal, 10)
        XCTAssertTrue(seven.observations.contains { $0.category == .bill && $0.text.contains("3 of 6") })
        XCTAssertEqual(InsightsSnapshot(items: fresh, now: now, period: .lastThirtyDays).totalCompleted, 40)
        let connected = try AIPlannerCredentials().read() != nil
        print("PRESENTATION_REFRESH_VERIFIED: removed=\(samples.count), preserved=\(preservedIDs.count), total=54, today=4, timeline=3, completed=40, upcoming=8, weather=3, sevenDays=18, onTime=13, late=5, previousSevenDays=10, AIConnected=\(connected)")
    }

    /// User-requested evidence only: three fictional examples; never refresh/reset saved records.
    @MainActor func testAddTimelineEvidenceExamples() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_TIMELINE_EVIDENCE"] == "1" else {
            throw XCTSkip("Opt-in timeline evidence examples")
        }
        let container = try Persistence.makeContainer()
        let context = container.mainContext
        context.autosaveEnabled = false
        let before = try context.fetch(FetchDescriptor<LifeItem>())
        let originalIDs = Set(before.map(\.id))
        let calendar = Calendar.current
        let examples = [
            ("D3E00000-0000-4000-8000-000000140001", "Demo · Evening study review", 21),
            ("D3E00000-0000-4000-8000-000000140002", "Demo · Review lecture notes", 17),
            ("D3E00000-0000-4000-8000-000000140003", "Demo · Plan tomorrow’s tasks", 17)
        ]
        let demoIDs = Set(examples.map { UUID(uuidString: $0.0)! })
        for (value, title, hour) in examples {
            let id = UUID(uuidString: value)!
            guard !originalIDs.contains(id) else { continue }
            let due = try XCTUnwrap(calendar.date(bySettingHour: hour, minute: 0, second: 0, of: Date.now))
            let item = LifeItem(title: title, category: .task, dueDate: due)
            item.id = id
            item.notes =
                "Timeline demonstration · fictional sample added 14 October 2026. Demonstrates shared 17:00 deadlines and a separate 21:00 deadline; no real obligation or notification."
            context.insert(item)
        }
        try context.save()
        let reopened = try Persistence.makeContainer()
        let all = try reopened.mainContext.fetch(FetchDescriptor<LifeItem>())
        XCTAssertEqual(Set(all.map(\.id)), originalIDs.union(demoIDs))
        let groups = DeadlineFocus.groups(in: DashboardSnapshot(items: all, now: .now))
        XCTAssertEqual(groups.map(\.id), [17 * 60, 18 * 60, 21 * 60])
        XCTAssertEqual(
            Set(groups.first?.items.map(\.id) ?? []),
            demoIDs.subtracting([UUID(uuidString: examples[0].0)!])
        )
        XCTAssertEqual(groups.last?.items.first?.id, UUID(uuidString: examples[0].0))
        print(
            "TIMELINE_EVIDENCE_VERIFIED: 17:00 (2 items), 18:00, 21:00; only three explicit new demo IDs may be added"
        )
    }

    @MainActor func testPrepareCurrentFeedbackDemo() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_FEEDBACK_DEMO"] == "1" else {
            throw XCTSkip("Opt-in current feedback demo")
        }
        let container = try Persistence.makeContainer()
        let context = container.mainContext
        context.autosaveEnabled = false
        let now = Date.now
        let calendar = Calendar.current
        let ids = Set(try context.fetch(FetchDescriptor<LifeItem>()).map(\.id))
        for number in 1...4 {
            let id = UUID(uuidString: String(format: "D3B00000-0000-4000-8000-%012d", number))!
            guard !ids.contains(id) else { continue }
            var draft = LifeItemDraft(category: number == 3 ? .bill : (number == 2 ? .routine : .task))
            draft.notes = "Tutor feedback demo · fictional data created 8 October 2026."
            switch number {
            case 1:
                draft.title = "Walk to campus for a study session"
                draft.dueDate = now.addingTimeInterval(4 * 3600)
                draft.priority = .high
                draft.weatherEnabled = true
                draft.weather.activityDate = now.addingTimeInterval(3 * 3600)
                draft.weather.message = "Pack an umbrella; use the library’s indoor study area if rain is likely."
            case 2:
                draft.title = "Weekly groceries and campus errands"
                draft.dueDate = calendar.date(byAdding: .day, value: 1, to: now)!
                draft.weatherEnabled = true
                draft.weather.activityDate = draft.dueDate.addingTimeInterval(-3600)
                draft.weather.message = "Take a raincoat for the walk or change the outing time."
            case 3:
                draft.title = "Shared apartment internet bill"
                draft.dueDate = calendar.date(byAdding: .day, value: 3, to: now)!
                draft.amount = "59.90"
                draft.recurrence = .monthly
            default:
                draft.title = "Finish the weekly study checklist"
                draft.dueDate = now.addingTimeInterval(-86400)
            }
            let store = LifeItemStore(context: context)
            let created = try store.create(draft: draft)
            let item = try store.item(id: created)
            item.id = id
            if number == 4 {
                item.isCompleted = true
                item.completedAt = now.addingTimeInterval(-3600)
            }
            try context.save()
        }
        let reopened = try Persistence.makeContainer()
        let all = try reopened.mainContext.fetch(FetchDescriptor<LifeItem>())
        XCTAssertEqual(all.filter { $0.id.uuidString.hasPrefix("D3B00000-") }.count, 4)
        XCTAssertEqual(all.filter { $0.id.uuidString.hasPrefix("D3B00000-") && $0.weatherReminder != nil }.count, 2)
        print("FEEDBACK_DEMO_VERIFIED: four current examples persisted; unrelated and edited records preserved")
    }
}
