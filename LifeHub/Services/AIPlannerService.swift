import Foundation

enum AIPlannerError: LocalizedError {
    case input, connection, authentication, quota, unavailable, invalidPlan
    var errorDescription: String? {
        switch self {
        case .input: "Enter a plan of up to 2,000 characters."
        case .connection: "Connect your Gemini API key and choose a valid model in AI connection."
        case .authentication:
            "Gemini could not authorise this request. Check your API key and its access in AI connection."
        case .quota: "Gemini’s usage limit was reached. Check your API quota and try again later."
        case .unavailable:
            "Couldn’t reach Gemini. Check your connection and model, then try again. Your drafts are unchanged."
        case .invalidPlan:
            "Gemini did not return a complete task plan. Try a more specific request. Your drafts are unchanged."
        }
    }
}

struct AIPlannerService: AIPlannerGenerating {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }

    func generate(
        prompt: String,
        apiKey: String,
        model: String,
        now: Date = .now,
        timeZone: TimeZone = .current
    ) async throws -> AIPlanDraft {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= AIPlannerConfiguration.maximumPromptLength else {
            throw AIPlannerError.input
        }
        guard !apiKey.isEmpty, apiKey.count <= AIPlannerConfiguration.maximumAPIKeyLength,
            !apiKey.contains(where: { $0.isNewline }),
            model.range(of: AIPlannerConfiguration.modelIdentifierPattern, options: .regularExpression) != nil
        else { throw AIPlannerError.connection }
        let timestamp = ISO8601DateFormatter().string(from: now)
        let instruction = """
            Turn the user's request into 1–12 practical, concise Task drafts for LifeHub.
            Current instant: \(timestamp). User timezone: \(timeZone.identifier).
            Resolve relative dates in this timezone, including daylight saving. Return ISO8601 timestamps with an explicit offset.
            If a deadline is not specified clearly, return dueDate: null and explain in notes.
            Never invent a bill amount, booking, completed action, or existing item. No tools or actions are available.
            Use the user's language for titles and notes. Keep deadlines in the future; explain timing assumptions in summary.
            Reminder minutes must be null (off), 0, 15, 30, 60, 120 or 1440. Do not propose a reminder in the past.
            Preserve the final deadline and put preparation steps before it. All suggestions are reviewed before saving.
            User request follows:
            \(text)
            """
        let taskSchema: [String: Any] = [
            "type": "object",
            "properties": [
                "title": ["type": "string"], "dueDate": ["type": ["string", "null"]],
                "notes": ["type": "string"], "reminderMinutes": ["type": ["integer", "null"]]
            ], "required": ["title", "dueDate", "notes", "reminderMinutes"], "additionalProperties": false
        ]
        let body: [String: Any] = [
            "model": model, "input": instruction, "store": false,
            "generation_config": ["max_output_tokens": 4096],
            "response_format": [
                "type": "text", "mime_type": "application/json",
                "schema": [
                    "type": "object",
                    "properties": [
                        "summary": ["type": "string"],
                        "tasks": [
                            "type": "array", "minItems": 1, "maxItems": AIPlannerConfiguration.maximumTaskCount,
                            "items": taskSchema
                        ]
                    ], "required": ["summary", "tasks"], "additionalProperties": false
                ]
            ]
        ]
        var request = URLRequest(
            url: URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions")!,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 60
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw AIPlannerError.unavailable
        }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw AIPlannerError.unavailable }
        if [401, 403].contains(http.statusCode) { throw AIPlannerError.authentication }
        if http.statusCode == 429 { throw AIPlannerError.quota }
        guard (200..<300).contains(http.statusCode) else { throw AIPlannerError.unavailable }
        struct Interaction: Decodable {
            struct Step: Decodable {
                struct Content: Decodable {
                    let type: String
                    let text: String?
                }
                let type: String
                let content: [Content]?
            }
            let status: String
            let steps: [Step]
        }
        guard data.count <= 262_144,
            let interaction = try? JSONDecoder().decode(Interaction.self, from: data),
            interaction.status == "completed"
        else { throw AIPlannerError.invalidPlan }
        let output = interaction.steps.filter { $0.type == "model_output" }
            .flatMap { $0.content ?? [] }.filter { $0.type == "text" }.compactMap(\.text).joined()
        return try AIPlanDraft.decode(json: Data(output.utf8))
    }
}
