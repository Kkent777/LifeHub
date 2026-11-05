import Foundation
import Combine

@MainActor final class WeatherCenter: ObservableObject {
    @Published private(set) var location: WeatherLocation
    @Published private(set) var forecasts: [String: WeatherForecast] = [:]
    @Published private(set) var errors: [String: String] = [:]
    @Published private(set) var loading: Set<String> = []
    private let service: WeatherService
    private let defaults: UserDefaults
    private var tasks: [String: Task<Void, Never>] = [:]

    init(service: WeatherService = WeatherService(), defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
        location =
            defaults.data(forKey: PreferenceKeys.weatherLocation)
            .flatMap { try? JSONDecoder().decode(WeatherLocation.self, from: $0) } ?? .melbourne
        forecasts =
            defaults.data(forKey: PreferenceKeys.weatherCache)
            .flatMap { try? JSONDecoder().decode([String: WeatherForecast].self, from: $0) } ?? [:]
    }

    func select(_ value: WeatherLocation) {
        location = value
        defaults.set(try? JSONEncoder().encode(value), forKey: PreferenceKeys.weatherLocation)
    }

    func refresh(_ value: WeatherLocation, force: Bool = false) async {
        if let task = tasks[value.id] {
            await task.value
            return
        }
        if !force, let cached = forecasts[value.id],
            Date.now.timeIntervalSince(cached.fetchedAt) < WeatherPlanning.cacheRefreshInterval
        {
            return
        }
        loading.insert(value.id)
        errors[value.id] = nil
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                loading.remove(value.id)
                tasks[value.id] = nil
            }
            do {
                forecasts[value.id] = try await service.forecast(for: value)
                // A bounded cache keeps activity locations available offline.
                if forecasts.count > 20,
                    let oldest = forecasts.min(by: { $0.value.fetchedAt < $1.value.fetchedAt })?.key
                {
                    forecasts.removeValue(forKey: oldest)
                }
                defaults.set(try? JSONEncoder().encode(forecasts), forKey: PreferenceKeys.weatherCache)
            } catch is CancellationError {} catch { errors[value.id] = error.localizedDescription }
        }
        tasks[value.id] = task
        await task.value
    }
}
