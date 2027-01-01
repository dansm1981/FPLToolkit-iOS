import SwiftUI

/// The website's player screener (/players/screener): ready-made screens, or your own thresholds on
/// any figure. The server runs the screen and words it.
struct PlayerScreenerView: View {
    @Environment(AppModel.self) private var appModel
    let entryId: Int?
    /// Nil: the server's default screen.
    @State private var query: ScreenerQuery?
    @State private var table = ResearchTable<PlayerScreener>()
    @State private var addingFilter = false
    @State private var showingColumns = false
    @State private var outcome: PlayerQuickActions.Outcome?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                if let loaded { controls(loaded) }
                PlayerQuickActionsNotice(outcome: outcome)
                ResearchTableView(table: table, caption: "Screening players…", retry: reload) { content($0) }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .refreshable { await table.refresh() }
        .toolkitScreen()
        .navigationTitle("Player screener")
        .navigationBarTitleDisplayMode(.inline)
        .task { await appModel.mergeStarLists() }
        .task(id: query) { await load() }
        .sheet(isPresented: $addingFilter) {
            if let loaded {
                ScreenerFilterSheet(metrics: loaded.metrics.filter(\.numeric)) { key, op, value in
                    setFilters(loaded.query.filters.filter { !($0.key == key && $0.op == op) }.map { ($0.key, $0.op, $0.value) }
                               + [(key, op, value)])
                }
            }
        }
        .sheet(isPresented: $showingColumns) {
            if let loaded {
                FigureColumnsSheet(choices: choices(loaded), maxColumns: loaded.maxColumns, initial: loaded.query.cols) { columns in
                    change { $0.columns = columns }
                }
            }
        }
    }

    private func reload() {
        if loaded == nil { query = nil }
        Task { await load() }
    }

    private func load() async { await table.load(appModel.playerToolsRepository.screener(query)) }

    private var loaded: PlayerScreener? { (table.current?.loaded ?? table.previous)?.value }

    private func choices(_ data: PlayerScreener) -> [FigureChoice] {
        data.metrics.map { FigureChoice(key: $0.key, label: $0.label, group: $0.section) }
    }

    /// Changes the screen from the one on show.
    private func change(_ edit: (inout ScreenerQuery) -> Void) {
        guard var next = query ?? loaded.map({ ScreenerQuery($0.query) }) else { return }
        edit(&next)
        query = next
    }

    private func setFilters(_ filters: [(key: String, op: String, value: Double)]) {
        change { $0.filters = ScreenerQuery.text(filters) }
    }

    // MARK: The screen

    private func controls(_ data: PlayerScreener) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            PositionPicker(position: Binding(get: { query.map(\.position) ?? data.query.position },
                                             set: { new in change { $0.position = new } }))
            FlowLayout(spacing: 8) {
                Menu {
                    ForEach(data.presets) { preset in
                        Button { query = ScreenerQuery(preset) } label: {
                            Text(preset.label)
                            Text(preset.detail)
                            if preset.active { Image(systemName: "checkmark") }
                        }
                    }
                } label: {
                    FilterChipLabel(text: data.presets.first(where: \.active)?.label ?? "Ready-made screens",
                                    active: data.presets.contains(where: \.active), menu: true)
                }
                .accessibilityLabel("Ready-made screens: \(data.presets.first(where: \.active)?.label ?? "none chosen")")
                FigureSortMenu(choices: choices(data), sort: query?.sort ?? data.query.sort,
                               ascending: query?.ascending ?? (data.query.dir == "asc")) { key in
                    change {
                        $0.sort = key
                        $0.ascending = data.metric(key)?.lowFirst ?? false
                    }
                } onOrder: { ascending in
                    change { $0.ascending = ascending }
                }
                Button { showingColumns = true } label: {
                    FilterChipLabel(text: "Figures", active: false, menu: true)
                }
                .accessibilityHint("Chooses the figures on each row")
            }
            SectionLabel(text: "Filters")
            FlowLayout(spacing: 8) {
                ForEach(data.query.filters) { filter in
                    Button {
                        setFilters(data.query.filters.filter { $0.id != filter.id }.map { ($0.key, $0.op, $0.value) })
                    } label: {
                        HStack(spacing: 6) {
                            Text(filter.label)
                            Image(systemName: "xmark").font(.caption2.weight(.bold)).accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(ToolkitColor.onAccent)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(ToolkitColor.accent, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove filter: \(filter.label)")
                }
                Button { addingFilter = true } label: {
                    Label("Add filter", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ToolkitColor.link)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(data.query.filters.count >= data.maxFilters)
                .accessibilityHint("Up to \(data.maxFilters) filters")
            }
        }
    }

    private func content(_ data: PlayerScreener) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(data.headline)
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                Text(data.countText)
                    .font(.subheadline)
                    .foregroundStyle(ToolkitColor.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if data.rows.count > 1 {
                let ids = data.rows.prefix(PlayerCompareView.maxPlayers).map(\.playerId)
                NavigationLink {
                    PlayerCompareView(entryId: entryId, starting: ids)
                } label: {
                    Label("Compare the top \(ids.count)", systemImage: "rectangle.split.3x1")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ToolkitColor.link)
                        .frame(minHeight: 44)
                }
            }
            MarketList(title: "Players", rows: data.rows, empty: "No one passes. Remove a filter or lower a figure.",
                       initial: 30) { row($0, data) }
            if data.count > data.rows.count {
                EliteNote(text: "Showing the first \(data.rows.count). Add a filter to narrow it.")
            }
            ForEach(data.notes, id: \.self) { EliteNote(text: $0) }
            EliteNote(text: PlayerQuickActions.footnote)
        }
    }

    private func row(_ row: PlayerScreener.Row, _ data: PlayerScreener) -> some View {
        func figure(_ key: String) -> FigurePlayerRow.Figure {
            .init(label: data.metric(key)?.label ?? key, display: row.values[key] ?? "—")
        }
        let player = data.player(row.playerId)
        return HStack(spacing: 0) {
            // The price is already beside the club.
            FigurePlayerRow(playerId: row.playerId, player: player, main: figure(data.query.sort),
                            others: data.query.cols.filter { $0 != data.query.sort && $0 != "price" }.map(figure))
            // One above the other: side by side they leave too little room for a name and its figure.
            VStack(spacing: 0) {
                PlayerQuickActions(playerId: row.playerId, name: player?.webName ?? "player", outcome: $outcome)
            }
        }
    }
}

/// One threshold: a figure, at least or at most, and a number.
private struct ScreenerFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    let metrics: [PlayerScreener.Metric]
    let onAdd: (String, String, Double) -> Void
    @State private var key = ""
    @State private var op = "ge"
    @State private var text = ""

    private var metric: PlayerScreener.Metric? { metrics.first { $0.key == key } }
    private var value: Double? { Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Figure", selection: $key) {
                        ForEach(FigureChoice.grouped(metrics.map { FigureChoice(key: $0.key, label: $0.label, group: $0.section) }),
                                id: \.group) { group in
                            Section(group.group) {
                                ForEach(group.choices) { Text($0.label).tag($0.key) }
                            }
                        }
                    }
                    .pickerStyle(.navigationLink)
                    Picker("Must be", selection: $op) {
                        Text("At least").tag("ge")
                        Text("At most").tag("le")
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        TextField("Number", text: $text)
                            .keyboardType(.numbersAndPunctuation)
                            .accessibilityLabel("Number\(unit.map { ", in \($0)" } ?? "")")
                        if let unit { Text(unit).foregroundStyle(ToolkitColor.secondaryText).accessibilityHidden(true) }
                    }
                }
                .listRowBackground(ToolkitColor.surface)
            }
            .scrollContentBackground(.hidden)
            .toolkitScreen()
            .navigationTitle("Add filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if let value { onAdd(key, op, value) }
                        dismiss()
                    }
                    .disabled(value == nil || metric == nil)
                }
            }
        }
        .onAppear { if key.isEmpty { key = metrics.first { $0.key == "minutes" }?.key ?? metrics.first?.key ?? "" } }
    }

    private var unit: String? { metric?.unit.map { $0 == "m" ? "£m" : $0 } }
}
