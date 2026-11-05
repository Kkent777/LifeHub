import SwiftUI

struct LocationSearchView: View {
    @Environment(\.dismiss) private var dismiss
    let onSelect: (WeatherLocation) -> Void

    @State private var query = ""
    @State private var results: [WeatherLocation] = []
    @State private var error: String?
    @State private var loading = false
    @State private var searched = false
    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        TextField("City or suburb", text: $query).textInputAutocapitalization(.words)
                            .accessibilityIdentifier("locationSearch")
                    } footer: {
                        Text(
                            "Choose a matching result to confirm its coordinates and time zone. Only this search text is sent to Open-Meteo."
                        )
                    }
                    if loading { ProgressView("Searching…") }
                    if let error { Text(error).foregroundStyle(.secondary) }
                    ForEach(results) { value in
                        Button {
                            onSelect(value)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(value.name).foregroundStyle(.primary)
                                Text(
                                    [value.country, value.timeZoneIdentifier].compactMap { $0 }.joined(separator: " · ")
                                )
                                .font(.footnote).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    if searched && results.isEmpty && !loading && error == nil {
                        Text("No matching places. Try a nearby city.").foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .plannerListBackground().navigationTitle("Choose location").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task(id: query) {
                results = []
                error = nil
                searched = false
                let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard text.count >= 2 else {
                    loading = false
                    return
                }
                loading = true
                do {
                    try await Task.sleep(for: .milliseconds(400))
                    let found = try await WeatherService().searchLocations(query: text)
                    try Task.checkCancellation()
                    results = found
                    searched = true
                    loading = false
                } catch is CancellationError {} catch {
                    if !Task.isCancelled {
                        self.error = error.localizedDescription
                        loading = false
                    }
                }
            }
        }
    }
}
