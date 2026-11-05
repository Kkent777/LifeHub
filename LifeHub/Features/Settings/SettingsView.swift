import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var weather: WeatherCenter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var choosing = false
    @State private var showingAIConnection = false
    @AppStorage(PreferenceKeys.appearance) private var appearance = "dark"
    @AppStorage(PreferenceKeys.textSizeChoice) private var textSizeChoice = AppTextSize.medium.rawValue
    private var selectedTextSize: AppTextSize { AppTextSize(rawValue: textSizeChoice) ?? .medium }

    var body: some View {
        List {
            Group {
                Section("Preferences") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Theme").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondary)
                        Picker("Theme", selection: $appearance) {
                            Text("Dark").tag("dark")
                            Text("Light").tag("light")
                            Text("System").tag("system")
                        }
                        .pickerStyle(.segmented).accessibilityIdentifier("appearancePicker")
                    }
                    .padding(.vertical, 4)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Text size").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondary)
                        Slider(
                            value: Binding(
                                get: { Double(selectedTextSize.rawValue) },
                                set: { textSizeChoice = min(2, max(0, Int($0.rounded()))) }
                            ),
                            in: 0...2,
                            step: 1
                        ) { Text("Text size") }
                        .tint(Theme.accent).accessibilityValue(selectedTextSize.title)
                        .accessibilityIdentifier("textSizeSlider")
                        .accessibilityHint("Adjusts text throughout LifeHub. Medium follows your iPhone text size.")
                        if dynamicTypeSize >= .xxxLarge {
                            VStack(spacing: 8) { textSizeChoices }
                        } else {
                            HStack(spacing: 8) { textSizeChoices }
                        }
                        Text("Your day, at a glance.").font(.body).foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                            .background(Theme.background, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityIdentifier("textSizePreview")
                    }
                    .padding(.vertical, 6)
                    NavigationLink {
                        NotificationSettingsView()
                    } label: {
                        Label("Notification settings", systemImage: "bell")
                    }
                    .accessibilityIdentifier("settingsNotifications")
                    Button {
                        showingAIConnection = true
                    } label: {
                        Label("AI connection", systemImage: "sparkles")
                    }
                }
                Section("Using LifeHub") {
                    NavigationLink {
                        InsightsView()
                    } label: {
                        Label("Insights", systemImage: "chart.bar.xaxis")
                    }
                    .accessibilityIdentifier("settingsInsights")
                    NavigationLink {
                        HowItWorksView()
                    } label: {
                        Label("How LifeHub works", systemImage: "map")
                    }
                    .accessibilityIdentifier("settingsHelp")
                }
                Section("Weather") {
                    HStack {
                        Text("Default location").foregroundStyle(Theme.ink)
                        Spacer(minLength: 12)
                        Button {
                            choosing = true
                        } label: {
                            HStack(spacing: 6) {
                                Text(weather.location.name)
                                Image(systemName: "chevron.down").font(.caption)
                            }
                            .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain).foregroundStyle(Theme.accent)
                        .accessibilityLabel("Choose default location, \(weather.location.name)")
                        .accessibilityHint("Opens city search. Choose a result to change the forecast location.")
                        .accessibilityIdentifier("defaultLocation")
                    }
                    NavigationLink {
                        WeatherRemindersView()
                    } label: {
                        Label("Weather Reminders", systemImage: "cloud.sun")
                    }
                    .accessibilityIdentifier("settingsWeather")
                    Link("Weather data by Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
                }
                Section("Accessibility") { NavigationLink("Accessibility options") { AccessibilityHelpView() } }
                Section("About") { NavigationLink("About LifeHub") { AboutLifeHubView() } }

                Section("Privacy") {
                    Text(
                        "AI Planner sends your entered plan, current date and time zone to Google Gemini only when you generate. Saved Life items are not included. Manage your personal API key in AI connection."
                    )
                    Text(
                        "Your items and notes stay on this device. City searches and forecast coordinates are sent to Open-Meteo. Item titles and preparation notes are never included in weather requests."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .listRowBackground(Theme.surface)
        }
        .plannerListBackground().navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingAIConnection) { AIPlannerConnectionView(onChange: {}) }
        .sheet(isPresented: $choosing) {
            LocationSearchView { location in
                weather.select(location)
                Task { await weather.refresh(location) }
            }
        }
    }

    private var textSizeChoices: some View {
        ForEach(AppTextSize.allCases) { size in
            Button {
                textSizeChoice = size.rawValue
            } label: {
                Text(size.title).font(.caption.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(selectedTextSize == size ? Theme.accent : Theme.secondary)
                    .background(
                        selectedTextSize == size ? Theme.accent.opacity(0.14) : .clear,
                        in: Capsule()
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityIdentifier("textSize.\(size.title)")
            .accessibilityAddTraits(selectedTextSize == size ? .isSelected : [])
            .accessibilityHint("Applies this text size throughout LifeHub.")
        }
    }
}

struct AccessibilityHelpView: View {
    var body: some View {
        List {
            Group {
                Text(
                    "LifeHub follows your iPhone’s text size and supports VoiceOver. Categories and urgency use words and icons as well as colour."
                )
                Text(
                    "In LifeHub Settings, slide Text size left for Small, to the middle for Medium or right for Large. Changes apply immediately and are saved. Medium follows your iPhone’s text size; Small and Large adjust it while keeping accessibility sizes available."
                )
                Text(
                    "For system text size, use iPhone Settings → Accessibility → Display & Text Size → Larger Text. Enable VoiceOver in Settings → Accessibility → VoiceOver."
                )
                Text(
                    "Insights includes category legends, deadline status counts and completion records alongside its charts. Use Choose day and status buttons to explore without chart gestures."
                )
            }
            .listRowBackground(Theme.surface)
        }
        .plannerListBackground().navigationTitle("Accessibility").navigationBarTitleDisplayMode(.inline)
    }
}

struct AboutLifeHubView: View {
    var body: some View {
        List {
            Group {
                Section {
                    Label("LifeHub", systemImage: "square.grid.2x2").font(.title2)
                    Text("One place for study and everyday responsibilities.")
                    Text("For university students and young adults managing independent life.")
                }
                Section("Developer") {
                    LabeledContent("Name", value: "Chenglin Li")
                    Text("Personal portfolio project")
                    Link(
                        "Project repository",
                        destination: URL(string: "https://github.com/Kkent777/LifeHub")!
                    )
                }
                Section("Version") {
                    Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                }
                Section("Your data") {
                    Text(
                        "Items stay on this device. No account is required. Weather requests send city search text and forecast coordinates to Open-Meteo."
                    )
                    Text(
                        "AI Planner sends your entered plan, current date and time zone to Google Gemini when you generate. Saved Life items are not included. Your personal API key is stored in this device's Keychain."
                    )
                }
                Section("Acknowledgements") {
                    Text(
                        "Built with Apple SwiftUI, SwiftData, Swift Charts, UserNotifications, Foundation and Security. No third-party Swift packages are included."
                    )
                    Link("Weather data by Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
                    Link(
                        "Weather data licence CC BY 4.0",
                        destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!
                    )
                    Link("AI Planner uses Google Gemini", destination: URL(string: "https://ai.google.dev/")!)
                    Text(
                        "OpenAI Codex assisted with implementation, debugging, testing and documentation. AI-assisted code and text require developer review and understanding."
                    )
                    Text(
                        "The visual direction follows the LifeHub Figma prototype. App icon and background artwork were created with AI assistance."
                    )
                }
            }
            .listRowBackground(Theme.surface)
        }
        .plannerListBackground().navigationTitle("About LifeHub").navigationBarTitleDisplayMode(.inline)
    }
}
