import SwiftUI
import SwiftData

struct WeatherRemindersView: View {
    @Query private var items: [LifeItem]
    @EnvironmentObject private var weather: WeatherCenter
    private var weatherItems: [LifeItem] {
        items.filter { !$0.isCompleted && $0.weatherReminder?.isEnabled == true }
            .sorted { $0.weatherReminder!.activityDate < $1.weatherReminder!.activityDate }
    }

    var body: some View {
        List {
            Section("Current weather") { WeatherCard(location: weather.location, compact: true) }
                .listRowBackground(Theme.surface)
            Section {
                Label("\(weatherItems.count) active weather plans", systemImage: "calendar.badge.clock")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
            } footer: {
                Text(
                    "Activity alerts use a fresh forecast at each plan’s location and time, and must match its condition."
                )
                .font(.footnote)
            }
            .listRowBackground(Theme.surface)
            if weatherItems.isEmpty {
                EmptyState(
                    title: "No weather plans yet",
                    symbol: "cloud.sun",
                    message: "Turn on Weather-aware planning when adding or editing a Task or Routine."
                )
            }
            ForEach(weatherItems) { item in WeatherPlanRow(item: item).listRowBackground(Theme.surface) }
        }
        .plannerListBackground().navigationTitle("Weather Reminders").navigationBarTitleDisplayMode(.inline)
    }
}

struct WeatherPlanRow: View {
    @EnvironmentObject private var reminders: ReminderCenter
    let item: LifeItem

    @State private var showingDetails = false
    @State private var openingItem = false
    var body: some View {
        if item.modelContext != nil, let rule = item.weatherReminder {
            VStack(alignment: .leading, spacing: 8) {
                // A plain button prevents List's whole-row NavigationLink from capturing Details taps.
                Button {
                    openingItem = true
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .top, spacing: 12) {
                            CategoryMark(category: item.category, size: 36)
                            Text(item.title).font(.headline).foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        Text(
                            "\(rule.activityDate.formatted(date: .abbreviated, time: .shortened)) · \(rule.locationName)"
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .buttonStyle(.plain).accessibilityIdentifier("weatherPlanOpen.\(item.id)")
                WeatherAdviceView(rule: rule, compact: true)
                Button {
                    showingDetails.toggle()
                } label: {
                    HStack {
                        Text("Plan details")
                        Spacer(minLength: 8)
                        Image(systemName: showingDetails ? "chevron.down" : "chevron.right")
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).font(.footnote)
                .accessibilityIdentifier("weatherPlanDetails.\(item.id)")
                .accessibilityValue(showingDetails ? "Expanded" : "Collapsed")
                .accessibilityHint("Shows or hides this plan's threshold and forecast explanation.")
                if showingDetails {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(
                            rule.condition == .rainProbability
                                ? "Rain ≥ \(Int(rule.threshold))%" : "Temperature ≥ \(Int(rule.threshold))°C"
                        )
                        .font(.footnote).foregroundStyle(Theme.secondary)
                        WeatherAdviceView(rule: rule).fixedSize(horizontal: false, vertical: true)
                        Text(reminders.status(for: rule).message).font(.footnote).foregroundStyle(Theme.secondary)
                    }
                    .padding(.top, 8)
                }
            }
            .padding(.vertical, 5).navigationDestination(isPresented: $openingItem) { LifeItemDetailView(item: item) }
        }
    }
}
