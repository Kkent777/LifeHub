enum AIPlannerConfiguration {
    static let defaultModel = "gemini-3.8-flash"
    static let modelIdentifierPattern = #"^gemini-[A-Za-z0-9.\-]+$"#

    // Transport validation and draft review must accept the same plan limits.
    static let maximumPromptLength = 2000
    static let maximumSummaryLength = 2000
    static let maximumTaskCount = 12
    static let maximumTitleLength = 160
    static let maximumNotesLength = 4000
    static let maximumAPIKeyLength = 512
}
