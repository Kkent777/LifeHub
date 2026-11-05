import SwiftUI
import SwiftData

struct LifeItemDetailView: View {
    @EnvironmentObject private var reminders: ReminderCenter
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let item: LifeItem

    @State private var editing = false
    @State private var editSession = UUID()
    @State private var deleting = false
    @State private var weatherEditing = false
    @State private var activityEditing = false
    @State private var error: String?
    @State private var removed = false
    @State private var completedFeedback = 0
    var body: some View { Group { if removed || item.modelContext == nil { Color.clear } else { detailContent } } }

    private var detailContent: some View {
        List {
            Group {
                Section {
                    HStack(spacing: 12) {
                        CategoryMark(category: item.category, size: 48, completed: item.isCompleted)
                        Text(item.category.rawValue).font(.subheadline.weight(.semibold))
                            .foregroundStyle(item.category.color)
                    }
                    .listRowBackground(item.category.wash)
                    Text(item.title).font(.title.weight(.semibold)).foregroundStyle(Theme.ink)
                        .accessibilityIdentifier("detailTitle")
                        .accessibilityAddTraits(.isHeader)
                    LabeledContent(
                        item.category == .expiry ? "Expires" : "Due",
                        value: item.dueDate.formatted(date: .abbreviated, time: .shortened)
                    )
                    .accessibilityElement(children: .combine).accessibilityIdentifier("itemDueDate")
                    LabeledContent("Priority", value: item.priority.rawValue)
                    if let amount = item.amount {
                        LabeledContent("Amount") { Text(amount, format: .currency(code: item.currencyCode ?? "AUD")) }
                    }
                    if item.recurrence != .none { LabeledContent("Repeats", value: item.recurrence.rawValue) }
                    if item.category == .expiry {
                        LabeledContent("Advance notice", value: "\(item.expiryReminderDays) days")
                    }
                    if let completed = item.completedAt {
                        Label(
                            "Completed \(completed.formatted(date: .abbreviated, time: .shortened))",
                            systemImage: "checkmark.circle.fill"
                        )
                        .foregroundStyle(LifeCategory.routine.color)
                    }
                }
                if !item.notes.isEmpty { Section("Notes") { Text(item.notes) } }
                if let minutes = item.reminderOffsetMinutes {
                    Section("Reminder preference") {
                        Text("\(minutes) minutes before the due time")
                        Text(reminders.status(for: item).message).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let rule = item.weatherReminder, rule.isEnabled {
                    Section("Weather for this activity") {
                        LabeledContent("Location", value: rule.locationName)
                        LabeledContent(
                            "Activity time",
                            value: rule.activityDate.formatted(date: .abbreviated, time: .shortened)
                        )
                        Text(
                            rule.condition == .rainProbability
                                ? "Rain probability ≥ \(Int(rule.threshold))%"
                                : "Temperature ≥ \(Int(rule.threshold))°C"
                        )
                        if !rule.message.isEmpty {
                            Text("Your preparation plan").font(.footnote).foregroundStyle(.secondary)
                            Text(rule.message)
                        }
                        WeatherAdviceView(rule: rule)
                        if let location = rule.location {
                            WeatherCard(location: location, activityDate: rule.activityDate)
                        } else {
                            Text("Edit this item and choose a location result to load its forecast.")
                                .foregroundStyle(.secondary)
                        }
                        Text(reminders.status(for: rule).message).font(.footnote).foregroundStyle(.secondary)
                        Button("Edit weather settings") { weatherEditing = true }
                            .accessibilityIdentifier("editWeatherSettings")
                        Button("Change activity time") { activityEditing = true }
                            .accessibilityIdentifier("changeActivityTime")
                    }
                }
                if !item.isCompleted {
                    Section {
                        Button {
                            perform {
                                try LifeItemStore(context: context).complete(id: item.id)
                                completedFeedback += 1
                                AccessibilityNotification.Announcement("\(item.title) marked complete.").post()
                            }
                        } label: {
                            Label("Mark complete", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.onAccent)
                                .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(EmeraldPrimaryStyle()).accessibilityIdentifier("completeItem")
                        .accessibilityHint(
                            item.recurrence == .none
                                ? "Moves this item to Done and keeps its completion history."
                                : "Keeps this completion in Done and creates the next future occurrence."
                        )
                        if item.recurrence != .none {
                            Text("Completing creates the next future occurrence and keeps this record in Done.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    Button("Delete item", role: .destructive) { deleting = true }.accessibilityIdentifier("deleteItem")
                }
            }
            .listRowBackground(Theme.surface)
        }
        .plannerListBackground().sensoryFeedback(.success, trigger: completedFeedback).navigationTitle("Item details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Edit") {
                editSession = UUID()
                editing = true
            }
            .accessibilityIdentifier("editItem")
        }
        .sheet(isPresented: $editing) {
            NavigationStack {
                LifeItemFormView(item: item, onCancel: { editing = false }, onSave: { _ in editing = false })
                    .id(editSession)
            }
        }
        .sheet(isPresented: $weatherEditing) { WeatherPlanEditor(item: item, activityOnly: false) }
        .sheet(isPresented: $activityEditing) { WeatherPlanEditor(item: item, activityOnly: true) }
        .confirmationDialog("Delete this item?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { deleteItem() }
        } message: {
            Text("This removes this occurrence and its weather plan. Other recurring occurrences are kept.")
        }
        .alert("Couldn’t update item", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func deleteItem() {
        let id = item.id
        // Do not render a SwiftData object after save has invalidated its backing data.
        removed = true
        do {
            try LifeItemStore(context: context).delete(id: id)
            dismiss()
        } catch {
            removed = false
            self.error = error.localizedDescription
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
}
