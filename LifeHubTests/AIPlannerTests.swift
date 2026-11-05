import XCTest
import SwiftData
@testable import LifeHub

final class AIPlannerTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testResponseKeepsUnknownDateUnresolvedAndOffsetDateAbsolute() throws {
        let plan = try AIPlanDraft.decode(
            json: Data(
                #"{"summary":"Review dates","tasks":[{"title":"  Outline  ","dueDate":"2027-02-01T10:00:00+11:00","notes":"Start small","reminderMinutes":60},{"title":"Research","dueDate":null,"notes":"Choose a date","reminderMinutes":null}]}"#
                    .utf8
            )
        )
        XCTAssertEqual(plan.tasks.count, 2)
        XCTAssertEqual(plan.tasks[0].title, "Outline")
        XCTAssertEqual(plan.tasks[0].dueDate, ISO8601DateFormatter().date(from: "2027-01-31T23:00:00Z"))
        XCTAssertNil(plan.tasks[1].dueDate)
        XCTAssertNotNil(plan.tasks[1].validationError(now: now))
    }

    func testRejectsInvalidDatesEmptyTitlesAndUnsupportedReminder() {
        for item in [
            #"{"title":"Task","dueDate":"2027-02-30T10:00:00+11:00","notes":"","reminderMinutes":null}"#,
            #"{"title":"Task","dueDate":"2027-02-01T10:00:00+25:00","notes":"","reminderMinutes":null}"#,
            #"{"title":"Task","dueDate":"tomorrow","notes":"","reminderMinutes":null}"#,
            #"{"title":" ","dueDate":null,"notes":"","reminderMinutes":null}"#,
            #"{"title":"Task","dueDate":null,"notes":"","reminderMinutes":-1}"#
        ] {
            XCTAssertThrowsError(try AIPlanDraft.decode(json: Data("{\"summary\":\"Plan\",\"tasks\":[\(item)]}".utf8)))
        }
        XCTAssertThrowsError(try AIPlanDraft.decode(json: Data(#"{"summary":"No plan","tasks":[]}"#.utf8)))
    }

    func testReviewRequiresFutureDateAndReminderTime() {
        var task = AIPlannedTask(title: "Submit", dueDate: now.addingTimeInterval(120), notes: "", reminderMinutes: 60)
        XCTAssertNotNil(task.validationError(now: now))
        task.reminderMinutes = 0
        XCTAssertNil(task.validationError(now: now))
        task.dueDate = now.addingTimeInterval(-1)
        XCTAssertNotNil(task.validationError(now: now))
    }

    func testPersonalCredentialCanBeReplacedAndRemoved() throws {
        let credentials = AIPlannerCredentials(service: "LifeHub.AIPlanner.UnitTest.\(UUID())")
        defer { try? credentials.remove() }
        XCTAssertNil(try credentials.read())
        try credentials.save("test-personal-key")
        XCTAssertEqual(try credentials.read(), "test-personal-key")
        try credentials.save("replacement")
        XCTAssertEqual(try credentials.read(), "replacement")
        try credentials.remove()
        XCTAssertNil(try credentials.read())
    }

    @MainActor func testBatchSavePreservesEditedFieldsAndRollsBackAsAUnit() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        var first = LifeItemDraft(category: .task)
        first.title = "Edited title"
        first.notes = "Reviewed note"
        first.dueDate = now
        first.reminderEnabled = true
        first.reminderMinutes = 15
        var second = first
        second.title = "Second"
        let ids = try LifeItemStore(context: container.mainContext).createPlan(drafts: [first, second])
        XCTAssertEqual(ids.count, 2)
        let saved = try LifeItemStore(context: container.mainContext).item(id: ids[0])
        XCTAssertEqual(saved.title, "Edited title")
        XCTAssertEqual(saved.notes, "Reviewed note")
        XCTAssertEqual(saved.reminderOffsetMinutes, 15)
        let failing = LifeItemStore(
            context: container.mainContext,
            persist: { _ in throw ItemError(message: "Disk full") }
        )
        XCTAssertThrowsError(try failing.createPlan(drafts: [first, second]))
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<LifeItem>()), 2)
        second.title = ""
        XCTAssertThrowsError(try LifeItemStore(context: container.mainContext).createPlan(drafts: [first, second]))
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<LifeItem>()), 2)
    }

    func testRequestUsesStructuredSchemaTimeZoneAndHeaderKey() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PlannerURLProtocol.self]
        PlannerURLProtocol.responseStatus = 200
        PlannerURLProtocol.body = Self.response
        let service = AIPlannerService(session: URLSession(configuration: config))
        let result = try await service.generate(
            prompt: "Outline tomorrow",
            apiKey: "unit-test-key",
            model: "gemini-3.8-flash",
            now: now,
            timeZone: TimeZone(identifier: "Australia/Melbourne")!
        )
        XCTAssertEqual(result.tasks.first?.title, "Outline")
        let request = try XCTUnwrap(PlannerURLProtocol.request)
        XCTAssertEqual(request.url?.absoluteString, "https://generativelanguage.googleapis.com/v1beta/interactions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "unit-test-key")
        let json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: PlannerURLProtocol.requestBody!) as? [String: Any]
        )
        XCTAssertEqual(json["store"] as? Bool, false)
        XCTAssertEqual((json["generation_config"] as? [String: Any])?["max_output_tokens"] as? Int, 4096)
        XCTAssertEqual(json["model"] as? String, "gemini-3.8-flash")
        XCTAssertTrue((json["input"] as? String ?? "").contains("Australia/Melbourne"))
        XCTAssertTrue((json["input"] as? String ?? "").contains("Outline tomorrow"))
        XCTAssertEqual((json["response_format"] as? [String: Any])?["mime_type"] as? String, "application/json")
    }

    func testHTTPAndIncompleteResponsesAreActionableWithoutLeakingBody() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PlannerURLProtocol.self]
        let service = AIPlannerService(session: URLSession(configuration: config))
        for status in [401, 403, 429, 500] {
            PlannerURLProtocol.responseStatus = status
            PlannerURLProtocol.body = Data("secret-provider-error".utf8)
            do {
                _ = try await service.generate(
                    prompt: "Study tomorrow",
                    apiKey: "key",
                    model: "gemini-3.8-flash",
                    now: now
                )
                XCTFail("HTTP \(status) must fail")
            } catch {
                XCTAssertFalse(error.localizedDescription.contains("secret-provider-error"))
            }
        }
        PlannerURLProtocol.responseStatus = 200
        PlannerURLProtocol.body = Data(#"{"status":"failed","steps":[]}"#.utf8)
        do {
            _ = try await service.generate(prompt: "Study", apiKey: "key", model: "gemini-3.8-flash", now: now)
            XCTFail("Incomplete response must not become a plan")
        } catch {}
    }

    static var response: Data {
        let plan =
            #"{"summary":"Start with an outline","tasks":[{"title":"Outline","dueDate":"2027-02-01T10:00:00+11:00","notes":"","reminderMinutes":15}]}"#
        return try! JSONSerialization.data(withJSONObject: [
            "status": "completed", "steps": [["type": "model_output", "content": [["type": "text", "text": plan]]]]
        ])
    }
}

private final class PlannerURLProtocol: URLProtocol {
    static var request: URLRequest?
    static var requestBody: Data?
    static var responseStatus = 200
    static var body = Data()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.request = request
        if let data = request.httpBody {
            Self.requestBody = data
        } else if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var result = Data(), buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let size = stream.read(&buffer, maxLength: buffer.count)
                if size <= 0 { break }
                result.append(buffer, count: size)
            }
            Self.requestBody = result
        }
        client?
            .urlProtocol(
                self,
                didReceive: HTTPURLResponse(
                    url: request.url!,
                    statusCode: Self.responseStatus,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                cacheStoragePolicy: .notAllowed
            )
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
