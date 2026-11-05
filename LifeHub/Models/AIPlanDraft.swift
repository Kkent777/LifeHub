import Foundation

// Keep suggestions detached from SwiftData so editing or cancelling a review cannot save them.
struct AIPlannedTask: Identifiable, Equatable, Sendable {
    let id = UUID()
    var title: String
    var dueDate: Date?
    var notes: String
    var reminderMinutes: Int?
    var isSelected = true
    static let reminderOptions = [0, 15, 30, 60, 120, 1440]

    func validationError(now: Date = .now) -> String? {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter a task title." }
        if title.count > AIPlannerConfiguration.maximumTitleLength
            || notes.count > AIPlannerConfiguration.maximumNotesLength
        {
            return "Shorten the title or notes before saving."
        }
        guard let dueDate else { return "Choose a deadline before adding this task." }
        if dueDate <= now { return "Choose a future deadline." }
        if let reminderMinutes {
            if !Self.reminderOptions.contains(reminderMinutes) { return "Choose a supported reminder time." }
            if dueDate.addingTimeInterval(-Double(reminderMinutes) * 60) <= now {
                return "The reminder time has passed. Choose a later deadline or a shorter reminder."
            }
        }
        return nil
    }

    func lifeItemDraft() throws -> LifeItemDraft {
        if let error = validationError() { throw ItemError(message: error) }
        guard let dueDate else { throw ItemError(message: "Choose a deadline.") }
        var draft = LifeItemDraft(category: .task)
        draft.title = title
        draft.dueDate = dueDate
        draft.notes = notes
        draft.reminderEnabled = reminderMinutes != nil
        draft.reminderMinutes = reminderMinutes ?? LifeItemDraft.defaultReminderMinutes
        return draft
    }
}

struct AIPlanDraft: Sendable {
    let summary: String
    var tasks: [AIPlannedTask]

    static func decode(json: Data) throws -> AIPlanDraft {
        struct Payload: Decodable {
            struct Task: Decodable {
                let title: String
                let dueDate: String?
                let notes: String
                let reminderMinutes: Int?
            }
            let summary: String
            let tasks: [Task]
        }
        let payload: Payload
        do { payload = try JSONDecoder().decode(Payload.self, from: json) } catch { throw AIPlannerError.invalidPlan }
        guard (1...AIPlannerConfiguration.maximumTaskCount).contains(payload.tasks.count),
            payload.summary.count <= AIPlannerConfiguration.maximumSummaryLength
        else {
            throw AIPlannerError.invalidPlan
        }
        let tasks = try payload.tasks.map { item in
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, title.count <= AIPlannerConfiguration.maximumTitleLength,
                item.notes.count <= AIPlannerConfiguration.maximumNotesLength,
                item.reminderMinutes.map({ AIPlannedTask.reminderOptions.contains($0) }) ?? true
            else { throw AIPlannerError.invalidPlan }
            var date: Date?
            if let raw = item.dueDate {
                date = try strictDate(raw)
            }
            return AIPlannedTask(title: title, dueDate: date, notes: item.notes, reminderMinutes: item.reminderMinutes)
        }
        return AIPlanDraft(summary: payload.summary, tasks: tasks)
    }

    private static func strictDate(_ raw: String) throws -> Date {
        let pattern = #"^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d{1,9})?(Z|[+-]\d{2}:\d{2})$"#
        let regex = try NSRegularExpression(pattern: pattern)
        let string = raw as NSString
        guard let match = regex.firstMatch(in: raw, range: NSRange(location: 0, length: string.length)) else {
            throw AIPlannerError.invalidPlan
        }
        let fields = (1...6).compactMap { Int(string.substring(with: match.range(at: $0))) }
        let zone = string.substring(with: match.range(at: 7))
        var offset = 0
        if zone != "Z" {
            let parts = zone.dropFirst().split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2, parts[0] <= 14, parts[1] < 60,
                parts[0] < 14 || parts[1] == 0
            else { throw AIPlannerError.invalidPlan }
            offset = (parts[0] * 3600 + parts[1] * 60) * (zone.first == "-" ? -1 : 1)
        }
        let formatter = ISO8601DateFormatter()
        if raw.contains(".") { formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds] }
        guard fields.count == 6, let date = formatter.date(from: raw), let timeZone = TimeZone(secondsFromGMT: offset)
        else {
            throw AIPlannerError.invalidPlan
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let actual = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard
            [actual.year, actual.month, actual.day, actual.hour, actual.minute, actual.second]
                == fields.map(Optional.some)
        else {
            throw AIPlannerError.invalidPlan
        }
        return date
    }
}
