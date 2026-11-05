import Foundation

/// Expands occurrences from the original anchor, never from a clamped prior date.
enum RecurrenceCalculator {
    static func date(anchor: Date, recurrence: Recurrence, index: Int, timeZone: TimeZone) -> Date? {
        guard index >= 0, anchor.timeIntervalSinceReferenceDate.isFinite else { return nil }
        if index == 0 { return anchor }
        guard recurrence != .none, index <= maximumIndex(for: recurrence) else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let original = calendar.dateComponents(
            [.era, .year, .month, .day, .hour, .minute, .second, .nanosecond],
            from: anchor
        )
        guard original.era == 1, let year = original.year, (1...9999).contains(year), let month = original.month,
            let day = original.day
        else { return nil }
        // Start month/year arithmetic on day one so Calendar cannot roll a missing
        // February 31 into March before we explicitly clamp the original day.
        var base = DateComponents()
        base.year = year
        base.month = month
        base.day = (recurrence == .monthly || recurrence == .yearly) ? 1 : day
        base.hour = 12
        guard let baseDate = calendar.date(from: base) else { return nil }
        let component: Calendar.Component
        let amount: Int
        switch recurrence {
        case .none: return nil
        case .daily:
            component = .day
            amount = index
        case .weekly:
            component = .day
            amount = index * 7
        case .monthly:
            component = .month
            amount = index
        case .yearly:
            component = .year
            amount = index
        }
        guard var target = calendar.date(byAdding: component, value: amount, to: baseDate),
            calendar.component(.era, from: target) == 1, (1...9999).contains(calendar.component(.year, from: target))
        else { return nil }
        if recurrence == .monthly || recurrence == .yearly {
            guard let days = calendar.range(of: .day, in: .month, for: target),
                let clamped = calendar.date(byAdding: .day, value: min(day, days.count) - 1, to: target)
            else { return nil }
            target = clamped
        }
        guard
            let result = calendar.date(
                bySettingHour: original.hour ?? 0,
                minute: original.minute ?? 0,
                second: original.second ?? 0,
                of: target,
                matchingPolicy: .nextTime,
                repeatedTimePolicy: .first,
                direction: .forward
            )
        else { return nil }
        return result.addingTimeInterval(Double(original.nanosecond ?? 0) / 1_000_000_000)
    }

    /// Earliest indexed occurrence strictly after `after`, respecting the minimum
    /// index. Binary search skips arbitrarily many missed periods in at most 22
    /// calendar evaluations, within Gregorian years 1...9999.
    static func next(anchor: Date, recurrence: Recurrence, after: Date, minimumIndex: Int, timeZone: TimeZone) -> (
        date: Date, index: Int
    )? {
        guard recurrence != .none, after.timeIntervalSinceReferenceDate.isFinite else { return nil }
        var lower = max(0, minimumIndex)
        var upper = maximumIndex(for: recurrence)
        guard lower <= upper else { return nil }
        var answer: (date: Date, index: Int)?
        while lower <= upper {
            let middle = lower + (upper - lower) / 2
            if let candidate = date(anchor: anchor, recurrence: recurrence, index: middle, timeZone: timeZone) {
                if candidate > after {
                    answer = (candidate, middle)
                    upper = middle - 1
                } else {
                    lower = middle + 1
                }
            } else {
                // An index beyond the supported calendar range is an upper bound.
                upper = middle - 1
            }
        }
        return answer
    }

    private static func maximumIndex(for recurrence: Recurrence) -> Int {
        switch recurrence {
        case .none: 0
        case .daily: 3_652_425
        case .weekly: 521_775
        case .monthly: 119_988
        case .yearly: 9_999
        }
    }
}
