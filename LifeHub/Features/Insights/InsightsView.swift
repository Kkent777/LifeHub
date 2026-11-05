import SwiftUI
import SwiftData

struct InsightsView: View {
    @Query private var items: [LifeItem]
    @State private var selectedPeriod: InsightPeriod = .thisWeek
    @State private var selectedCategory: LifeCategory?
    @State private var periodOffset = 0
    @State private var selectedDate: Date?
    // A status filter applies only to the drilldown, with its scope visibly named.
    @State private var selectedStatus: CompletionStatus?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let summary = InsightsSnapshot(
                items: items,
                now: timeline.date,
                period: selectedPeriod,
                category: selectedCategory,
                periodOffset: periodOffset
            )
            let day = summary.selectedDay(for: selectedDate)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    controls(summary: summary, now: timeline.date)
                    HubCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Completions over time").font(.headline).accessibilityAddTraits(.isHeader)
                            Text("Date × category · number completed").font(.footnote).foregroundStyle(.secondary)
                            Text("\(summary.totalCompleted) completed").font(.title2.bold())
                                .accessibilityIdentifier("insightsTotal")
                            Text(
                                periodOffset == 0
                                    ? selectedPeriod.rawValue : "Earlier \(selectedPeriod.dayCount)-day period"
                            )
                            .font(.subheadline).foregroundStyle(.secondary)
                            if let first = summary.days.first, let last = summary.days.last {
                                Text(
                                    "\(first.date.formatted(.dateTime.month(.abbreviated).day())) – \(last.date.formatted(.dateTime.month(.abbreviated).day().year()))"
                                )
                                .font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("insightsDates")
                            }
                            InsightCategoryLegend()
                            // Recreate viewport state when the scope changes so a previous range cannot leave the chart off-screen.
                            InteractiveCompletionChart(summary: summary, selectedDate: $selectedDate)
                                .id("\(selectedPeriod.id)-\(periodOffset)-\(selectedCategory?.id ?? "all")")
                            Text(
                                "Tap the chart to select a date. Scroll sideways to explore longer ranges, or use Choose day."
                            )
                            .font(.footnote).foregroundStyle(.secondary)
                            if summary.totalCompleted == 0 {
                                Text("No completions recorded for this selection.").font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    HubCard(tint: LifeCategory.routine.color) { InsightSummaryView(summary: summary) }
                    // Deadline analysis uses the complete period; day/status selection narrows records below.
                    HubCard { TimelinessChartView(summary: summary, selectedStatus: $selectedStatus) }
                    if !summary.observations.isEmpty {
                        HubCard {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("What the records show").font(.headline).accessibilityAddTraits(.isHeader)
                                ForEach(summary.observations) { observation in
                                    Button {
                                        selectedCategory = observation.category
                                        selectedDate = nil
                                        selectedStatus = observation.status
                                    } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(observation.text).foregroundStyle(.primary)
                                            Label("Review matching records", systemImage: "arrow.right")
                                                .font(.subheadline)
                                        }
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                                Text(
                                    "Review the history, then adjust reminders for upcoming items in Life. These counts do not explain why an item was late."
                                )
                                .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    HubCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Menu {
                                Button("All completion statuses") { selectedStatus = nil }
                                ForEach(CompletionStatus.allCases) { status in
                                    Button(status.rawValue) { selectedStatus = status }
                                }
                            } label: {
                                Label(
                                    selectedStatus?.rawValue ?? "All completion statuses",
                                    systemImage: "line.3.horizontal.decrease"
                                )
                                .frame(minHeight: 44)
                            }
                            .accessibilityIdentifier("insightsStatus")
                            .accessibilityHint(
                                "Chooses which completion statuses appear in the records below. Charts keep the whole selected period."
                            )
                            CompletionHistoryView(
                                records: summary.records(on: selectedDate, status: selectedStatus),
                                selectedDate: day,
                                items: items
                            )
                        }
                    }
                    HubCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Current responsibilities").font(.headline).accessibilityAddTraits(.isHeader)
                            LabeledContent("Active", value: "\(summary.active)")
                            LabeledContent("Overdue", value: "\(summary.overdue)")
                            NavigationLink {
                                DashboardItemsView(kind: .overdue)
                            } label: {
                                Label("Review overdue items", systemImage: "arrow.right.circle").frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("insightsReviewOverdue")
                            Text("Current counts, independent of the selected period and category.").font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(
                        "A completed routine counts once; its next occurrence stays active. Deleting a record removes it from these insights. Older records without a saved deadline are labelled unknown."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .emeraldBackground()
            .onChange(of: summary.periodStart) { _, _ in
                // Rolling windows advance at midnight; clear a date that has left the range.
                if selectedDate != nil && summary.selectedDay(for: selectedDate) == nil { selectedDate = nil }
            }
        }
        .navigationTitle("Insights").navigationBarTitleDisplayMode(.inline)
        // Clear a stale selected date whenever the dataset scope changes.
        .onChange(of: selectedPeriod) { _, _ in
            periodOffset = 0
            selectedDate = nil
        }
        .onChange(of: selectedCategory) { _, _ in selectedDate = nil }
        .onChange(of: periodOffset) { _, _ in selectedDate = nil }
    }

    private func controls(summary: InsightsSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    rangeControl
                    categoryControl
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) {
                    rangeControl
                    categoryControl
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    historyControls
                    dayControl(summary: summary, now: now)
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { historyControls }.fixedSize(horizontal: true, vertical: false)
                        VStack(alignment: .leading, spacing: 8) { historyControls }
                    }
                    dayControl(summary: summary, now: now)
                }
            }
            if selectedDate != nil {
                Button("Show all days") { selectedDate = nil }.accessibilityIdentifier("insightsClearDay")
            }
        }
        .buttonStyle(PlannerCapsuleStyle()).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var rangeControl: some View {
        Menu {
            ForEach(InsightPeriod.allCases) { period in Button(period.rawValue) { selectedPeriod = period } }
        } label: {
            Label(selectedPeriod.rawValue, systemImage: "calendar").fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("insightsRange")
        .accessibilityHint("Changes the period used by the charts, summaries and completion records.")
    }

    private var categoryControl: some View {
        Menu {
            Button("All categories") { selectedCategory = nil }
            ForEach(LifeCategory.allCases) { category in Button(category.rawValue) { selectedCategory = category } }
        } label: {
            Label(selectedCategory?.rawValue ?? "All categories", systemImage: "line.3.horizontal.decrease")
                .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityIdentifier("insightsCategory")
        .accessibilityHint("Filters the charts, summaries and completion records by category.")
    }

    @ViewBuilder private var historyControls: some View {
        Button {
            periodOffset -= 1
        } label: {
            Label("Earlier", systemImage: "chevron.left").fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
        }
        .disabled(periodOffset <= -120).accessibilityIdentifier("insightsEarlier")
        Button {
            periodOffset += 1
        } label: {
            Label("Later", systemImage: "chevron.right").fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
        }
        .disabled(periodOffset >= 0).accessibilityIdentifier("insightsLater")
    }

    private func dayControl(summary: InsightsSnapshot, now: Date) -> some View {
        Menu {
            Button("All days") { selectedDate = nil }
            if let today = summary.selectedDay(for: now) {
                Button("Today") { selectedDate = today }.accessibilityIdentifier("insightsChooseToday")
            }
            ForEach(summary.days.reversed()) { day in
                Button("\(day.date.formatted(date: .abbreviated, time: .omitted)) · \(day.count) completed") {
                    selectedDate = day.date
                }
            }
        } label: {
            Label(
                summary.selectedDay(for: selectedDate)?.formatted(date: .abbreviated, time: .omitted) ?? "Choose day",
                systemImage: "hand.tap"
            )
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityIdentifier("insightsDay")
        .accessibilityHint("Chooses a date and its completion count, then filters the records below to that day.")
    }

}
