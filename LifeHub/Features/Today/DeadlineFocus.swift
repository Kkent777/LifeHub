import Foundation

struct DeadlineGroup: Identifiable {
    let id: Int
    let date: Date
    var items: [LifeItem]
}

// Derive focus from saved deadlines so presentation state cannot create a separate schedule.
enum DeadlineFocus {
    static func groups(in snapshot: DashboardSnapshot) -> [DeadlineGroup] {
        let calendar = Calendar.current
        var groups: [DeadlineGroup] = []
        var indexByMinute: [Int: Int] = [:]
        for item in snapshot.today {
            let minute =
                calendar.component(.hour, from: item.dueDate) * 60 + calendar.component(.minute, from: item.dueDate)
            if let index = indexByMinute[minute] {
                groups[index].items.append(item)
            } else {
                indexByMinute[minute] = groups.count
                groups.append(DeadlineGroup(id: minute, date: item.dueDate, items: [item]))
            }
        }
        // Limit timeline points while keeping every item selectable when several share the same minute.
        return Array(groups.prefix(3))
    }

    static func item(in snapshot: DashboardSnapshot, selectedID: UUID?) -> LifeItem? {
        // A stale selection cannot keep a completed/deleted item in the focus area.
        if let selectedID, let selected = groups(in: snapshot).flatMap(\.items).first(where: { $0.id == selectedID }) {
            return selected
        }
        return snapshot.today.first ?? snapshot.overdue.first ?? snapshot.upcoming.first
    }
}
