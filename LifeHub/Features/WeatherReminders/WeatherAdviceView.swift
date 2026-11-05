import SwiftUI
import SwiftData

struct WeatherAdviceView: View {
    @EnvironmentObject private var weather: WeatherCenter
    let rule: WeatherReminder
    var compact = false

    var body: some View { Group { if rule.modelContext != nil { content } } }

    private var content: some View {
        let location = rule.location
        return TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let advice = WeatherPlanning.advice(
                condition: rule.condition,
                threshold: rule.threshold,
                activityDate: rule.activityDate,
                location: location,
                forecast: location.flatMap { weather.forecasts[$0.id] },
                note: rule.message,
                now: timeline.date
            )
            VStack(alignment: .leading, spacing: 6) {
                if compact && rule.activityDate < timeline.date {
                    status("Activity has passed", systemImage: "clock").font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                } else if compact {
                    switch advice {
                    case .attention:
                        status("Weather threshold met", systemImage: "exclamationmark.triangle").font(.subheadline)
                            .foregroundStyle(Theme.warning)
                    case .belowThreshold:
                        status("Below weather threshold", systemImage: "checkmark.shield").font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                    case .unavailable:
                        status("Weather check needed", systemImage: "questionmark.circle").font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                    }
                } else {
                    switch advice {
                    case .attention(let message):
                        status("Prepare for this activity", systemImage: "exclamationmark.triangle")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.warning)
                        Text(message).font(.subheadline)
                        Text(
                            rule.condition == .rainProbability
                                ? "Hourly rain probability meets your ≥ \(Int(rule.threshold))% threshold."
                                : "Hourly temperature meets your ≥ \(Int(rule.threshold))°C threshold."
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    case .belowThreshold:
                        status("Below your weather threshold", systemImage: "checkmark.shield")
                            .font(.subheadline.weight(.semibold))
                        Text("The forecast does not currently trigger your preparation plan. Conditions can change.")
                            .font(.footnote).foregroundStyle(.secondary)
                    case .unavailable(let message):
                        status("Plan needs a weather check", systemImage: "questionmark.circle")
                            .font(.subheadline.weight(.semibold))
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("weatherAdvice")
        }
        .task(id: location?.id) { if let location { await weather.refresh(location) } }
    }

    private func status(_ title: String, systemImage: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: systemImage).accessibilityHidden(true)
            Text(title).fixedSize(horizontal: false, vertical: true).layoutPriority(1)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
