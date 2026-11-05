import Foundation
import SwiftData

struct ItemError: LocalizedError {
    let message: String

    var errorDescription: String? { message }
}

@MainActor struct LifeItemStore {
    let context: ModelContext
    private let persist: (ModelContext) throws -> Void

    init(context: ModelContext, persist: @escaping (ModelContext) throws -> Void = { try $0.save() }) {
        self.context = context
        self.persist = persist
        context.autosaveEnabled = false
    }

    func item(id: UUID) throws -> LifeItem {
        let query = FetchDescriptor<LifeItem>(predicate: #Predicate { $0.id == id })
        guard let item = try context.fetch(query).first else { throw ItemError(message: "This item no longer exists.") }
        return item
    }

    @discardableResult func create(draft: LifeItemDraft) throws -> UUID {
        try validate(draft)
        return try transaction {
            let newItem = LifeItem(title: draft.cleanTitle, category: draft.category, dueDate: draft.dueDate)
            context.insert(newItem)
            apply(draft, to: newItem)
            resetSeries(newItem)
            return newItem.id
        }
    }

    // Save the whole plan atomically so a failed write cannot leave only some of its tasks behind.
    func createPlan(drafts: [LifeItemDraft]) throws -> [UUID] {
        guard (1...AIPlannerConfiguration.maximumTaskCount).contains(drafts.count),
            drafts.allSatisfy({ $0.category == .task })
        else {
            throw ItemError(message: "Choose between 1 and 12 task drafts.")
        }
        for draft in drafts { try validate(draft) }
        return try transaction {
            drafts.map { draft in
                let item = LifeItem(title: draft.cleanTitle, category: .task, dueDate: draft.dueDate)
                context.insert(item)
                apply(draft, to: item)
                resetSeries(item)
                return item.id
            }
        }
    }

    func update(id: UUID, draft: LifeItemDraft) throws {
        try validate(draft)
        let existingItem = try item(id: id)
        guard existingItem.category == draft.category else {
            throw ItemError(message: "An item's category cannot be changed.")
        }
        try transaction {
            let scheduleChanged = existingItem.dueDate != draft.dueDate || existingItem.recurrence != draft.recurrence
            let weatherTimeChanged =
                existingItem.weatherReminder?.activityDate != (draft.weatherEnabled ? draft.weather.activityDate : nil)
                || existingItem.weatherReminder?.timeZoneIdentifier != draft.weather.location?.timeZoneIdentifier
            apply(draft, to: existingItem)
            if scheduleChanged {
                resetSeries(existingItem)
            } else if weatherTimeChanged {
                // Rebase only the activity schedule; the due-date series retains its original day.
                existingItem.weatherAnchorDate = existingItem.weatherReminder?.activityDate
                existingItem.weatherAnchorIndex = existingItem.occurrenceIndex
            }
        }
    }

    func complete(id: UUID, now: Date = .now) throws {
        let itemToComplete = try item(id: id)
        guard !itemToComplete.isCompleted else { return }
        try transaction {
            if itemToComplete.recurrence != .none {
                let zone = TimeZone(identifier: itemToComplete.recurrenceTimeZoneIdentifier ?? "") ?? .current
                guard
                    let next = RecurrenceCalculator.next(
                        anchor: itemToComplete.recurrenceAnchorDate ?? itemToComplete.dueDate,
                        recurrence: itemToComplete.recurrence,
                        after: max(now, itemToComplete.dueDate),
                        minimumIndex: itemToComplete.occurrenceIndex + 1,
                        timeZone: zone
                    )
                else { throw ItemError(message: "The next recurring date could not be calculated.") }
                var draft = LifeItemDraft(item: itemToComplete)
                draft.dueDate = next.date
                if draft.weatherEnabled {
                    guard
                        let activity = RecurrenceCalculator.date(
                            anchor: itemToComplete.weatherAnchorDate ?? draft.weather.activityDate,
                            recurrence: itemToComplete.recurrence,
                            index: next.index - itemToComplete.weatherAnchorIndex,
                            timeZone: TimeZone(identifier: draft.weather.timeZoneIdentifier ?? "") ?? zone
                        )
                    else { throw ItemError(message: "The next activity date could not be calculated.") }
                    draft.weather.activityDate = activity
                }
                let following = LifeItem(
                    title: itemToComplete.title,
                    category: itemToComplete.category,
                    dueDate: next.date
                )
                context.insert(following)
                apply(draft, to: following)
                following.seriesID = itemToComplete.seriesID ?? itemToComplete.id
                following.recurrenceAnchorDate = itemToComplete.recurrenceAnchorDate ?? itemToComplete.dueDate
                following.weatherAnchorDate =
                    itemToComplete.weatherAnchorDate ?? itemToComplete.weatherReminder?.activityDate
                following.weatherAnchorIndex = itemToComplete.weatherAnchorIndex
                following.recurrenceTimeZoneIdentifier = zone.identifier
                following.occurrenceIndex = next.index
            }
            // Capture the deadline with completion so later edits cannot change the historical on-time result.
            itemToComplete.completedDueDate = itemToComplete.dueDate
            itemToComplete.isCompleted = true
            itemToComplete.completedAt = now
        }
    }

    func delete(id: UUID) throws {
        let itemToDelete = try item(id: id)
        try transaction { context.delete(itemToDelete) }
    }

    private func validate(_ draft: LifeItemDraft) throws {
        if let message = draft.validationError { throw ItemError(message: message) }
    }

    private func transaction<T>(_ action: () throws -> T) throws -> T {
        do {
            let result = try action()
            try persist(context)
            NotificationCenter.default.post(name: .lifeItemsChanged, object: nil)
            return result
        } catch {
            context.rollback()
            throw error
        }
    }

    private func resetSeries(_ item: LifeItem) {
        item.seriesID = item.recurrence == .none ? nil : UUID()
        item.recurrenceAnchorDate = item.dueDate
        item.weatherAnchorDate = item.weatherReminder?.activityDate
        item.weatherAnchorIndex = 0
        item.recurrenceTimeZoneIdentifier = TimeZone.current.identifier
        item.occurrenceIndex = 0
    }

    private func apply(_ draft: LifeItemDraft, to item: LifeItem) {
        item.title = draft.cleanTitle
        item.dueDate = draft.dueDate
        item.priority = draft.priority
        item.notes = draft.notes
        item.amount = draft.category == .bill ? draft.decimalAmount : nil
        item.currencyCode = draft.category == .bill ? draft.currencyCode : nil
        item.recurrence = (draft.category == .bill || draft.category == .routine) ? draft.recurrence : .none
        item.reminderOffsetMinutes = draft.reminderEnabled ? draft.reminderMinutes : nil
        item.expiryReminderDays = draft.expiryReminderDays
        if draft.weatherEnabled && (item.category == .task || item.category == .routine) {
            let rule = item.weatherReminder ?? WeatherReminder(name: item.title, message: draft.weather.message)
            if item.weatherReminder == nil {
                context.insert(rule)
                item.weatherReminder = rule
            }
            rule.name = item.title
            rule.message = draft.weather.message
            rule.isEnabled = true
            rule.condition = draft.weather.condition
            rule.threshold =
                draft.weather.condition == .rainProbability ? draft.weather.rainThreshold : draft.weather.heatThreshold
            rule.activityDate = draft.weather.activityDate
            rule.reminderMinutesBefore = draft.weather.minutesBefore
            rule.locationName = draft.weather.locationName.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolved = draft.weather.location
            rule.latitude = resolved?.latitude
            rule.longitude = resolved?.longitude
            rule.timeZoneIdentifier = resolved?.timeZoneIdentifier
            rule.lastEvaluatedAt = nil
            rule.lastMatchedAt = nil
            rule.lastScheduledDayKey = nil
            rule.lastDeliveredDayKey = nil
        } else if let rule = item.weatherReminder {
            item.weatherReminder = nil
            context.delete(rule)
        }
    }
}

extension Notification.Name { static let lifeItemsChanged = Notification.Name("LifeHub.lifeItemsChanged") }
