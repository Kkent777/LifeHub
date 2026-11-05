import SwiftUI
import SwiftData

struct WeatherPlanningFields: View {
    @Binding var draft: WeatherDraft
    @State private var choosing = false
    var body: some View {
        TextField("Activity location", text: $draft.locationName)
        Button(draft.location == nil ? "Resolve this location" : "Change location") { choosing = true }
            .accessibilityHint("Opens city search. Choose a result to confirm the forecast location.")
            .sheet(isPresented: $choosing) { LocationSearchView { draft.select($0) } }
        if draft.location == nil {
            Text(
                "Choose a search result to load its forecast. You can save this location text offline and resolve it later."
            )
            .font(.footnote).foregroundStyle(.secondary)
        }
        DatePicker("Planned activity time", selection: $draft.activityDate).accessibilityIdentifier("activityTime")
        Text("Times shown in \(TimeZone.current.identifier). Your deadline stays separate.").font(.footnote)
            .foregroundStyle(.secondary)
        Picker("Alert me about", selection: $draft.condition) {
            Text("Rain").tag(WeatherCondition.rainProbability)
            Text("High temperature").tag(WeatherCondition.highTemperature)
        }
        if draft.condition == .rainProbability {
            VStack(alignment: .leading) {
                Text("Rain probability ≥ \(Int(draft.rainThreshold))%")
                Slider(value: $draft.rainThreshold, in: 10...100, step: 5)
                    .accessibilityLabel("Rain probability threshold")
                    .accessibilityValue("\(Int(draft.rainThreshold)) percent")
                    .accessibilityHint("Adjusts the minimum rain probability for this activity's weather alert.")
            }
        } else {
            Stepper("Temperature ≥ \(Int(draft.heatThreshold))°C", value: $draft.heatThreshold, in: 15...45)
        }
        TextField("Preparation note", text: $draft.message, axis: .vertical)
            .accessibilityIdentifier("weatherPreparationNote")
        Picker("Remind me", selection: $draft.minutesBefore) {
            Text("15 minutes before").tag(15)
            Text("30 minutes before").tag(30)
            Text("1 hour before").tag(60)
            Text("2 hours before").tag(120)
        }
    }
}

struct WeatherPlanEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let itemID: UUID
    let activityOnly: Bool
    private let initial: LifeItemDraft

    @State private var draft: LifeItemDraft
    @State private var error: String?
    @State private var discard = false
    init(item: LifeItem, activityOnly: Bool) {
        itemID = item.id
        self.activityOnly = activityOnly
        let value = LifeItemDraft(item: item)
        initial = value
        _draft = State(initialValue: value)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    if activityOnly {
                        Section {
                            DatePicker("Planned activity time", selection: $draft.weather.activityDate)
                                .accessibilityIdentifier("activityTime")
                        } footer: {
                            Text("Saving changes the activity time only. Your item deadline stays the same.")
                        }
                    } else {
                        Section {
                            Toggle("Weather-aware planning", isOn: $draft.weatherEnabled)
                            if draft.weatherEnabled { WeatherPlanningFields(draft: $draft.weather) }
                        } footer: {
                            Text("A fresh forecast must meet your threshold before a notification can be scheduled.")
                        }
                    }
                    if let error { Text(error).foregroundStyle(Theme.danger) }
                }
                .listRowBackground(Theme.surface)
            }
            .plannerListBackground().navigationTitle(activityOnly ? "Activity time" : "Weather settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if draft != initial { discard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(draft.validationError != nil)
                        .accessibilityIdentifier("saveWeatherPlan")
                }
            }
            .confirmationDialog("Discard unsaved changes?", isPresented: $discard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(draft != initial)
    }

    private func save() {
        do {
            let store = LifeItemStore(context: context)
            var latest = LifeItemDraft(item: try store.item(id: itemID))
            if activityOnly {
                latest.weather.activityDate = draft.weather.activityDate
            } else {
                latest.weatherEnabled = draft.weatherEnabled
                latest.weather = draft.weather
            }
            try store.update(id: itemID, draft: latest)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
