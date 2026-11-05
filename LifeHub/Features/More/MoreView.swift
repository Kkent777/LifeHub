import SwiftUI

struct MoreView: View {
    @EnvironmentObject private var weather: WeatherCenter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                NavigationLink {
                    WeatherRemindersView()
                } label: {
                    if dynamicTypeSize >= .xxxLarge {
                        destination("Weather", detail: weather.location.name, symbol: "cloud.sun", color: Theme.accent)
                    } else {
                        weatherPreview
                    }
                }
                .buttonStyle(PlannerPressStyle()).accessibilityIdentifier("moreWeather")
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24))

                VStack(alignment: .leading, spacing: 8) {
                    sectionTitle("Overview")
                    NavigationLink {
                        InsightsView()
                    } label: {
                        destination(
                            "Insights",
                            detail: "Charts and completion history",
                            symbol: "chart.xyaxis.line",
                            color: LifeCategory.routine.color
                        )
                    }
                    .buttonStyle(PlannerPressStyle()).accessibilityIdentifier("moreInsights")
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20))
                }

                VStack(alignment: .leading, spacing: 8) {
                    sectionTitle("Preferences")
                    VStack(spacing: 0) {
                        NavigationLink {
                            SettingsView()
                        } label: {
                            destination(
                                "Settings",
                                detail: "Appearance, location and privacy",
                                symbol: "slider.horizontal.3",
                                color: Theme.warning
                            )
                        }
                        .accessibilityIdentifier("moreSettings")
                        Divider().overlay(Theme.border).padding(.leading, 60)
                        NavigationLink {
                            NotificationSettingsView()
                        } label: {
                            destination("Notifications", symbol: "bell", color: Theme.accent)
                        }
                        .accessibilityIdentifier("moreNotifications")
                        Divider().overlay(Theme.border).padding(.leading, 60)
                        NavigationLink {
                            HowItWorksView()
                        } label: {
                            destination("How LifeHub works", symbol: "questionmark.circle", color: Theme.secondary)
                        }
                        .accessibilityIdentifier("moreHelp")
                    }
                    .buttonStyle(PlannerPressStyle()).background(Theme.surface, in: RoundedRectangle(cornerRadius: 20))
                }
                Label("Your items stay on this device", systemImage: "lock").font(.footnote)
                    .foregroundStyle(Theme.secondary).padding(.horizontal, 4)
            }
            .padding(20)
        }
        .emeraldBackground().navigationTitle("More").navigationBarTitleDisplayMode(.large)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.secondary).padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func destination(_ title: String, detail: String? = nil, symbol: String, color: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(color).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.secondary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var weatherPreview: some View {
        let forecast = weather.forecasts[weather.location.id]
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Weather").font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.secondary)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .center, spacing: 16) {
                Image(systemName: WeatherDescription.symbol(for: forecast?.currentCode)).symbolRenderingMode(.palette)
                    .foregroundStyle(Theme.accent, Theme.warning).font(.system(size: 44, weight: .light))
                    .frame(width: 54).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(weather.location.name).font(.subheadline).foregroundStyle(Theme.secondary)
                    Text(
                        forecast.map { WeatherDescription.text(for: $0.currentCode) }
                            ?? (weather.loading.contains(weather.location.id)
                                ? "Loading forecast…" : "Weather unavailable")
                    )
                    .font(.subheadline).foregroundStyle(Theme.ink)
                }
                Spacer(minLength: 4)
                Text(forecast?.currentTemperature.map { "\(Int($0.rounded()))°" } ?? "—")
                    .font(.largeTitle.weight(.medium)).monospacedDigit().foregroundStyle(Theme.ink)
            }
            if let forecast {
                HStack {
                    Text(forecast.rainProbability.map { "Rain \(Int($0.rounded()))%" } ?? "Rain unavailable")
                    Spacer()
                    Text(
                        weather.errors[weather.location.id] != nil
                            ? "Saved forecast"
                            : Date.now.timeIntervalSince(forecast.fetchedAt) > WeatherPlanning.maximumForecastAge
                                ? "Older forecast"
                                : "Updated \(forecast.fetchedAt.formatted(date: .omitted, time: .shortened))"
                    )
                }
                .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
        .padding(20).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
    }
}
