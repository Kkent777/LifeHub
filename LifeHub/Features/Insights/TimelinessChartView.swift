import SwiftUI
import Charts

struct TimelinessChartView: View {
    let summary: InsightsSnapshot

    @Binding var selectedStatus: CompletionStatus?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Finished before the deadline").font(.headline).accessibilityIdentifier("timelinessHeading")
                .accessibilityAddTraits(.isHeader)
            Text("Category × completion status · number completed").font(.footnote).foregroundStyle(.secondary)
            if summary.categoryTimeliness.count > 1 && summary.timeliness.total > 0 {
                Chart {
                    ForEach(summary.categoryTimeliness) { entry in
                        ForEach(CompletionStatus.allCases) { status in
                            BarMark(
                                x: .value("Completions", entry.counts.count(status)),
                                y: .value("Category", entry.category.rawValue)
                            )
                            .foregroundStyle(by: .value("Status", status.rawValue))
                            .accessibilityLabel("\(entry.category.rawValue), \(status.rawValue)")
                            .accessibilityValue("\(entry.counts.count(status)) completions")
                        }
                    }
                }
                .chartForegroundStyleScale(
                    domain: CompletionStatus.allCases.map(\.rawValue),
                    range: CompletionStatus.allCases.map(\.color)
                )
                .chartLegend(.hidden).chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                // Bound dense axis text while preserving full-size category summaries as the text alternative.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(height: 170)
                .accessibilityIdentifier("timelinessChart")
            }
            ForEach(CompletionStatus.allCases) { status in
                Button {
                    selectedStatus = selectedStatus == status ? nil : status
                } label: {
                    Group {
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(status.rawValue).foregroundStyle(status.color)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack {
                                    Image(systemName: status.symbol).foregroundStyle(status.color)
                                        .accessibilityHidden(true)
                                    Text("\(summary.timeliness.count(status))").monospacedDigit()
                                    Spacer(minLength: 8)
                                    if selectedStatus == status {
                                        Image(systemName: "checkmark").accessibilityHidden(true)
                                    }
                                }
                            }
                        } else {
                            HStack(alignment: .firstTextBaseline) {
                                Label(status.rawValue, systemImage: status.symbol).foregroundStyle(status.color)
                                Spacer(minLength: 8)
                                Text("\(summary.timeliness.count(status))")
                                if selectedStatus == status { Image(systemName: "checkmark").accessibilityHidden(true) }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("statusFilter.\(status.id)")
                .accessibilityElement(children: .ignore).accessibilityLabel(status.rawValue)
                .accessibilityValue("\(summary.timeliness.count(status)) completions")
                .accessibilityAddTraits(selectedStatus == status ? [.isSelected] : [])
                .accessibilityHint(
                    selectedStatus == status
                        ? "Removes the status filter from the records below. Charts keep the whole selected period."
                        : "Filters the records below by this status. Charts keep the whole selected period."
                )
            }
            Text("Status buttons filter the records below; the charts always show the whole selected period.")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(summary.categoryTimeliness.filter { $0.counts.total > 0 }) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Label(entry.category.rawValue, systemImage: entry.category.symbol)
                        .font(.subheadline.weight(.semibold))
                    Text("\(entry.counts.onTime)/\(entry.counts.known) on time · \(entry.counts.unknown) unknown")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            if summary.timeliness.known < 5 {
                Text("Small sample. Review individual records before drawing conclusions.").font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text(
                "On time means marked complete at or before the saved deadline. Unknown deadlines are excluded from the rate; unfinished overdue items are not part of it."
            )
            .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

private extension CompletionStatus {
    var color: Color {
        switch self {
        case .onTime: LifeCategory.routine.color
        case .late: Theme.warning
        case .unknown: .secondary
        }
    }
}
