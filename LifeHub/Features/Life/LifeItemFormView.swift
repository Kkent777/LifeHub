import SwiftUI
import UIKit
import SwiftData

struct LifeItemFormView: View {
    @Environment(\.modelContext) private var context
    let itemID: UUID?
    let onCancel: () -> Void
    let onSave: (UUID) -> Void
    @State private var initial: LifeItemDraft

    @State private var draft: LifeItemDraft
    @State private var error: String?
    @State private var discard = false
    @State private var saving = false
    @State private var inputActive = false
    @AccessibilityFocusState private var validationFocused: Bool
    // Bill entry uses a decimal pad without a Return key, so the form provides a separate dismissal action.
    init(category: LifeCategory, onCancel: @escaping () -> Void, onSave: @escaping (UUID) -> Void = { _ in }) {
        var value = LifeItemDraft(category: category)
        value.reminderMinutes =
            UserDefaults.standard.object(forKey: PreferenceKeys.defaultReminderMinutes) as? Int
            ?? LifeItemDraft.defaultReminderMinutes
        _initial = State(initialValue: value)
        _draft = State(initialValue: value)
        itemID = nil
        self.onCancel = onCancel
        self.onSave = onSave
    }

    init(item: LifeItem, onCancel: @escaping () -> Void, onSave: @escaping (UUID) -> Void) {
        let value = LifeItemDraft(item: item)
        _initial = State(initialValue: value)
        _draft = State(initialValue: value)
        itemID = item.id
        self.onCancel = onCancel
        self.onSave = onSave
    }

    private var category: LifeCategory { draft.category }

    var body: some View {
        ScrollViewReader { scroll in
            Form {
                Group {
                    Section("Details") {
                        HStack(spacing: 14) {
                            CategoryMark(category: category, size: 48)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(category.rawValue).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink)
                                Text(category.subtitle).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4).listRowBackground(category.wash)
                        TextField("Title", text: $draft.title).font(.body.weight(.medium))
                            .accessibilityIdentifier("itemTitle")
                            .accessibilityHint("Required. Names this item.")
                        if draft.cleanTitle.isEmpty {
                            Text("Enter a title.").font(.footnote).foregroundStyle(Theme.danger)
                                .accessibilityIdentifier("titleValidation")
                                .id("formValidation")
                                .accessibilityFocused($validationFocused)
                        }
                        DatePicker(category == .expiry ? "Expiry date" : "Due date", selection: $draft.dueDate)
                        Picker("Priority", selection: $draft.priority) {
                            ForEach(ItemPriority.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    }
                    if category == .bill {
                        Section("Payment") {
                            TextField("Amount", text: $draft.amount).keyboardType(.decimalPad)
                                .accessibilityIdentifier("billAmount")
                            if !draft.cleanTitle.isEmpty, let validation = draft.validationError {
                                Text(validation).font(.footnote).foregroundStyle(Theme.danger)
                                    .accessibilityIdentifier("formValidation")
                                    .id("formValidation")
                                    .accessibilityFocused($validationFocused)
                            }
                            Picker("Currency", selection: $draft.currencyCode) {
                                ForEach(LifeItemDraft.supportedCurrencyCodes, id: \.self) { Text($0).tag($0) }
                            }
                        }
                    }
                    if category == .bill || category == .routine {
                        Section {
                            Picker("Frequency", selection: $draft.recurrence) {
                                ForEach(Recurrence.allCases.filter { category != .routine || $0 != .none }, id: \.self)
                                {
                                    Text($0.rawValue).tag($0)
                                }
                            }
                        } header: {
                            Text("Repeat")
                        } footer: {
                            Text(
                                "Completing this occurrence keeps its history and creates the next future occurrence. Missed dates are skipped."
                            )
                        }
                    }
                    if category == .expiry {
                        Section {
                            Stepper(
                                "Show \(draft.expiryReminderDays) days early",
                                value: $draft.expiryReminderDays,
                                in: 0...3650
                            )
                        } header: {
                            Text("Advance notice")
                        } footer: {
                            Text("This item appears in Today’s Upcoming section during this window.")
                        }
                    }
                    Section {
                        Toggle("Remind me", isOn: $draft.reminderEnabled)
                        if draft.reminderEnabled {
                            Picker("Before due date", selection: $draft.reminderMinutes) {
                                Text("At the due time").tag(0)
                                Text("15 minutes").tag(15)
                                Text("1 hour").tag(60)
                                Text("1 day").tag(1440)
                            }
                        }
                    } header: {
                        Text("Reminder")
                    } footer: {
                        Text(
                            "Future reminders are scheduled when notifications are allowed. Times that have already passed are skipped."
                        )
                    }
                    if category == .task || category == .routine { weatherSection }
                    Section("Notes") {
                        TextField("Add a note", text: $draft.notes, axis: .vertical).lineLimit(3...6)
                            .accessibilityIdentifier("itemNotes")
                    }
                    if category != .bill, !draft.cleanTitle.isEmpty, let validation = draft.validationError {
                        Section {
                            Text(validation).font(.footnote).foregroundStyle(Theme.danger)
                                .accessibilityIdentifier("formValidation")
                                .id("formValidation")
                                .accessibilityFocused($validationFocused)
                        }
                    }
                    if let error {
                        Section { Text(error).foregroundStyle(Theme.danger).accessibilityIdentifier("saveError") }
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .plannerListBackground().scrollDismissesKeyboard(.interactively)
            .navigationTitle("\(itemID == nil ? "Add" : "Edit") \(category.rawValue)")
            .navigationBarTitleDisplayMode(.inline).navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if draft != initial { discard = true } else { onCancel() } }
                        .accessibilityIdentifier("cancelItem")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).fontWeight(.semibold).disabled(saving || draft.validationError != nil)
                        .accessibilityIdentifier("saveItem")
                        .accessibilityHint(draft.validationError ?? "Saves this item and its reminder preferences.")
                }
            }
            // A bounded accessory keeps input dismissal independent of native keyboard toolbar layout.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if inputActive {
                    HStack {
                        Spacer()
                        Button("Done") {
                            UIApplication.shared.sendAction(
                                #selector(UIResponder.resignFirstResponder),
                                to: nil,
                                from: nil,
                                for: nil
                            )
                        }
                        .font(.body.weight(.semibold)).frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier("dismissKeyboard")
                    }
                    .padding(.horizontal, 20).background(Theme.surface)
                }
            }
            // Observe editing so Done also remains available with a connected hardware keyboard.
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { _ in
                inputActive = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidEndEditingNotification)) { _ in
                inputActive = false
            }
            .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidBeginEditingNotification)) { _ in
                inputActive = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidEndEditingNotification)) { _ in
                inputActive = false
            }
            .onChange(of: inputActive) { wasEditing, isEditing in
                // Explain remaining errors after editing, without interrupting each keystroke.
                if wasEditing && !isEditing && draft.validationError != nil {
                    scroll.scrollTo("formValidation", anchor: .center)
                    Task { @MainActor in
                        await Task.yield()
                        if !inputActive && draft.validationError != nil { validationFocused = true }
                    }
                }
            }
            .interactiveDismissDisabled(draft != initial)
            .confirmationDialog("Discard unsaved changes?", isPresented: $discard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive, action: onCancel)
                Button("Keep editing", role: .cancel) {}
            }
            .alert("Couldn’t save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var weatherSection: some View {
        Section {
            Toggle("Weather-aware planning", isOn: $draft.weatherEnabled).accessibilityIdentifier("weatherAwareToggle")
            if draft.weatherEnabled { WeatherPlanningFields(draft: $draft.weather) }
        } header: {
            Text("Weather for this activity")
        } footer: {
            Text(
                "Activity time is independent of your deadline. A fresh matching forecast and notification permission are needed for an alert."
            )
        }
    }

    private func save() {
        guard !saving else { return }
        saving = true
        do {
            let store = LifeItemStore(context: context)
            let id: UUID
            if let itemID {
                try store.update(id: itemID, draft: draft)
                id = itemID
            } else {
                id = try store.create(draft: draft)
            }
            onSave(id)
        } catch {
            self.error = error.localizedDescription
            saving = false
        }
    }
}
