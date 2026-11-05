import Foundation
import SwiftData

@MainActor enum PreviewData {
    /// Called only by previews and tests. Never seeds the app's on-disk store.
    static func makeContainer() throws -> ModelContainer {
        let container = try Persistence.makeContainer(inMemory: true)
        for (title, category) in [
            ("Submit assignment", LifeCategory.task), ("Pay phone bill", .bill), ("Renew passport", .expiry),
            ("Change bedsheets", .routine)
        ] { container.mainContext.insert(LifeItem(title: title, category: category)) }
        try container.mainContext.save()
        return container
    }
}
