import SwiftUI

struct HowItWorksView: View {
    var body: some View {
        List {
            Group {
                Section("LifeHub") {
                    Text("For students and young adults managing study and independent living.").font(.headline)
                    Text(
                        "Use one place for assignments, household bills, things that expire and regular routines. Plan outdoor activities using weather for their own time and location."
                    )
                }
                Section("Your daily flow") {
                    Label("1. Review Today", systemImage: "sun.max")
                    Text(
                        "Choose a deadline or open the highlighted item, then check overdue responsibilities and weather plans."
                    )
                    .foregroundStyle(.secondary)
                    Label("2. Open an item", systemImage: "doc.text")
                    Text(
                        "Review its due date, amount, advance notice or hourly activity forecast. Edit the plan when circumstances change."
                    )
                    .foregroundStyle(.secondary)
                    Label("3. Complete and check progress", systemImage: "checkmark.circle")
                    Text(
                        "Mark it complete. A repeating item creates the next occurrence; the finished one remains in Done and contributes to Insights."
                    )
                    .foregroundStyle(.secondary)
                }
                Section("Add a responsibility") {
                    Text(
                        "Tap + Add in Today or Life, choose Task, Bill, Expiry or Routine, then save. Use Life to search or filter all your records."
                    )
                }
                Section("Why these features work together") {
                    Text(
                        "Expiry items can appear before their deadline. Repeating responsibilities keep completion history. Activity weather checks use your chosen threshold and preparation note, so the forecast leads to a concrete action."
                    )
                }
                Section("Weather and reminders") {
                    Text(
                        "Weather advice is a forecast-based check shown in the app. Missing, older or out-of-range forecasts are labelled clearly. Enable notifications in Settings for future item reminders. Weather alerts need a fresh matching forecast before their reminder time. Open LifeHub before an activity to refresh; checks while the app is closed are not guaranteed."
                    )
                    .font(.subheadline)
                }
            }
            .listRowBackground(Theme.surface)
        }
        .plannerListBackground().navigationTitle("How LifeHub works").navigationBarTitleDisplayMode(.inline)
    }
}
