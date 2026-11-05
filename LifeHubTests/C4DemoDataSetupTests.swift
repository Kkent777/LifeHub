//C4 Explicit opt-in fixture for a separate tutor-demo simulator; never seeds normal launches.
import XCTest
import SwiftData
@testable import LifeHub

final class C4DemoDataSetupTests: XCTestCase {
    @MainActor func testPrepareMeaningfulInsightsDemo() throws {
        guard ProcessInfo.processInfo.environment["LIFEHUB_C4_PREPARE_DEMO"] == "1" else {
            throw XCTSkip("Explicit separate-simulator fixture only")
        }
        let container = try Persistence.makeContainer()
        let context = container.mainContext
        context.autosaveEnabled = false
        let marker = "C4 insights demo · fictional sample data."
        let calendar = Calendar.current
        let now = Date.now

        func day(_ offset: Int) -> Date {
            let localDay = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
            return offset == 0
                ? now.addingTimeInterval(-1800) : calendar.date(bySettingHour: 12, minute: 0, second: 0, of: localDay)!
        }
        //C4 Only replace this fixture's own marked IDs; unrelated saved records are preserved.
        for fixtureItem in try context.fetch(FetchDescriptor<LifeItem>())
        where fixtureItem.notes == marker && fixtureItem.id.uuidString.hasPrefix("C4000000-") {
            context.delete(fixtureItem)
        }
        var index = 0

        func add(
            _ title: String,
            category: LifeCategory,
            offset: Int,
            late: Bool = false,
            unknown: Bool = false,
            completed: Bool = true
        ) {
            index += 1
            let at = day(offset)
            let deadline = at.addingTimeInterval(late ? -3600 : 3600)
            let fixtureItem = LifeItem(title: title, category: category, dueDate: deadline)
            fixtureItem.id = UUID(uuidString: String(format: "C4000000-0000-0000-0000-%012d", index))!
            //C4 Demo items must remain valid in the real editor, including mandatory bill amounts.
            if category == .bill {
                fixtureItem.amount = Decimal(49)
                fixtureItem.currencyCode = "AUD"
            }
            if category == .routine { fixtureItem.recurrence = .weekly }
            fixtureItem.createdAt = calendar.date(byAdding: .day, value: -2, to: at)!
            fixtureItem.notes = marker
            fixtureItem.isCompleted = completed
            fixtureItem.completedAt = completed ? at : nil
            fixtureItem.completedDueDate = completed && !unknown ? deadline : nil
            context.insert(fixtureItem)
        }
        for n in 0..<5 { add("Demo bill \(n + 1)", category: .bill, offset: -n, late: n < 3) }
        for n in 0..<3 { add("Demo study task \(n + 1)", category: .task, offset: -n - 2, late: n == 0) }
        for n in 0..<2 { add("Demo expiry \(n + 1)", category: .expiry, offset: -n - 4, late: n == 0) }
        for n in 0..<2 { add("Demo routine \(n + 1)", category: .routine, offset: -n - 3) }
        for (n, cat) in LifeCategory.allCases.enumerated() {
            add("Demo previous \(cat.rawValue) 1", category: cat, offset: -n - 8)
            add("Demo previous \(cat.rawValue) 2", category: cat, offset: -n - 9, late: cat == .bill)
        }
        add("Demo legacy completion", category: .task, offset: -2, unknown: true)
        add("Demo overdue responsibility", category: .bill, offset: -1, late: true, completed: false)
        add("Demo next routine", category: .routine, offset: 2, completed: false)
        try context.save()
        let sample = try context.fetch(FetchDescriptor<LifeItem>()).filter { $0.notes == marker }
        let snapshot = InsightsSnapshot(items: sample, now: now, period: .lastSevenDays)
        XCTAssertTrue(sample.filter { $0.category == .bill }.allSatisfy { $0.amount != nil })
        XCTAssertEqual(sample.count, 23)
        XCTAssertEqual(snapshot.totalCompleted, 13)
        XCTAssertEqual(snapshot.timeliness.known, 12)
        XCTAssertEqual(snapshot.timeliness.late, 5)
        XCTAssertEqual(snapshot.comparison.previousTotal, 8)
        XCTAssertEqual(snapshot.observations.first?.category, .bill)
    }
}
