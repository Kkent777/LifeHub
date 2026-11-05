import SwiftUI
import SwiftData

struct TodayView: View {
    @EnvironmentObject private var weather: WeatherCenter
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Query private var items: [LifeItem]
    @State private var selectedDeadline: UUID?
    @State private var adding = false
    @State private var addSession = UUID()
    @State private var savedID: UUID?
    @State private var showOtherPlans = false
    @State private var error: String?
    @State private var completedFeedback = 0
    @State private var scrollOffset: CGFloat = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let snapshot = DashboardSnapshot(items: items, now: timeline.date)
            let focus = DeadlineFocus.item(in: snapshot, selectedID: selectedDeadline)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(timeline.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
                        .font(.subheadline).foregroundStyle(Theme.secondary)
                    weatherSummary
                    overview(snapshot)
                    VStack(spacing: 4) {
                        Text("Today’s deadlines").font(.subheadline).foregroundStyle(Theme.secondary)
                            .accessibilityAddTraits(.isHeader)
                        TodayDeadlineArc(groups: DeadlineFocus.groups(in: snapshot), selectedID: focus?.id) {
                            selectedDeadline = $0
                        }
                    }
                    if let focus { focusItem(focus, overdue: focus.dueDate < timeline.date) }
                    let remaining = snapshot.today.filter { $0.id != focus?.id }
                    section(focus != nil && !snapshot.today.isEmpty ? "Also due today" : "Due today", items: remaining)
                    section(
                        "Overdue",
                        items: Array(snapshot.overdue.filter { $0.id != focus?.id }.prefix(3)),
                        total: snapshot.overdue.count
                    )
                    if snapshot.overdue.count > 3 {
                        NavigationLink("Review all \(snapshot.overdue.count) overdue items") {
                            DashboardItemsView(kind: .overdue)
                        }
                        .font(.subheadline).frame(minHeight: 44)
                    }
                    activityPlans(now: timeline.date)
                    section("Upcoming", items: snapshot.upcoming.filter { $0.id != focus?.id })
                    if !snapshot.upcoming.isEmpty {
                        Text("The next 7 days, plus expiry items in their advance notice window.").font(.footnote)
                            .foregroundStyle(Theme.secondary)
                    }
                    if snapshot.activeCount == 0 {
                        EmptyState(
                            title: "A clear day",
                            symbol: "checkmark.circle",
                            message: "Add a task, bill, expiry or routine to get started."
                        )
                    } else if focus == nil {
                        EmptyState(
                            title: "You’re clear for now",
                            symbol: "sun.max",
                            message: "Your later items are waiting in Life."
                        )
                    }
                }
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 24)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .named("todayScroll")).minY
                } action: { offset in
                    scrollOffset = min(0, offset)
                }
            }
            .coordinateSpace(name: "todayScroll")
            .background {
                ZStack {
                    Theme.background.ignoresSafeArea()
                    // Keep the selected full-screen atmosphere at the top. It follows the
                    // scroll and fades away before later rows need a solid reading surface.
                    EmeraldBackdrop().offset(y: scrollOffset).opacity(max(0, 1 + Double(scrollOffset) / 160))
                }
            }
            .refreshable { await weather.refresh(weather.location, force: true) }
        }
        .navigationTitle("Today").navigationBarTitleDisplayMode(.large)
        .toolbarBackground(Theme.background, for: .navigationBar).sensoryFeedback(.success, trigger: completedFeedback)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                AddItemButton {
                    addSession = UUID()
                    adding = true
                }
            }
        }
        .sheet(isPresented: $adding) { QuickAddView { savedID = $0 }.id(addSession) }
        .navigationDestination(
            isPresented: Binding(get: { savedID != nil && !adding }, set: { if !$0 { savedID = nil } })
        ) { if let item = items.first(where: { $0.id == savedID }) { LifeItemDetailView(item: item) } }
        .alert("Couldn’t complete item", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private var weatherSummary: some View {
        let forecast = weather.forecasts[weather.location.id]
        return NavigationLink {
            WeatherRemindersView()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                if dynamicTypeSize.isAccessibilitySize {
                    Text(weather.location.name).font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if let forecast {
                        Text(
                            "\(forecast.currentTemperature.map { "\(Int($0.rounded()))°C" } ?? "—") · \(WeatherDescription.text(for: forecast.currentCode))"
                        )
                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        Text("Rain \(forecast.rainProbability.map { "\(Int($0.rounded()))%" } ?? "unavailable")")
                            .font(.subheadline)
                    } else {
                        Text(weather.loading.contains(weather.location.id) ? "Loading…" : "Weather unavailable")
                            .font(.subheadline)
                    }
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: WeatherDescription.symbol(for: forecast?.currentCode)).font(.title2)
                            .accessibilityLabel(WeatherDescription.text(for: forecast?.currentCode))
                        Text(
                            forecast.map {
                                "\(weather.location.name) \($0.currentTemperature.map { "\(Int($0.rounded()))°C" } ?? "—") · Rain \($0.rainProbability.map { "\(Int($0.rounded()))%" } ?? "unavailable")"
                            }
                                ?? "\(weather.location.name) · \(weather.loading.contains(weather.location.id) ? "Loading…" : "Weather unavailable")"
                        )
                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote).accessibilityHidden(true)
                    }
                }
                if let forecast {
                    Text(
                        "Updated \(forecast.fetchedAt.formatted(date: .omitted, time: .shortened))\(Date.now.timeIntervalSince(forecast.fetchedAt) > WeatherPlanning.maximumForecastAge ? " · Older forecast" : "")"
                    )
                    .font(.footnote)
                }
                if weather.errors[weather.location.id] != nil {
                    Text(
                        forecast == nil
                            ? "Open Weather or pull to refresh." : "Showing saved forecast · pull to refresh"
                    )
                    .font(.footnote)
                }
            }
            .foregroundStyle(Theme.secondary).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 8)
            // A dark readable surface protects small forecast text from the glass highlight.
            .background {
                RoundedRectangle(cornerRadius: 16)
                    .fill((colorScheme == .light ? Theme.surface : Theme.background).opacity(0.92))
                    .shadow(color: colorScheme == .light ? Theme.ink.opacity(0.055) : .clear, radius: 14, y: 6)
            }
            .overlay {
                if colorScheme == .light {
                    RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border.opacity(0.7), lineWidth: 0.75)
                }
            }
        }
        .buttonStyle(PlannerPressStyle()).accessibilityIdentifier("weatherPlansLink")
        .accessibilityHint("Opens weather forecasts and weather-aware activity plans.")
    }

    private func overview(_ snapshot: DashboardSnapshot) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    statusLinks(snapshot)
                    priorityLink(snapshot)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        statusLinks(snapshot)
                        priorityLink(snapshot)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 20) { statusLinks(snapshot) }
                        priorityLink(snapshot)
                    }
                }
            }
        }
    }

    private func priorityLink(_ snapshot: DashboardSnapshot) -> some View {
        NavigationLink {
            DashboardItemsView(kind: .highPriority)
        } label: {
            Label("\(snapshot.highPriorityCount) high priority", systemImage: "flag").font(.footnote)
                .foregroundStyle(Theme.secondary).frame(minHeight: 44)
        }
        .accessibilityIdentifier("dashboardHighPriority")
    }

    @ViewBuilder private func statusLinks(_ snapshot: DashboardSnapshot) -> some View {
        NavigationLink {
            DashboardItemsView(kind: .overdue)
        } label: {
            Label("\(snapshot.overdue.count) overdue", systemImage: "exclamationmark.circle")
                .font(.body.weight(.semibold)).foregroundStyle(Theme.danger).frame(minHeight: 44)
        }
        .accessibilityIdentifier("dashboard.Overdue")
        NavigationLink {
            DashboardItemsView(kind: .today)
        } label: {
            Text("\(snapshot.today.count) due today").font(.body).foregroundStyle(Theme.ink).frame(minHeight: 44)
        }
        .accessibilityIdentifier("dashboard.Today")
    }

    private func focusItem(_ item: LifeItem, overdue: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                CategoryMark(category: item.category, size: 40)
                VStack(alignment: .leading, spacing: 7) {
                    Text(
                        "\(item.category.rawValue)\(overdue ? " · Needs attention" : item.priority == .high ? " · High priority" : "")"
                    )
                    .font(.footnote).foregroundStyle(overdue || item.priority == .high ? Theme.danger : Theme.secondary)
                    Text(item.title).font(.title2.weight(.semibold)).foregroundStyle(Theme.ink)
                        .accessibilityIdentifier("focusTitle").fixedSize(horizontal: false, vertical: true)
                    Text(
                        "Due \(item.dueDate.formatted(date: Calendar.current.isDateInToday(item.dueDate) ? .omitted : .abbreviated, time: .shortened))"
                    )
                    .font(.subheadline).foregroundStyle(Theme.secondary)
                    if let amount = item.amount {
                        Text(amount, format: .currency(code: item.currencyCode ?? "AUD")).font(.headline)
                            .foregroundStyle(item.category.color)
                    }
                }
                Spacer(minLength: 0)
                completeButton(item)
            }
            NavigationLink {
                LifeItemDetailView(item: item)
            } label: {
                HStack {
                    Text("Open \(item.category.rawValue.lowercased())")
                    Image(systemName: "arrow.right")
                }
            }
            .buttonStyle(EmeraldPrimaryStyle()).accessibilityIdentifier("nextAction")
        }
        .padding(.vertical, 8)
        .background {
            if colorScheme == .light {
                RoundedRectangle(cornerRadius: 22).fill(Theme.surface.opacity(0.96))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.border.opacity(0.7), lineWidth: 0.75)
                    )
                    .shadow(color: Theme.ink.opacity(0.055), radius: 16, y: 8).padding(.horizontal, -12)
                    .padding(.vertical, -8)
            }
        }
    }

    private func completeButton(_ item: LifeItem) -> some View {
        Button {
            do {
                try LifeItemStore(context: context).complete(id: item.id)
                completedFeedback += 1
                AccessibilityNotification.Announcement("\(item.title) marked complete.").post()
            } catch { self.error = error.localizedDescription }
        } label: {
            Image(systemName: "circle").font(.title2).foregroundStyle(Theme.secondary).frame(width: 44, height: 44)
        }
        .accessibilityLabel("Complete \(item.title)").buttonStyle(.plain)
        .accessibilityHint(
            item.recurrence == .none
                ? "Moves this item to Done and keeps its completion history."
                : "Keeps this completion in Done and creates the next future occurrence."
        )
    }

    @ViewBuilder private func section(_ title: String, items: [LifeItem], total: Int? = nil) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Divider().overlay(Theme.border)
                HubSectionHeading(
                    title: title,
                    count: total ?? items.count,
                    color: title == "Overdue" ? Theme.danger : Theme.accent
                )
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        HStack(spacing: 8) {
                            NavigationLink {
                                LifeItemDetailView(item: item)
                            } label: {
                                LifeItemRow(item: item, compact: true)
                            }
                            .buttonStyle(.plain)
                            completeButton(item)
                        }
                        .padding(.vertical, 5)
                        if item.id != items.last?.id { Divider().overlay(Theme.border) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func activityPlans(now: Date) -> some View {
        let plans =
            items.filter {
                !$0.isCompleted && $0.weatherReminder?.isEnabled == true && $0.weatherReminder!.activityDate >= now
                    && $0.weatherReminder!.activityDate < now.addingTimeInterval(WeatherPlanning.activityHorizon)
            }
            .sorted { $0.weatherReminder!.activityDate < $1.weatherReminder!.activityDate }
        let attention = plans.filter { item in
            guard let rule = item.weatherReminder else { return false }
            if case .attention = WeatherPlanning.advice(
                condition: rule.condition,
                threshold: rule.threshold,
                activityDate: rule.activityDate,
                location: rule.location,
                forecast: rule.location.flatMap { weather.forecasts[$0.id] },
                note: rule.message,
                now: now
            ) {
                return true
            }
            return false
        }
        if !plans.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if !attention.isEmpty {
                    Text("Weather may affect your plans").font(.headline)
                    ForEach(attention) { item in HubCard { WeatherPlanRow(item: item) } }
                }
                let others = plans.filter { item in !attention.contains(where: { $0.id == item.id }) }
                if !others.isEmpty {
                    DisclosureGroup("Other weather plans · \(others.count)", isExpanded: $showOtherPlans) {
                        ForEach(others) { item in HubCard { WeatherPlanRow(item: item) }.padding(.top, 8) }
                    }
                    .font(.subheadline)
                }
            }
        }
    }
}

// Group equal displayed minutes so overlapping points do not hide independently editable items.
struct TodayDeadlineArc: View {
    let groups: [DeadlineGroup]
    let selectedID: UUID?
    let select: (UUID) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        if dynamicTypeSize >= .xxxLarge && !groups.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(groups) { group in deadlineControl(group, expanded: true) }
            }
        } else {
            GeometryReader { proxy in
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 76))
                    path.addQuadCurve(
                        to: CGPoint(x: proxy.size.width, y: 76),
                        control: CGPoint(x: proxy.size.width / 2, y: -6)
                    )
                }
                .stroke(Theme.accent.opacity(0.45), lineWidth: 1.5).accessibilityHidden(true)
                ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                    let t = groups.count == 1 ? 0.5 : 0.14 + 0.72 * Double(index) / Double(groups.count - 1)
                    deadlineControl(group, expanded: false)
                        .position(x: proxy.size.width * t, y: 76 - 164 * t * (1 - t) + 28)
                }
            }
            .frame(height: 132)
        }
    }

    @ViewBuilder private func deadlineControl(_ group: DeadlineGroup, expanded: Bool) -> some View {
        if group.items.count > 1 {
            Menu {
                ForEach(group.items) { item in
                    Button {
                        select(item.id)
                    } label: {
                        Label(item.title, systemImage: item.category.symbol)
                    }
                    .accessibilityLabel(item.title).accessibilityIdentifier("deadlineChoice.\(item.id)")
                }
            } label: {
                pointLabel(group, expanded: expanded)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                "\(group.date.formatted(date: .omitted, time: .shortened)), \(group.items.count) items. Choose an item"
            )
            .accessibilityIdentifier("deadlineGroup.\(group.id)")
            .accessibilityAddTraits(isSelected(group) ? .isSelected : [])
            .accessibilityHint("Opens the items sharing this deadline. Choose one to show its details on Today.")
        } else if let item = group.items.first {
            Button {
                select(item.id)
            } label: {
                pointLabel(group, expanded: expanded)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.title), due \(group.date.formatted(date: .omitted, time: .shortened))")
            .accessibilityIdentifier("deadline.\(item.id)").accessibilityAddTraits(isSelected(group) ? .isSelected : [])
            .accessibilityHint("Shows this item's summary and completion action on Today.")
        }
    }

    private func isSelected(_ group: DeadlineGroup) -> Bool { group.items.contains { $0.id == selectedID } }

    @ViewBuilder private func pointLabel(_ group: DeadlineGroup, expanded: Bool) -> some View {
        if expanded {
            Label(
                "\(group.date.formatted(date: .omitted, time: .shortened)) · \(group.items.count > 1 ? "\(group.items.count) items" : group.items.first?.title ?? "")",
                systemImage: isSelected(group) ? "record.circle" : "circle"
            )
            .font(.body).fixedSize(horizontal: false, vertical: true).frame(minHeight: 44, alignment: .leading)
            .foregroundStyle(isSelected(group) ? Theme.accent : Theme.secondary)
        } else {
            VStack(spacing: 5) {
                Image(systemName: isSelected(group) ? "record.circle" : "circle.fill")
                    .font(.system(size: isSelected(group) ? 22 : 12)).frame(height: 24)
                Text(group.date.formatted(date: .omitted, time: .shortened)).font(.footnote.weight(.semibold))
                    .monospacedDigit()
                Text(group.items.count > 1 ? "\(group.items.count) items" : group.items.first?.category.rawValue ?? "")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
            .foregroundStyle(isSelected(group) ? Theme.accent : Theme.secondary).frame(width: 92, height: 84)
        }
    }
}

enum DashboardListKind: String { case overdue = "Overdue", today = "Today", highPriority = "High priority" }

struct DashboardItemsView: View {
    let kind: DashboardListKind

    @Query private var items: [LifeItem]
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let snapshot = DashboardSnapshot(items: items, now: timeline.date)
            let visible =
                kind == .overdue
                ? snapshot.overdue
                : kind == .today
                    ? snapshot.today : ItemQueries.ordered(items.filter { !$0.isCompleted && $0.priority == .high })
            List {
                if kind == .highPriority {
                    Text("All active high-priority items, including later deadlines.").font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if visible.isEmpty {
                    EmptyState(
                        title: "Nothing needs attention here",
                        symbol: "checkmark.circle",
                        message: "Your saved items are available in Life."
                    )
                }
                ForEach(visible) { item in
                    NavigationLink {
                        LifeItemDetailView(item: item)
                    } label: {
                        LifeItemRow(item: item)
                    }
                }
            }
        }
        .plannerListBackground().navigationTitle(kind.rawValue).navigationBarTitleDisplayMode(.inline)
    }
}
