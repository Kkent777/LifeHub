// Analyse snapshot values so edits to current items cannot redefine a saved historical deadline.
import Foundation

enum CompletionStatus: String, CaseIterable, Identifiable {
    case onTime = "On time", late = "Late", unknown = "Unknown deadline"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .onTime: "checkmark.circle"
        case .late: "clock.badge.exclamationmark"
        case .unknown: "questionmark.circle"
        }
    }
}

struct TimelinessCounts {
    let onTime: Int
    let late: Int
    let unknown: Int

    var known: Int { onTime + late }

    var total: Int { known + unknown }

    var onTimeRate: Double? { known == 0 ? nil : Double(onTime) / Double(known) }

    init(records: [CompletionRecord]) {
        onTime = records.filter { $0.status == .onTime }.count
        late = records.filter { $0.status == .late }.count
        unknown = records.filter { $0.status == .unknown }.count
    }

    func count(_ status: CompletionStatus) -> Int {
        switch status {
        case .onTime: onTime
        case .late: late
        case .unknown: unknown
        }
    }
}

struct DailyCategoryCompletion: Identifiable {
    let date: Date
    let category: LifeCategory
    let count: Int

    var id: String { "\(date.timeIntervalSinceReferenceDate)-\(category.id)" }
}

struct CategoryTimeliness: Identifiable {
    let category: LifeCategory
    let counts: TimelinessCounts

    var id: LifeCategory { category }
}

struct InsightComparison {
    let previousStart: Date
    let previousCutoff: Date
    let previousTotal: Int
    let countChange: Int
    // A difference of 0.1 means ten percentage points, never ten percent growth.
    let rateChange: Double?
}

struct InsightObservation: Identifiable {
    let category: LifeCategory
    let status: CompletionStatus
    let text: String

    var id: LifeCategory { category }
}
