import SwiftUI

struct WeatherCard: View {
    @EnvironmentObject private var weather: WeatherCenter
    let location: WeatherLocation
    var activityDate: Date? = nil
    var compact = false

    private var forecast: WeatherForecast? { weather.forecasts[location.id] }

    private var displayCode: Int? {
        activityDate.flatMap { forecast?.hour(at: $0)?.code } ?? (activityDate == nil ? forecast?.currentCode : nil)
    }

    private var weatherWash: Color { displayCode == 0 || displayCode == 1 ? Theme.calendar : Theme.sky }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(location.name, systemImage: "mappin.and.ellipse").font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 4)
                if weather.loading.contains(location.id) {
                    ProgressView().frame(minWidth: 44, minHeight: 44)
                } else {
                    Button {
                        Task { await weather.refresh(location, force: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise").font(.subheadline.weight(.semibold))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Refresh weather")
                }
            }
            if let forecast {
                if let activityDate {
                    if let hour = forecast.hour(at: activityDate) {
                        conditions(temperature: hour.temperature, code: hour.code, rain: hour.rainProbability)
                    } else {
                        Text("This activity is outside the available hourly forecast. Check again closer to the date.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                } else {
                    conditions(
                        temperature: forecast.currentTemperature,
                        code: forecast.currentCode,
                        rain: forecast.rainProbability
                    )
                    if !compact {
                        Text("High \(temperature(forecast.high)) · Low \(temperature(forecast.low))").font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(
                    "Updated \(forecast.fetchedAt.formatted(date: .abbreviated, time: .shortened))\(Date.now.timeIntervalSince(forecast.fetchedAt) > WeatherPlanning.maximumForecastAge ? " · Older forecast" : "")"
                )
                .font(.footnote).foregroundStyle(.secondary)
            } else if !weather.loading.contains(location.id) {
                Label("Weather unavailable", systemImage: "cloud.slash").font(.subheadline).foregroundStyle(.secondary)
            }
            if let error = weather.errors[location.id] {
                Text(forecast == nil ? error : "Showing saved forecast. \(error)").font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: location.id) { await weather.refresh(location) }
    }

    private func conditions(temperature value: Double?, code: Int?, rain: Double?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                weatherSymbol(code)
                conditionsText(value, code: code, rain: rain)
            }
            VStack(alignment: .leading, spacing: 10) {
                weatherSymbol(code)
                conditionsText(value, code: code, rain: rain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(weatherWash, in: RoundedRectangle(cornerRadius: 18))
    }

    private func weatherSymbol(_ code: Int?) -> some View {
        Image(systemName: WeatherDescription.symbol(for: code)).symbolRenderingMode(.palette)
            .foregroundStyle(Theme.accent, Theme.warning).font(.system(size: compact ? 38 : 48, weight: .regular))
            .frame(width: compact ? 48 : 60).accessibilityHidden(true)
    }

    private func conditionsText(_ value: Double?, code: Int?, rain: Double?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(temperature(value)) · \(WeatherDescription.text(for: code))")
                .font(compact ? .headline : .title2.weight(.semibold)).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("Rain \(percent(rain))").font(.footnote).foregroundStyle(Theme.ink)
        }
    }

    private func temperature(_ value: Double?) -> String { value.map { "\(Int($0.rounded()))°C" } ?? "—" }

    private func percent(_ value: Double?) -> String { value.map { "\(Int($0.rounded()))%" } ?? "unavailable" }
}
