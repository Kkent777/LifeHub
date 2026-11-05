import XCTest
import SwiftData
@testable import LifeHub

@MainActor final class NotificationRoutingTests: XCTestCase {
    func testNotificationOwnerResolvesWeatherParentAndDeletedOwnerReturnsNil() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        let task = LifeItem(title: "Outdoor study", category: .task)
        let rule = WeatherReminder(name: task.title, message: "Umbrella")
        context.insert(task)
        context.insert(rule)
        task.weatherReminder = rule
        try context.save()
        XCTAssertEqual(NotificationRoute.item(ownerID: task.id, items: [task])?.id, task.id)
        XCTAssertEqual(NotificationRoute.item(ownerID: rule.id, items: [task])?.id, task.id)
        XCTAssertNil(NotificationRoute.item(ownerID: UUID(), items: [task]))
        let owner = task.id
        context.delete(task)
        try context.save()
        XCTAssertNil(NotificationRoute.item(ownerID: owner, items: try context.fetch(FetchDescriptor<LifeItem>())))
    }
}
