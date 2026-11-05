import Foundation

enum LifeFilter: Hashable, CaseIterable {
    case all, category(LifeCategory), done
    static let allCases: [Self] = [
        .all, .category(.task), .category(.bill), .category(.expiry), .category(.routine), .done
    ]

    var title: String {
        switch self {
        case .all: "All"
        case .done: "Done"
        case .category(let category): category == .expiry ? "Expiry" : category.rawValue + "s"
        }
    }
}

enum LifeSort: String, CaseIterable { case dueDate = "Due Date", priority = "Priority", category = "Category" }

enum DateGroup: String, CaseIterable {
    case overdue = "Overdue", today = "Today", upcoming = "Upcoming", later = "Later"
}

enum ItemQueries {
    static func rank(_ value: ItemPriority) -> Int {
        switch value {
        case .high: 0
        case .normal: 1
        case .low: 2
        }
    }

    static func ordered(_ items: [LifeItem], sort: LifeSort = .dueDate) -> [LifeItem] {
        items.sorted { a, b in
            if sort == .priority && a.priority != b.priority { return rank(a.priority) < rank(b.priority) }
            if sort == .category && a.category != b.category {
                return LifeCategory.allCases.firstIndex(of: a.category)! < LifeCategory.allCases.firstIndex(
                    of: b.category
                )!
            }
            if a.dueDate != b.dueDate { return a.dueDate < b.dueDate }
            if a.priority != b.priority { return rank(a.priority) < rank(b.priority) }
            if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
            return a.id.uuidString < b.id.uuidString
        }
    }

    static func filtered(_ items: [LifeItem], search: String, filter: LifeFilter, sort: LifeSort) -> [LifeItem] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let values = items.filter { item in
            let matches: Bool
            switch filter {
            case .all: matches = !item.isCompleted
            case .done: matches = item.isCompleted
            case .category(let category): matches = !item.isCompleted && item.category == category
            }
            return matches
                && (term.isEmpty || item.title.localizedCaseInsensitiveContains(term)
                    || item.notes.localizedCaseInsensitiveContains(term))
        }
        if filter == .done {
            return values.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        }
        return ordered(values, sort: sort)
    }

    static func group(_ item: LifeItem, now: Date, calendar: Calendar = .current) -> DateGroup {
        if item.dueDate < now { return .overdue }
        if calendar.isDate(item.dueDate, inSameDayAs: now) { return .today }
        let horizon = calendar.date(byAdding: .day, value: 8, to: calendar.startOfDay(for: now))!
        return item.dueDate < horizon ? .upcoming : .later
    }
}

struct DashboardSnapshot {
    let overdue: [LifeItem]
    let today: [LifeItem]
    let upcoming: [LifeItem]
    let highPriorityCount: Int
    let activeCount: Int

    init(items: [LifeItem], now: Date, calendar: Calendar = .current) {
        let active = ItemQueries.ordered(items.filter { !$0.isCompleted })
        activeCount = active.count
        highPriorityCount = active.filter { $0.priority == .high }.count
        overdue = active.filter { ItemQueries.group($0, now: now, calendar: calendar) == .overdue }
        today = active.filter { ItemQueries.group($0, now: now, calendar: calendar) == .today }
        upcoming = active.filter { item in
            let group = ItemQueries.group(item, now: now, calendar: calendar)
            if group == .upcoming { return true }
            guard group == .later, item.category == .expiry else { return false }
            let start = calendar.date(
                byAdding: .day,
                value: -item.expiryReminderDays,
                to: calendar.startOfDay(for: item.dueDate)
            )!
            return now >= start
        }
    }
}
