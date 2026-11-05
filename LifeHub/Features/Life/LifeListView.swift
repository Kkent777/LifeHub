import SwiftUI
import SwiftData

struct LifeListView: View {
    @Environment(\.modelContext) private var context
    @Query private var items: [LifeItem]
    @State private var search = ""
    @FocusState private var finding: Bool
    @State private var filter: LifeFilter = .all
    @State private var sort: LifeSort = .dueDate
    // Keep category and identity in one route so the first sheet presentation cannot use stale draft state.
    private struct AddRoute: Identifiable {
        let id = UUID()
        let category: LifeCategory?
    }

    @State private var addRoute: AddRoute?
    @State private var savedID: UUID?
    @State private var editing: LifeItem?
    @State private var editSession = UUID()
    @State private var deleting: LifeItem?
    @State private var error: String?
    @State private var completedFeedback = 0
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let visible = ItemQueries.filtered(items, search: search, filter: filter, sort: sort)
            List {
                Section {
                    PlannerHeading(title: "All responsibilities", subtitle: "Find, filter and keep things moving.")
                }
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
                            .accessibilityHidden(true)
                        TextField(
                            "Find titles and notes",
                            text: $search,
                            prompt: Text("Find items").foregroundStyle(Theme.secondary)
                        )
                        .focused($finding).submitLabel(.search).accessibilityLabel("Find titles and notes")
                        .accessibilityIdentifier("lifeSearch")
                        .accessibilityHint("Filters items by title or note as you type.")
                        if !search.isEmpty {
                            Button {
                                search = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                        }
                    }
                    .frame(minHeight: 44).foregroundStyle(Theme.ink)
                }
                .listRowBackground(Theme.surface)
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterButton(.all)
                            filterButton(.done)
                            ForEach(LifeFilter.allCases.filter { $0 != .all && $0 != .done }, id: \.self) {
                                filterButton($0)
                            }
                        }
                    }
                    .accessibilityIdentifier("lifeFilters")
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
                }
                Section {
                    NavigationLink {
                        InsightsView()
                    } label: {
                        HStack(spacing: 12) {
                            CategoryMark(category: .routine, size: 36, symbol: "chart.bar.xaxis")
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Insights").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                                Text("Look back at your progress").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityIdentifier("insightsLink")
                }
                .listRowBackground(Theme.surface)
                if visible.isEmpty {
                    EmptyState(
                        title: search.isEmpty ? "Nothing here yet" : "No matching items",
                        symbol: "tray",
                        message: search.isEmpty
                            ? "Tap Add to create an item, or try another filter." : "Try another title or note."
                    )
                } else if filter == .done {
                    Section("Completed · \(visible.count)") { ForEach(visible) { row($0) } }
                } else {
                    ForEach(DateGroup.allCases, id: \.self) { group in
                        let grouped = visible.filter { ItemQueries.group($0, now: timeline.date) == group }
                        if !grouped.isEmpty {
                            Section("\(group.rawValue) · \(grouped.count)") { ForEach(grouped) { row($0) } }
                        }
                    }
                }
            }
        }
        .navigationTitle("Life")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort within groups", selection: $sort) {
                        ForEach(LifeSort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down").accessibilityLabel("Sort items")
                }
                AddItemButton {
                    let category: LifeCategory?
                    if case .category(let value) = filter { category = value } else { category = nil }
                    addRoute = AddRoute(category: category)
                }
            }
        }
        // The native keyboard toolbar creates an infinite-width frame while measuring its accessory.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if finding {
                HStack {
                    Spacer()
                    if #available(iOS 26.0, *) {
                        dismissSearchButton.glassEffect(.regular.interactive(), in: .capsule)
                    } else {
                        dismissSearchButton.background(.regularMaterial, in: Capsule())
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .sheet(item: $addRoute) { route in
            if let category = route.category {
                NavigationStack {
                    LifeItemFormView(
                        category: category,
                        onCancel: { addRoute = nil },
                        onSave: {
                            savedID = $0
                            addRoute = nil
                        }
                    )
                }
                .id(route.id)
            } else {
                QuickAddView { savedID = $0 }.id(route.id)
            }
        }
        .plannerListBackground().sensoryFeedback(.success, trigger: completedFeedback)
        .sheet(item: $editing) { item in
            NavigationStack {
                LifeItemFormView(item: item, onCancel: { editing = nil }, onSave: { _ in editing = nil })
                    .id(editSession)
            }
        }
        .navigationDestination(
            isPresented: Binding(get: { savedID != nil && addRoute == nil }, set: { if !$0 { savedID = nil } })
        ) { if let item = items.first(where: { $0.id == savedID }) { LifeItemDetailView(item: item) } }
        .confirmationDialog(
            "Delete this item?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let item = deleting { perform { try LifeItemStore(context: context).delete(id: item.id) } }
                deleting = nil
            }
        }
        .alert("Couldn’t update item", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private var dismissSearchButton: some View {
        Button {
            finding = false
        } label: {
            Text("Done").font(.body).foregroundStyle(Theme.accent).padding(.horizontal, 16).frame(minHeight: 48)
        }
        .buttonStyle(.plain)
    }

    private func filterButton(_ value: LifeFilter) -> some View {
        Button {
            filter = value
        } label: {
            HStack(spacing: 6) {
                if case .category(let category) = value { Image(systemName: category.symbol).accessibilityHidden(true) }
                if value == .done { Image(systemName: "checkmark.circle").accessibilityHidden(true) }
                Text(value.title)
            }
        }
        .buttonStyle(PlannerCapsuleStyle(selected: filter == value)).accessibilityIdentifier("filter.\(value.title)")
        .accessibilityAddTraits(filter == value ? .isSelected : [])
    }

    private func row(_ item: LifeItem) -> some View {
        NavigationLink {
            LifeItemDetailView(item: item)
        } label: {
            LifeItemRow(item: item)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Delete", role: .destructive) { deleting = item }
            Button("Edit") {
                editSession = UUID()
                editing = item
            }
            .tint(Theme.accent)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if !item.isCompleted {
                Button("Complete") {
                    perform {
                        try LifeItemStore(context: context).complete(id: item.id)
                        completedFeedback += 1
                    }
                }
                .tint(LifeCategory.routine.color)
            }
        }
        .listRowBackground(Theme.surface)
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
}
