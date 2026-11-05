import SwiftUI
import Charts

struct InteractiveCompletionChart: View {
    let summary: InsightsSnapshot
    @Binding var selectedDate: Date?
    @State private var scrollPosition: Date

    init(summary: InsightsSnapshot, selectedDate: Binding<Date?>) {
        self.summary = summary
        _selectedDate = selectedDate
        let latest = Calendar.current.date(byAdding: .day, value: -7, to: summary.periodEnd) ?? summary.periodStart
        _scrollPosition = State(initialValue: max(summary.periodStart, latest))
    }

    // Calendar-based visible width keeps the seven-day viewport coherent at DST changes.
    private var viewportStart: Date {
        Calendar.current.date(byAdding: .day, value: -7, to: summary.periodEnd) ?? summary.periodStart
    }

    var body: some View {
        chart.chartXScale(domain: summary.periodStart...summary.periodEnd)
            .chartYScale(domain: 0...max(1, summary.days.map(\.count).max() ?? 1))
            .chartForegroundStyleScale(
                domain: LifeCategory.allCases.map(\.rawValue),
                range: LifeCategory.allCases.map(\.color)
            )
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            // Tap selects persistently; horizontal drag remains reserved for scrolling.
            .chartXSelection(value: $selectedDate)
            .chartGesture { proxy in SpatialTapGesture().onEnded { value in proxy.selectXValue(at: value.location.x) } }
            .chartScrollableAxes(.horizontal)
            .chartXVisibleDomain(
                length: min(
                    summary.periodEnd.timeIntervalSince(summary.periodStart),
                    summary.periodEnd.timeIntervalSince(viewportStart)
                )
            )
            .chartScrollPosition(x: $scrollPosition)
            .onChange(of: selectedDate) { _, date in
                if let date { scrollPosition = summary.viewportStart(revealing: date, currentStart: scrollPosition) }
            }
            // Bound dense axis text; full-size menus, legends and records provide the accessible alternative.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(height: 190).accessibilityElement(children: .contain)
            .accessibilityLabel("Daily completed items")
            .accessibilityValue(
                "\(summary.totalCompleted) completed items in this period. Visible from \(scrollPosition.formatted(date: .abbreviated, time: .omitted))."
            )
            .accessibilityHint(
                "Explore individual bars, or use Choose day and the completion records for a text alternative."
            )
            .accessibilityIdentifier("completionChart")
    }

    private var chart: some View {
        Chart {
            ForEach(summary.dailyCategories) { day in
                BarMark(x: .value("Date", day.date, unit: .day), y: .value("Completed", day.count))
                    .foregroundStyle(by: .value("Category", day.category.rawValue))
                    .accessibilityLabel(
                        "\(day.date.formatted(date: .abbreviated, time: .omitted)), \(day.category.rawValue)"
                    )
                    .accessibilityValue("\(day.count) completed")
            }
            if let date = summary.selectedDay(for: selectedDate),
                let day = summary.days.first(where: { $0.date == date })
            {
                RuleMark(x: .value("Selected date", date, unit: .day)).foregroundStyle(.secondary)
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text("\(date.formatted(.dateTime.month(.abbreviated).day())) · \(day.count)").font(.footnote)
                            .padding(6).background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
                    }
            }
        }
    }
}
