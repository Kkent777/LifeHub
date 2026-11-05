import Foundation
import SwiftData

enum LifeCategory: String, Codable, CaseIterable, Identifiable {
    case task = "Task", bill = "Bill", expiry = "Expiry", routine = "Routine"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .task: "checkmark.circle"
        case .bill: "creditcard"
        case .expiry: "calendar.badge.clock"
        case .routine: "arrow.triangle.2.circlepath"
        }
    }

    var subtitle: String {
        switch self {
        case .task: "Something to get done"
        case .bill: "A payment to remember"
        case .expiry: "A date to prepare for"
        case .routine: "A recurring responsibility"
        }
    }
}

enum ItemPriority: String, Codable, CaseIterable { case low = "Low", normal = "Medium", high = "High" }

enum Recurrence: String, Codable, CaseIterable {
    case none = "Never", daily = "Daily", weekly = "Weekly", monthly = "Monthly", yearly = "Yearly"
}

@Model final class LifeItem {
    @Attribute(.unique) var id: UUID
    var title: String
    var category: LifeCategory
    var dueDate: Date
    var priority: ItemPriority
    var notes: String
    var isCompleted: Bool
    var createdAt: Date
    var completedAt: Date?
    // Keep this optional so migrated completions without a saved deadline remain unknown.
    var completedDueDate: Date? = nil
    /// Nil means reminders are off; otherwise minutes before the due date.
    var reminderOffsetMinutes: Int?
    var amount: Decimal?
    var currencyCode: String?
    var seriesID: UUID?
    var recurrenceAnchorDate: Date?
    var weatherAnchorDate: Date?
    var weatherAnchorIndex: Int = 0
    var recurrenceTimeZoneIdentifier: String?
    var occurrenceIndex: Int = 0
    var expiryReminderDays: Int = 30
    var recurrence: Recurrence
    @Relationship(deleteRule: .cascade, inverse: \WeatherReminder.lifeItem) var weatherReminder: WeatherReminder?

    init(title: String, category: LifeCategory, dueDate: Date = .now) {
        id = UUID()
        self.title = title
        self.category = category
        self.dueDate = dueDate
        priority = .normal
        notes = ""
        isCompleted = false
        createdAt = .now
        recurrence = .none
    }
}
