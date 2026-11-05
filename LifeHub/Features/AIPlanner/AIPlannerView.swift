import SwiftUI
import SwiftData

@MainActor struct AIPlannerView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(PreferenceKeys.aiPlannerModel) private var model = AIPlannerConfiguration.defaultModel
    @State private var connected = false
    @State private var showingConnection = false
    @State private var replacing = false
    @State private var discarding = false
    @State private var generation: Task<Void, Never>?
    @FocusState private var inputFocused: Bool

    @StateObject private var planner: AIPlannerSession

    init(planner: AIPlannerSession? = nil) {
        _planner = StateObject(wrappedValue: planner ?? AIPlannerSession())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                introduction
                HubCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("What would you like to plan?").font(.headline)
                        TextEditor(text: $planner.prompt).frame(minHeight: 130)
                            .scrollContentBackground(.hidden).padding(8)
                            .background(Theme.background, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityLabel("Your plan").accessibilityIdentifier("plannerPrompt")
                            .focused($inputFocused).disabled(planner.generating)
                        Text("\(planner.prompt.count) / 2,000 characters")
                            .font(.caption)
                            .foregroundStyle(
                                planner.prompt.count > AIPlannerConfiguration.maximumPromptLength
                                    ? Theme.danger : Theme.secondary
                            )
                        if planner.prompt.isEmpty {
                            Button {
                                planner.prompt =
                                    "Help me prepare an assignment due next Friday at 5 pm. Start three days before and remind me 1 hour before each task."
                            } label: {
                                Text("Try: Prepare an assignment for next Friday")
                                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).font(.subheadline).multilineTextAlignment(.leading)
                        }
                        Text(
                            "Your input, current date and time zone are sent to Google Gemini when you generate. Saved items stay on this device."
                        )
                        .font(.footnote).foregroundStyle(Theme.secondary)
                        Button {
                            inputFocused = false
                            if !connected {
                                showingConnection = true
                            } else if !planner.tasks.isEmpty {
                                replacing = true
                            } else {
                                generate()
                            }
                        } label: {
                            Label(connected ? "Generate plan" : "Connect Gemini", systemImage: "sparkles")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(EmeraldPrimaryStyle())
                        .disabled(
                            planner.generating
                                || (connected
                                    && (planner.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        || planner.prompt.count > AIPlannerConfiguration.maximumPromptLength))
                        )
                        .accessibilityIdentifier("generatePlan")
                        if planner.generating {
                            HStack {
                                ProgressView().tint(Theme.accent)
                                Text("Preparing your draft…").font(.subheadline)
                                Spacer()
                                Button("Cancel") { cancelGeneration() }.accessibilityIdentifier("cancelPlanGeneration")
                            }
                            .accessibilityElement(children: .contain)
                        }
                    }
                }
                if let error = planner.error {
                    Text(error).font(.subheadline).foregroundStyle(Theme.danger)
                        .accessibilityIdentifier("plannerError")
                }
                if let savedCount = planner.savedCount {
                    Label(
                        "\(savedCount) \(savedCount == 1 ? "task added" : "tasks added") to Life",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.headline).foregroundStyle(Theme.accent).accessibilityIdentifier("plannerSaved")
                }
                if !planner.tasks.isEmpty {
                    HStack {
                        Text("Review your plan").font(.title2.weight(.semibold))
                        Spacer()
                        Button("Discard", role: .destructive) { discarding = true }
                    }
                    Text(planner.summary).font(.subheadline).foregroundStyle(Theme.secondary)
                    Text("Edit each draft and check its deadline. Only selected tasks will be added.")
                        .font(.footnote).foregroundStyle(Theme.secondary)
                    ForEach(planner.tasks) { task in
                        // Controls can read their binding while a removed card is being torn down.
                        // Resolve by identity instead of retaining an invalid array index.
                        AIPlannedTaskCard(
                            task: Binding(
                                get: { planner.tasks.first { $0.id == task.id } ?? task },
                                set: { updated in
                                    if let index = planner.tasks.firstIndex(where: { $0.id == task.id }) {
                                        planner.tasks[index] = updated
                                    }
                                }
                            )
                        ) { planner.tasks.removeAll { $0.id == task.id } }
                    }
                    .disabled(planner.generating)
                }
            }
            .padding(20)
        }
        .emeraldBackground().navigationTitle("AI Planner").navigationBarTitleDisplayMode(.large)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if !planner.tasks.isEmpty {
                Button("Add \(planner.selected.count) \(planner.selected.count == 1 ? "task" : "tasks") to Life") {
                    planner.save(context: context)
                }
                .buttonStyle(EmeraldPrimaryStyle()).disabled(!planner.canSave || planner.generating)
                .accessibilityIdentifier("saveAIPlan")
                .padding(.horizontal, 20).padding(.vertical, 12).background(Theme.background)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingConnection = true
                } label: {
                    Label("AI connection", systemImage: "key")
                }
                .accessibilityIdentifier("plannerConnection")
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    inputFocused = false
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil,
                        from: nil,
                        for: nil
                    )
                }
                .accessibilityIdentifier("plannerKeyboardDone")
            }
        }
        .sheet(isPresented: $showingConnection) { AIPlannerConnectionView(onChange: refreshConnection) }
        .confirmationDialog("Replace your current draft plan?", isPresented: $replacing, titleVisibility: .visible) {
            Button("Generate a new plan", role: .destructive) { generate() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("Your current drafts will be replaced only if a new plan is generated successfully.")
        }
        .confirmationDialog("Discard these unsaved drafts?", isPresented: $discarding, titleVisibility: .visible) {
            Button("Discard drafts", role: .destructive) {
                planner.discard()
            }
        }
        .onAppear(perform: refreshConnection)
        .onDisappear { cancelGeneration() }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(Theme.accent).accessibilityHidden(true)
            Text("A little structure for what’s next.").font(.title2.weight(.semibold))
            Text("Describe a goal or a busy week. Turn it into small steps, then make the plan your own.")
                .font(.subheadline).foregroundStyle(Theme.secondary)
            if !connected {
                Link(destination: URL(string: "https://aistudio.google.com/apikey")!) {
                    HStack(spacing: 10) {
                        Image(systemName: "key")
                        Text("Get a free Gemini API key")
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Image(systemName: "arrow.up.right.square")
                    }
                    .font(.subheadline.weight(.semibold)).padding(14)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
                }
                .accessibilityIdentifier("getGeminiKey")
                Text(
                    "Opens Google AI Studio. Sign in, create a key, then return here to connect. Free tier limits apply."
                )
                .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
    }

    private func refreshConnection() {
        do { connected = try AIPlannerCredentials().read() != nil } catch { planner.error = error.localizedDescription }
    }

    private func cancelGeneration() {
        planner.cancelGeneration()
        generation?.cancel()
        generation = nil
    }

    private func generate() {
        let chosenModel = model
        generation = Task { @MainActor in
            do {
                guard let key = try AIPlannerCredentials().read() else { throw AIPlannerError.connection }
                await planner.generate(apiKey: key, model: chosenModel)
            } catch { planner.error = error.localizedDescription }
        }
    }

}

struct AIPlannedTaskCard: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var task: AIPlannedTask
    let remove: () -> Void
    private var deadline: Binding<Date> {
        Binding(get: { task.dueDate ?? .now }, set: { task.dueDate = $0 })
    }
    var body: some View {
        HubCard {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Include this task", isOn: $task.isSelected).font(.subheadline.weight(.medium))
                TextField("Task title", text: $task.title, axis: .vertical).font(.headline)
                    .accessibilityLabel("Task title")
                Toggle(
                    "Set a deadline",
                    isOn: Binding(
                        get: { task.dueDate != nil },
                        set: { task.dueDate = $0 ? Date.now.addingTimeInterval(86400) : nil }
                    )
                )
                if task.dueDate != nil {
                    if textSize >= .xxxLarge {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Deadline").font(.subheadline.weight(.medium))
                            DatePicker("Deadline date", selection: deadline, displayedComponents: .date)
                                .labelsHidden().accessibilityLabel("Deadline date")
                            DatePicker("Deadline time", selection: deadline, displayedComponents: .hourAndMinute)
                                .labelsHidden().accessibilityLabel("Deadline time")
                        }
                    } else {
                        DatePicker("Deadline", selection: deadline)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Reminder").font(.subheadline.weight(.medium))
                    Menu {
                        Button("Off") { task.reminderMinutes = nil }
                        ForEach(AIPlannedTask.reminderOptions, id: \.self) { minutes in
                            Button(reminderTitle(minutes)) { task.reminderMinutes = minutes }
                        }
                    } label: {
                        HStack {
                            Text(reminderTitle(task.reminderMinutes)).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.down").font(.subheadline)
                        }
                        .multilineTextAlignment(.leading).frame(minHeight: 44)
                    }
                    .accessibilityLabel("Reminder").accessibilityValue(reminderTitle(task.reminderMinutes))
                }
                Text("Notes").font(.subheadline.weight(.medium))
                TextField("Optional notes", text: $task.notes, axis: .vertical).font(.subheadline)
                    .accessibilityLabel("Task notes")
                if task.isSelected, let error = task.validationError() {
                    Text(error).font(.footnote).foregroundStyle(Theme.danger)
                }
                Button(role: .destructive, action: remove) {
                    Text("Remove draft")
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                        .foregroundStyle(.red)
                }
                .buttonStyle(.plain).font(.footnote)
            }
        }
    }

    private func reminderTitle(_ minutes: Int?) -> String {
        switch minutes {
        case nil: "Off"
        case 0: "At deadline"
        case 60: "1 hour before"
        case 120: "2 hours before"
        case 1440: "1 day before"
        default: "\(minutes ?? 0) minutes before"
        }
    }
}
