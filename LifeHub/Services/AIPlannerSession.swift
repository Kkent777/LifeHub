import Foundation
import Combine
import SwiftData

protocol AIPlannerGenerating: Sendable {
    func generate(prompt: String, apiKey: String, model: String, now: Date, timeZone: TimeZone) async throws
        -> AIPlanDraft
}

@MainActor final class AIPlannerSession: ObservableObject {
    @Published var prompt = ""
    @Published var summary = ""
    @Published var tasks: [AIPlannedTask] = []
    @Published private(set) var generating = false
    @Published var error: String?
    @Published private(set) var savedCount: Int?
    private var requestID = UUID()
    var selected: [AIPlannedTask] { tasks.filter(\.isSelected) }
    var canSave: Bool { !selected.isEmpty && selected.allSatisfy { $0.validationError() == nil } }

    func cancelGeneration() {
        requestID = UUID()
        generating = false
    }

    func generate(
        using service: any AIPlannerGenerating = AIPlannerService(),
        apiKey: String,
        model: String,
        now: Date = .now,
        timeZone: TimeZone = .current
    ) async {
        guard !generating, !Task.isCancelled else { return }
        let id = UUID()
        requestID = id
        generating = true
        error = nil
        savedCount = nil
        defer { if requestID == id { generating = false } }
        do {
            let plan = try await service.generate(
                prompt: prompt,
                apiKey: apiKey,
                model: model,
                now: now,
                timeZone: timeZone
            )
            try Task.checkCancellation()
            guard requestID == id else { return }
            summary = plan.summary
            tasks = plan.tasks
        } catch is CancellationError {} catch {
            if requestID == id { self.error = error.localizedDescription }
        }
    }

    func save(context: ModelContext) {
        do {
            guard !selected.isEmpty else { return }
            let drafts = try selected.map { try $0.lifeItemDraft() }
            let ids = try LifeItemStore(context: context).createPlan(drafts: drafts)
            let saved = Set(selected.map(\.id))
            tasks.removeAll { saved.contains($0.id) }
            savedCount = ids.count
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func discard() {
        tasks = []
        summary = ""
        error = nil
    }
}
