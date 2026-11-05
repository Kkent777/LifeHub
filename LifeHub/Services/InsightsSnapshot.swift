import Foundation

struct CompletionDay: Identifiable {
    let date: Date
    let count: Int

    var id: Date { date }
}

enum InsightPeriod: String, CaseIterable, Identifiable {
    case thisWeek = "This week", lastWeek = "Last week"
    case lastSevenDays = "7 days", lastThirtyDays = "30 days"

    var id: String { rawValue }

    var dayCount: Int { self == .lastThirtyDays ? 30 : 7 }
}

// Snapshot values let charts and history share data without retaining models that may be deleted.
struct CompletionRecord: Identifiable {
    let id: UUID
    let title: String
    let category: LifeCategory
    let completedAt: Date
    // The current due date is editable, so it cannot establish whether a past completion was on time.
    var deadline: Date? = nil

    var status: CompletionStatus {
        guard let deadline else { return .unknown }
        return completedAt <= deadline ? .onTime : .late
    }
}

struct InsightsSnapshot {
    let days: [CompletionDay]
    let totalCompleted: Int
    let periodStart: Date
    /// Exclusive local-calendar end, not an elapsed-hours approximation.
    let periodEnd: Date
    let overdue: Int
    let active: Int
    let completionRecords: [CompletionRecord]
    let dailyCategories: [DailyCategoryCompletion]
    let categoryTimeliness: [CategoryTimeliness]
    let timeliness: TimelinessCounts
    let comparison: InsightComparison
    let observations: [InsightObservation]
    private let calendar: Calendar

    // category nil means all; positive offsets cannot page into future windows.
    init(
        items: [LifeItem],
        now: Date,
        calendar suppliedCalendar: Calendar = .current,
        period: InsightPeriod = .lastSevenDays,
        category: LifeCategory? = nil,
        periodOffset: Int = 0
    ) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = suppliedCalendar.timeZone
        self.calendar = calendar
        let today = calendar.startOfDay(for: now)
        let daysSinceMonday = (calendar.component(.weekday, from: today) + 5) % 7
        let startOffset: Int
        switch period {
        case .lastSevenDays: startOffset = -6
        case .lastThirtyDays: startOffset = -29  // Includes today plus 29 preceding local dates.
        case .thisWeek: startOffset = -daysSinceMonday
        case .lastWeek: startOffset = -daysSinceMonday - 7
        }
        // Paging uses calendar days so DST does not shift the midnight boundaries.
        let historyOffset = min(0, max(-120, periodOffset)) * period.dayCount
        let start = calendar.date(byAdding: .day, value: startOffset + historyOffset, to: today)!
        let end = calendar.date(byAdding: .day, value: period.dayCount, to: start)!
        periodStart = start
        periodEnd = end
        let completedItems = items.filter {
            guard $0.isCompleted, let completed = $0.completedAt else { return false }
            return completed >= start && completed < end && completed <= now
                && (category == nil || $0.category == category)
        }
        // Break completion-time ties by identity so chart drilldowns do not reorder between refreshes.
        let records =
            completedItems.map {
                CompletionRecord(
                    id: $0.id,
                    title: $0.title,
                    category: $0.category,
                    completedAt: $0.completedAt!,
                    deadline: $0.completedDueDate
                )
            }
            .sorted {
                if $0.completedAt != $1.completedAt { return $0.completedAt > $1.completedAt }
                return $0.id.uuidString < $1.id.uuidString
            }
        completionRecords = records
        let daily = (0..<period.dayCount)
            .map { offset in
                let day = calendar.date(byAdding: .day, value: offset, to: start)!
                return CompletionDay(
                    date: day,
                    count: completedItems.filter { calendar.isDate($0.completedAt!, inSameDayAs: day) }.count
                )
            }
        totalCompleted = completedItems.count
        // Retain empty days and category identities so filtering does not change the chart axes.
        days = daily
        dailyCategories = daily.flatMap { day in
            LifeCategory.allCases.map { cat in
                DailyCategoryCompletion(
                    date: day.date,
                    category: cat,
                    count:
                        records.filter { $0.category == cat && calendar.isDate($0.completedAt, inSameDayAs: day.date) }
                        .count
                )
            }
        }
        let timing = TimelinessCounts(records: records)
        timeliness = timing
        let categories = LifeCategory.allCases.filter { category == nil || $0 == category }
            .map { cat in
                CategoryTimeliness(
                    category: cat,
                    counts: TimelinessCounts(records: records.filter { $0.category == cat })
                )
            }
        categoryTimeliness = categories
        // Compare equally elapsed local-calendar windows, not a partial week with a full week.
        let cutoff = min(now, end)
        let priorStart = calendar.date(byAdding: .day, value: -period.dayCount, to: start)!
        let priorCutoff = calendar.date(byAdding: .day, value: -period.dayCount, to: cutoff)!
        let prior = items.compactMap { item -> CompletionRecord? in
            guard item.isCompleted, let at = item.completedAt, at >= priorStart,
                (cutoff == end ? at < priorCutoff : at <= priorCutoff), at <= now,
                category == nil || item.category == category
            else { return nil }
            return CompletionRecord(
                id: item.id,
                title: item.title,
                category: item.category,
                completedAt: at,
                deadline: item.completedDueDate
            )
        }
        comparison = InsightComparison(
            previousStart: priorStart,
            previousCutoff: priorCutoff,
            previousTotal: prior.count,
            countChange: totalCompleted - prior.count,
            rateChange: {
                guard let current = timing.onTimeRate, let previous = TimelinessCounts(records: prior).onTimeRate else {
                    return nil
                }
                return current - previous
            }()
        )
        // Small samples show raw values only; observations describe counts without causal claims.
        observations =
            categories.compactMap { entry in
                guard entry.counts.known >= 5 else { return nil }
                return InsightObservation(
                    category: entry.category,
                    status: entry.counts.late > 0 ? .late : .onTime,
                    text: entry.counts.late > 0
                        ? "\(entry.category.rawValue): \(entry.counts.late) of \(entry.counts.known) known-deadline completions were late."
                        : "\(entry.category.rawValue): all \(entry.counts.known) known-deadline completions were on time."
                )
            }
            .prefix(2).map { $0 }
        active = items.filter { !$0.isCompleted }.count
        overdue = items.filter { !$0.isCompleted && $0.dueDate < now }.count
    }

    // Raw chart positions are normalised to a real displayed local day.
    func selectedDay(for date: Date?) -> Date? {
        guard let date else { return nil }
        let day = calendar.startOfDay(for: date)
        return days.contains { $0.date == day } ? day : nil
    }

    // Reveal a menu-selected historical date without disturbing a date already in view.
    func viewportStart(revealing date: Date, currentStart: Date) -> Date {
        guard let day = selectedDay(for: date) else { return currentStart }
        let currentEnd = calendar.date(byAdding: .day, value: 7, to: currentStart)!
        if day >= currentStart && day < currentEnd { return currentStart }
        let latest = max(periodStart, calendar.date(byAdding: .day, value: -7, to: periodEnd)!)
        let centred = calendar.date(byAdding: .day, value: -3, to: day)!
        return min(latest, max(periodStart, centred))
    }

    // Out-of-range selections return no records; nil deliberately means the whole period.
    func records(on date: Date?, status: CompletionStatus? = nil) -> [CompletionRecord] {
        // Status selection intersects the selected day rather than replacing it.
        let filtered = completionRecords.filter { status == nil || $0.status == status }
        guard let date else { return filtered }
        guard let day = selectedDay(for: date) else { return [] }
        return filtered.filter { calendar.isDate($0.completedAt, inSameDayAs: day) }
    }
}
