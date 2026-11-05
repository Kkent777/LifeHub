import XCTest
import SwiftData
import SwiftUI
import UIKit
@testable import LifeHub

@MainActor final class AIPlannerSessionTests: XCTestCase {
    // Native review cards rendered with controlled drafts, not claimed as live AI output.
    func testReviewLayoutFixtures() {
        for large in [false, true] {
            let draft = task()
            let view = ScrollView {
                AIPlannedTaskCard(task: .constant(draft), remove: {}).padding(20)
            }
            .background(Theme.background).tint(Theme.accent)
            .environment(\.dynamicTypeSize, large ? .accessibility3 : .large)
            .preferredColorScheme(large ? .light : .dark)
            let controller = UIHostingController(rootView: view)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: large ? 1200 : 800))
            window.rootViewController = controller
            window.overrideUserInterfaceStyle = large ? .light : .dark
            window.isHidden = false
            controller.view.layoutIfNeeded()
            RunLoop.main.run(until: Date.now.addingTimeInterval(0.2))
            let image = UIGraphicsImageRenderer(bounds: controller.view.bounds)
                .image { _ in
                    controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
                }
            let attachment = XCTAttachment(image: image)
            attachment.name = large ? "AIPlanner-Review-Fixture-Light-Large" : "AIPlanner-Review-Fixture-Dark"
            attachment.lifetime = .keepAlways
            add(attachment)
            window.isHidden = true
        }
    }

    func testGeneratedTaskCanBeEditedSavedAndNotSavedTwice() async throws {
        let session = AIPlannerSession()
        session.prompt = "Prepare my assignment"
        let response = AIPlanDraft(summary: "Review this plan", tasks: [task()])
        await session.generate(using: ImmediatePlanner(plan: response), apiKey: "test", model: "gemini-3.8-flash")
        XCTAssertEqual(session.tasks.count, 1)
        session.tasks[0].title = "My edited task"
        session.tasks[0].notes = "My own preparation notes"
        session.tasks[0].reminderMinutes = 15
        XCTAssertTrue(session.canSave)
        let container = try Persistence.makeContainer(inMemory: true)
        session.save(context: container.mainContext)
        XCTAssertEqual(session.savedCount, 1)
        XCTAssertTrue(session.tasks.isEmpty)
        session.save(context: container.mainContext)
        let records = try container.mainContext.fetch(FetchDescriptor<LifeItem>())
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records[0].title, "My edited task")
        XCTAssertEqual(records[0].notes, "My own preparation notes")
        XCTAssertEqual(records[0].reminderOffsetMinutes, 15)
    }

    func testMissingDeadlineBlocksSaveUntilUserChoosesDate() throws {
        let session = AIPlannerSession()
        var draft = task()
        draft.dueDate = nil
        session.tasks = [draft]
        XCTAssertFalse(session.canSave)
        let container = try Persistence.makeContainer(inMemory: true)
        session.save(context: container.mainContext)
        XCTAssertNotNil(session.error)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<LifeItem>()), 0)
        session.tasks[0].dueDate = Date.now.addingTimeInterval(7200)
        XCTAssertTrue(session.canSave)
    }

    func testFailureAndCancelledLateResponsePreserveEditedDrafts() async throws {
        let session = AIPlannerSession()
        session.prompt = "A replacement plan"
        let original = task()
        session.tasks = [original]
        session.summary = "My reviewed plan"
        await session.generate(using: FailingPlanner(), apiKey: "test", model: "gemini-3.8-flash")
        XCTAssertEqual(session.tasks, [original])
        XCTAssertNotNil(session.error)
        let deferred = DeferredPlanner()
        let work = Task { await session.generate(using: deferred, apiKey: "test", model: "gemini-3.8-flash") }
        for _ in 0..<1000 {
            if await deferred.started { break }
            await Task.yield()
        }
        XCTAssertTrue(session.generating)
        session.cancelGeneration()
        work.cancel()
        await deferred.finish(AIPlanDraft(summary: "Late response", tasks: []))
        await work.value
        XCTAssertFalse(session.generating)
        XCTAssertEqual(session.tasks, [original])
        XCTAssertEqual(session.summary, "My reviewed plan")
    }

    private func task() -> AIPlannedTask {
        AIPlannedTask(
            title: "Draft outline",
            dueDate: Date.now.addingTimeInterval(86400),
            notes: "",
            reminderMinutes: 60
        )
    }
}

private struct ImmediatePlanner: AIPlannerGenerating {
    let plan: AIPlanDraft
    func generate(prompt: String, apiKey: String, model: String, now: Date, timeZone: TimeZone) async throws
        -> AIPlanDraft
    { plan }
}
private struct FailingPlanner: AIPlannerGenerating {
    func generate(prompt: String, apiKey: String, model: String, now: Date, timeZone: TimeZone) async throws
        -> AIPlanDraft
    { throw AIPlannerError.unavailable }
}
private actor DeferredPlanner: AIPlannerGenerating {
    var started: Bool { continuation != nil }
    private var continuation: CheckedContinuation<AIPlanDraft, Never>?
    private var earlyResult: AIPlanDraft?
    func generate(prompt: String, apiKey: String, model: String, now: Date, timeZone: TimeZone) async throws
        -> AIPlanDraft
    {
        if let earlyResult { return earlyResult }
        return await withCheckedContinuation { continuation = $0 }
    }
    func finish(_ plan: AIPlanDraft) {
        if let continuation { continuation.resume(returning: plan) } else { earlyResult = plan }
        continuation = nil
    }
}
