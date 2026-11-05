import XCTest
import SwiftData
@testable import LifeHub

final class ModelContainerTests: XCTestCase {
    @MainActor func testBothModelsSurviveReopeningStore() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("test.store")
        do {
            let container = try Persistence.makeContainer(storeURL: url)
            let context = ModelContext(container)
            let item = LifeItem(title: "Phone bill", category: .bill)
            item.amount = 49
            item.currencyCode = "AUD"
            context.insert(item)
            let task = LifeItem(title: "Walk to the library", category: .task)
            let weather = WeatherReminder(name: "Library weather", message: "Take an umbrella")
            weather.activityDate = Date(timeIntervalSince1970: 2_000_000_000)
            task.weatherReminder = weather
            context.insert(task)
            try context.save()
        }
        let reopened = try Persistence.makeContainer(storeURL: url)
        let context = ModelContext(reopened)
        let items = try context.fetch(FetchDescriptor<LifeItem>(predicate: #Predicate { $0.title == "Phone bill" }))
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.title, "Phone bill")
        XCTAssertEqual(items.first?.category, .bill)
        XCTAssertEqual(items.first?.amount, 49)
        let reminders = try context.fetch(FetchDescriptor<WeatherReminder>())
        XCTAssertEqual(reminders.count, 1)
        XCTAssertEqual(reminders.first?.message, "Take an umbrella")
        XCTAssertEqual(reminders.first?.lifeItem?.title, "Walk to the library")
        XCTAssertEqual(reminders.first?.activityDate, Date(timeIntervalSince1970: 2_000_000_000))
    }

    @MainActor func testPreviewSamplesDoNotLeakIntoAnotherContainer() throws {
        let preview = try PreviewData.makeContainer()
        let clean = try Persistence.makeContainer(inMemory: true)
        XCTAssertGreaterThan(try preview.mainContext.fetchCount(FetchDescriptor<LifeItem>()), 0)
        XCTAssertEqual(try clean.mainContext.fetchCount(FetchDescriptor<LifeItem>()), 0)
        XCTAssertEqual(try clean.mainContext.fetchCount(FetchDescriptor<WeatherReminder>()), 0)
    }
}
