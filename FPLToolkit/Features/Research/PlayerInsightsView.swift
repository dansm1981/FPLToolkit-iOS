import SwiftUI

/// The website's player insights (/insights): every player over the season, the last few gameweeks or
/// matches, or a range of gameweeks; filtered by position, club, price, ownership, minutes and
/// availability; with any of the website's columns, and its three charts. The server works it all
/// out. (The Shortlist's "All players" is the simpler `PlayerFinder`.)
struct PlayerInsightsView: View {
    enum Scope: Hashable { case everyone, squad, shortlist }

    @Environment(AppModel.self) private var appModel
    @State private var query = ExplorerQuery()
    @State private var scope = Scope.everyone
    /// The columns last chosen on this device, comma-separated.
    @AppStorage("insights.columns") private var storedColumns = ""
    @State private var table = ResearchTable<PlayerExplorer>()
    @State private var outcome: PlayerQuickActions.Outcome?
    @State private var showingFilters = false
    @State private var showingColumns = false

    /// What is asked for: the choices on screen, with your squad or shortlist and the kept columns.
    private var request: ExplorerQuery {
        var q = query
        q.columns = storedColumns.split(separator: ",").map(String.init)
        q.ids = switch scope {
        case .everyone: nil
        case .squad: Array(appModel.squadIds)
        case .shortlist: Array(appModel.shortlist.ids)
        }
        return q
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                PositionPicker(position: $query.position)
                controls
                PlayerQuickActionsNotice(outcome: outcome)
                ResearchTableView(table: table, caption: "Loading players…", retry: reload) { content($0) }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .refreshable { await table.refresh() }
        .searchable(text: $query.search, prompt: "Search players")
        .toolkitScreen()
        .navigationTitle("Player insights")
        .navigationBarTitleDisplayMode(.inline)
        .task { await appModel.mergeStarLists() }
        .task(id: request) {
            // A short pause while typing a search.
            if !query.search.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await load()
        }
        .sheet(isPresented: $showingFilters) {
            InsightsFiltersSheet(query: $query, scope: $scope, latest: loaded?.period.latest ?? 0,
                                 hasSquad: !appModel.squadIds.isEmpty)
        }
        .sheet(isPresented: $showingColumns) {
            if let loaded {
                FigureColumnsSheet(choices: choices(loaded), presets: loaded.presets.map { ($0.label, $0.columns) },
                                   maxColumns: loaded.maxColumns, initial: loaded.shown) {
                    storedColumns = $0.joined(separator: ",")
                }
            }
        }
    }

    private func reload() {
        // A column this device kept that the server no longer has would fail every time.
        if loaded == nil { storedColumns = "" }
        Task { await load() }
    }

    private func load() async { await table.load(appModel.playerToolsRepository.explorer(request)) }

    private var loaded: PlayerExplorer? { (table.current?.loaded ?? table.previous)?.value }

    private func choices(_ data: PlayerExplorer) -> [FigureChoice] {
        data.columns.map { FigureChoice(key: $0.key, label: $0.label, detail: $0.title, group: $0.group) }
    }

    // MARK: Controls

    private var controls: some View {
        FlowLayout(spacing: 8) {
            periodMenu
            Button { showingFilters = true } label: {
                FilterChipLabel(text: filterLabel, active: query.extraFilters > 0 || scope != .everyone, menu: true)
            }
            .accessibilityHint("Price, ownership, minutes, availability and whose players")
            if let loaded {
                FigureSortMenu(choices: choices(loaded), sort: query.sort,
                               ascending: query.ascending ?? (loaded.sort.dir == "asc")) { key in
                    query.sort = key
                    query.ascending = nil
                } onOrder: { query.ascending = $0 }
                Button { showingColumns = true } label: {
                    FilterChipLabel(text: "Figures", active: false, menu: true)
                }
                .accessibilityHint("Chooses the figures on each row")
                Menu {
                    Picker("Chart", selection: $query.chart) {
                        Text("No chart").tag(String?.none)
                        ForEach(loaded.charts) { Text($0.label).tag(String?.some($0.key)) }
                    }
                } label: {
                    FilterChipLabel(text: query.chart == nil ? "Chart" : loaded.charts.first { $0.key == query.chart }?.label ?? "Chart",
                                    active: query.chart != nil, menu: true)
                }
                .accessibilityLabel("Chart: \(loaded.charts.first { $0.key == query.chart }?.label ?? "none")")
            }
            clubMenu
            Button { query.per90.toggle() } label: {
                FilterChipLabel(text: "Per 90", active: query.per90, menu: false)
            }
            .accessibilityAddTraits(query.per90 ? .isSelected : [])
            .accessibilityHint("Shows counting figures per 90 minutes played")
        }
        .padding(.vertical, 2)
    }

    private var filterLabel: String {
        let count = query.extraFilters + (scope == .everyone ? 0 : 1)
        return count == 0 ? "Filters" : "Filters (\(count))"
    }

    private var periodMenu: some View {
        Menu {
            Picker("Period", selection: $query.period) {
                Text("Season").tag(ExplorerQuery.Period.season)
                if case .range(let from, let to) = query.period {
                    Text("GW\(from) to GW\(to)").tag(query.period)
                }
            }
            if let last = loaded?.period.lastChoices, loaded?.period.latest ?? 0 > 0 {
                Picker("Gameweeks", selection: $query.period) {
                    ForEach(last, id: \.self) { Text("Last \($0) gameweeks").tag(ExplorerQuery.Period.lastGameweeks($0)) }
                }
                Menu("Each club's last matches") {
                    Picker("Matches", selection: $query.period) {
                        ForEach(last, id: \.self) { Text("Last \($0) matches").tag(ExplorerQuery.Period.lastMatches($0)) }
                    }
                }
                Button("Choose gameweeks…") { showingFilters = true }
            }
        } label: {
            FilterChipLabel(text: periodLabel, active: query.period != .season, menu: true)
        }
        .accessibilityLabel("Period: \(periodLabel)")
    }

    private var periodLabel: String {
        switch query.period {
        case .season: "Season"
        case .lastGameweeks(let n): "Last \(n) GWs"
        case .lastMatches(let n): "Last \(n) matches"
        case .range(let from, let to): from == to ? "GW\(from)" : "GW\(from)–\(to)"
        }
    }

    private var clubMenu: some View {
        let clubs = (appModel.bootstrap?.value.clubs ?? []).sorted { $0.name < $1.name }
        return Menu {
            Picker("Club", selection: $query.club) {
                Text("All clubs").tag(Int?.none)
                ForEach(clubs) { Text($0.name).tag(Int?.some($0.id)) }
            }
        } label: {
            FilterChipLabel(text: query.club.flatMap { appModel.club($0)?.shortName } ?? "All clubs", active: query.club != nil, menu: true)
        }
        .accessibilityLabel("Club: \(query.club.flatMap { appModel.club($0)?.name } ?? "all clubs")")
    }

    // MARK: Players

    private func content(_ data: PlayerExplorer) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.md) {
            EliteNote(text: data.period.label)
            if let chart = data.chart { InsightsChartCard(chart: chart) }
            MarketList(title: "\(data.count) players", rows: data.rows,
                       empty: scope == .shortlist ? "Your shortlist is empty, or no one on it matches." : "No players match these filters.",
                       initial: 30) { row($0, data) }
            if data.count > data.rows.count {
                EliteNote(text: "Showing the first \(data.rows.count) of \(data.count). Narrow it with the filters or search.")
            }
            EliteNote(text: "\(PlayerQuickActions.footnote) \(data.per90Note)")
        }
    }

    private func row(_ row: PlayerExplorer.Row, _ data: PlayerExplorer) -> some View {
        func figure(_ key: String) -> FigurePlayerRow.Figure {
            .init(label: data.column(key)?.label ?? key, display: row.values[key]?.display ?? "—")
        }
        let player = data.player(row.playerId)
        return HStack(spacing: 0) {
            FigurePlayerRow(playerId: row.playerId, player: player, main: figure(data.sort.key),
                            others: data.shown.filter { $0 != data.sort.key }.map(figure))
            // One above the other: side by side they leave too little room for a name and its figure.
            VStack(spacing: 0) {
                PlayerQuickActions(playerId: row.playerId, name: player?.webName ?? "player", outcome: $outcome)
            }
        }
    }
}

/// The filters that aren't on the screen itself, and a range of gameweeks.
private struct InsightsFiltersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var query: ExplorerQuery
    @Binding var scope: PlayerInsightsView.Scope
    let latest: Int
    let hasSquad: Bool

    private static let prices = Array(stride(from: 4.0, through: 15.0, by: 0.5))
    private static let ownership: [Double] = [1, 2, 5, 10, 15, 20, 30, 50]
    private static let minutes = [90, 180, 270, 450, 900, 1350, 1800]

    var body: some View {
        NavigationStack {
            List {
                Section("Players") {
                    Picker("Show", selection: $scope) {
                        Text("Everyone").tag(PlayerInsightsView.Scope.everyone)
                        if hasSquad { Text("My squad").tag(PlayerInsightsView.Scope.squad) }
                        Text("Shortlist").tag(PlayerInsightsView.Scope.shortlist)
                    }
                    Toggle("Available only", isOn: $query.availableOnly)
                }
                .listRowBackground(ToolkitColor.surface)
                Section("Price and ownership") {
                    Picker("Lowest price", selection: $query.minPrice) {
                        Text("Any").tag(Double?.none)
                        ForEach(Self.prices, id: \.self) { Text(Format.price($0)).tag(Double?.some($0)) }
                    }
                    Picker("Highest price", selection: $query.maxPrice) {
                        Text("Any").tag(Double?.none)
                        ForEach(Self.prices, id: \.self) { Text(Format.price($0)).tag(Double?.some($0)) }
                    }
                    Picker("Owned by at most", selection: $query.maxOwnership) {
                        Text("Any").tag(Double?.none)
                        ForEach(Self.ownership, id: \.self) { Text("\(Int($0))%").tag(Double?.some($0)) }
                    }
                }
                .listRowBackground(ToolkitColor.surface)
                Section {
                    Picker("Played at least", selection: $query.minMinutes) {
                        Text("Any").tag(0)
                        ForEach(Self.minutes, id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                } footer: {
                    Text("Minutes in the chosen period.")
                }
                .listRowBackground(ToolkitColor.surface)
                if latest > 0 {
                    Section("Gameweeks") {
                        Toggle("Choose a range", isOn: Binding(get: { range != nil }, set: { query.period = $0 ? .range(max(1, latest - 4), latest) : .season }))
                        if let range {
                            Picker("From", selection: Binding(get: { range.0 }, set: { query.period = .range($0, max($0, range.1)) })) {
                                ForEach(1...latest, id: \.self) { Text("GW\($0)").tag($0) }
                            }
                            Picker("To", selection: Binding(get: { range.1 }, set: { query.period = .range(min($0, range.0), $0) })) {
                                ForEach(1...latest, id: \.self) { Text("GW\($0)").tag($0) }
                            }
                        }
                    }
                    .listRowBackground(ToolkitColor.surface)
                }
                Section("Fixtures") {
                    Picker("Look ahead", selection: $query.fdrHorizon) {
                        ForEach(PlayerFinder.horizons, id: \.self) { Text($0 == 1 ? "Next gameweek" : "Next \($0) gameweeks").tag($0) }
                    }
                }
                .listRowBackground(ToolkitColor.surface)
                Section {
                    Button("Clear filters", role: .destructive) {
                        scope = .everyone
                        query.minPrice = nil
                        query.maxPrice = nil
                        query.maxOwnership = nil
                        query.minMinutes = 0
                        query.availableOnly = false
                    }
                    .disabled(query.extraFilters == 0 && scope == .everyone)
                }
                .listRowBackground(ToolkitColor.surface)
            }
            .scrollContentBackground(.hidden)
            .toolkitScreen()
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var range: (Int, Int)? {
        if case .range(let from, let to) = query.period { return (from, to) }
        return nil
    }
}
