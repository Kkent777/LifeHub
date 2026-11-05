import XCTest
@testable import LifeHub

@MainActor final class DeadlineFocusTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1791860400)

    func testSelectedDeadlineUsesIdentityWhenTimesAreEqual() {
        let task = LifeItem(title: "Task", category: .task, dueDate: now.addingTimeInterval(60))
        let bill = LifeItem(title: "Bill", category: .bill, dueDate: task.dueDate)
        let snapshot = DashboardSnapshot(items: [task, bill], now: now)
        XCTAssertEqual(DeadlineFocus.item(in: snapshot, selectedID: bill.id)?.id, bill.id)
    }

    func testCompletedDeletedAndMidnightSelectionFallBackToLiveItems() {
        let task = LifeItem(title: "Task", category: .task, dueDate: now.addingTimeInterval(60))
        let overdue = LifeItem(title: "Overdue", category: .expiry, dueDate: now.addingTimeInterval(-60))
        let first = DashboardSnapshot(items: [task, overdue], now: now)
        XCTAssertEqual(DeadlineFocus.item(in: first, selectedID: nil)?.id, task.id)
        task.isCompleted = true
        XCTAssertEqual(
            DeadlineFocus.item(in: DashboardSnapshot(items: [task, overdue], now: now), selectedID: task.id)?.id,
            overdue.id
        )
        XCTAssertNil(DeadlineFocus.item(in: DashboardSnapshot(items: [], now: now), selectedID: task.id))
        task.isCompleted = false
        XCTAssertEqual(
            DeadlineFocus.item(
                in: DashboardSnapshot(items: [task], now: now.addingTimeInterval(86400)),
                selectedID: task.id
            )?
            .id,
            task.id
        )
    }

    func testSameDisplayedMinuteHasOnePointAndPreservesEveryItem() {
        let task = LifeItem(title: "Task", category: .task, dueDate: now.addingTimeInterval(61))
        let routine = LifeItem(title: "Routine", category: .routine, dueDate: now.addingTimeInterval(95))
        let bill = LifeItem(title: "Later", category: .bill, dueDate: now.addingTimeInterval(600))
        let groups = DeadlineFocus.groups(in: DashboardSnapshot(items: [bill, routine, task], now: now))
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(Set(groups.first?.items.map(\.id) ?? []), Set([task.id, routine.id]))
        XCTAssertEqual(groups.last?.items.first?.id, bill.id)
    }

    func testThreeVisibleTimesKeepAllMembersAndAllowChoosingBeyondTheThirdItem() {
        let shared = (0..<5)
            .map { LifeItem(title: "Shared \($0)", category: .task, dueDate: now.addingTimeInterval(600)) }
        let later = [1200.0, 1800, 2400]
            .map { LifeItem(title: "Later \($0)", category: .bill, dueDate: now.addingTimeInterval($0)) }
        let snapshot = DashboardSnapshot(items: shared + later, now: now)
        let groups = DeadlineFocus.groups(in: snapshot)
        XCTAssertEqual(groups.count, 3)
        XCTAssertEqual(groups.first?.items.count, 5)
        XCTAssertEqual(DeadlineFocus.item(in: snapshot, selectedID: shared[4].id)?.id, shared[4].id)
        XCTAssertNotEqual(DeadlineFocus.item(in: snapshot, selectedID: later[2].id)?.id, later[2].id)
    }
}
