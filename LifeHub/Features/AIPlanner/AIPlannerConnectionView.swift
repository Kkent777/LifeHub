import SwiftUI

struct AIPlannerConnectionView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PreferenceKeys.aiPlannerModel) private var model = AIPlannerConfiguration.defaultModel
    @State private var key = ""
    @State private var modelDraft = AIPlannerConfiguration.defaultModel
    @State private var connected = false
    @State private var error: String?
    let onChange: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(connected ? "Personal key saved" : "Connect your personal API key", systemImage: "key")
                        .foregroundStyle(Theme.ink)
                    SecureField(connected ? "Replacement API key (optional)" : "Gemini API key", text: $key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("plannerAPIKey")
                    Link(
                        "Get a free Gemini API key",
                        destination: URL(string: "https://aistudio.google.com/apikey")!
                    )
                    Text("Sign in with Google, create an API key, then return and paste it above.")
                        .font(.footnote).foregroundStyle(Theme.secondary)
                    Link(
                        "Free tier and pricing",
                        destination: URL(string: "https://ai.google.dev/gemini-api/docs/pricing")!
                    )
                } header: {
                    Text("Gemini")
                } footer: {
                    Text(
                        "Your personal key is saved in this device’s Keychain. It is sent only to Google when you generate a plan. A free tier is available; model access and usage limits depend on your Google project."
                    )
                }
                Section("Model") {
                    TextField("Model identifier", text: $modelDraft)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("plannerModel")
                }
                Section("What is shared") {
                    Text(
                        "Generating sends the text you enter, the current date and your time zone to Google Gemini. Your saved Life items are not included."
                    )
                    Text("AI suggestions can be wrong. Review titles, dates and reminders before adding them to Life.")
                }
                if let error { Section { Text(error).foregroundStyle(Theme.danger) } }
                if connected {
                    Section {
                        Button("Remove saved key", role: .destructive) {
                            do {
                                try AIPlannerCredentials().remove()
                                key = ""
                                connected = false
                                onChange()
                            } catch { self.error = error.localizedDescription }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden).emeraldBackground()
            .navigationTitle("AI connection").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!connected && key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("savePlannerConnection")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder),
                            to: nil,
                            from: nil,
                            for: nil
                        )
                    }
                }
            }
            .onAppear {
                modelDraft = model
                do { connected = try AIPlannerCredentials().read() != nil } catch {
                    self.error = error.localizedDescription
                }
            }
        }
    }

    private func save() {
        let cleanModel = modelDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanModel.range(of: AIPlannerConfiguration.modelIdentifierPattern, options: .regularExpression) != nil
        else {
            error = "Enter a Gemini model identifier, such as gemini-3.8-flash."
            return
        }
        do {
            if !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { try AIPlannerCredentials().save(key) }
            model = cleanModel
            onChange()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
