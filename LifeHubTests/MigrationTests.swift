import XCTest
import SwiftData
@testable import LifeHub

final class MigrationTests: XCTestCase {
    @MainActor func testStage1StoreUpgradesWithoutLosingRecords() throws {
        let bundle = Bundle(for: Self.self)
        let source = try XCTUnwrap(bundle.url(forResource: "legacy", withExtension: "store"))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for ext in ["store", "store-wal", "store-shm"] {
            if let file = bundle.url(forResource: "legacy", withExtension: ext) {
                try FileManager.default.copyItem(at: file, to: folder.appendingPathComponent(file.lastPathComponent))
            }
        }
        let container = try Persistence.makeContainer(storeURL: folder.appendingPathComponent(source.lastPathComponent))
        let items = try container.mainContext.fetch(FetchDescriptor<LifeItem>())
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.title, "Stage 1 migration record")
        XCTAssertEqual(items.first?.weatherReminder?.message, "Keep this note")
        XCTAssertEqual(items.first?.occurrenceIndex, 0)
        //C4 Migration must not manufacture a historical deadline for a legacy record.
        XCTAssertNil(items.first?.completedDueDate)
    }
}
