import SwiftUI

/// Free Hit teams (the website's /projections): three squads for the next gameweek within a budget,
/// and the players who start in all of them. The server picks them.
struct FreeHitView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Nil: the server's default, £100.0m.
    @State private var budget: Double?
    @State private var shown = 0
    @State private var table = ResearchTable<FreeHitTeams>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                if let loaded { budgetMenu(loaded) }
                ResearchTableView(table: table, caption: "Building the teams…", retry: reload) { content($0) }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .refreshable { await table.refresh() }
        .toolkitScreen()
        .navigationTitle("Free Hit teams")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: budget) { await load() }
    }

    private func reload() { Task { await load() } }
    private func load() async { await table.load(appModel.playerToolsRepository.freeHit(budget: budget)) }
    private var loaded: FreeHitTeams? { (table.current?.loaded ?? table.previous)?.value }

    private func budgetMenu(_ data: FreeHitTeams) -> some View {
        let current = budget ?? data.budget
        return Menu {
            Picker("Budget", selection: Binding(get: { current }, set: { budget = $0 })) {
                ForEach(data.budgets, id: \.self) { Text(Format.price($0)).tag($0) }
            }
        } label: {
            FilterChipLabel(text: "Budget \(Format.price(current))", active: false, menu: true)
        }
        .accessibilityLabel("Budget: \(Format.price(current))")
        .accessibilityHint("Your squad's value plus your bank")
    }

    @ViewBuilder private func content(_ data: FreeHitTeams) -> some View {
        if let message = data.message {
            RivalNote(text: message)
        } else {
            let team = data.teams[min(shown, data.teams.count - 1)]
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                if data.teams.count > 1 {
                    Picker("Team", selection: $shown) {
                        ForEach(Array(data.teams.enumerated()), id: \.offset) { Text($1.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                MarketFigures(items: [
                    ResearchFigure(label: "Points", value: Self.number(team.points), hint: team.pointsNote),
                    ResearchFigure(label: "Formation", value: team.formation),
                    ResearchFigure(label: "Cost", value: Format.price(team.cost)),
                    ResearchFigure(label: "In the bank", value: Format.price(team.bank)),
                ])
                if typeSize.isAccessibilitySize {
                    list("Starting eleven", team.starters, data)
                    list("Bench", team.bench, data)
                } else {
                    SquadPitch(rows: [Position.gk, .def, .mid, .fwd].map { position in
                        team.starters.filter { data.player($0.playerId)?.position == position }.map { tile($0, data) }
                    }.filter { !$0.isEmpty }) { appModel.router.openPlayer($0.playerId) }
                    BenchStrip(tiles: team.bench.map { tile($0, data) }) { appModel.router.openPlayer($0.playerId) }
                }
                let only = team.starters.filter { $0.onlyHere == true }
                if !only.isEmpty { list("Only in \(team.label.lowercased())", only, data) }
                if !data.locks.isEmpty { list("Locks: in every team", data.locks, data) }
                EliteNote(text: data.intro)
                EliteNote(text: data.note)
            }
        }
    }

    private static func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

    private func tile(_ row: FreeHitTeams.Row, _ data: FreeHitTeams) -> PitchTileModel {
        let player = data.player(row.playerId)
        let club = appModel.club(player?.clubId)
        let role = row.captain == true ? "C" : row.vice == true ? "V" : nil
        let status: PitchTileModel.Status = switch player?.availability.level {
        case .out?: .out
        case .doubt?: .doubtful
        default: .available
        }
        let spoken = [player?.webName ?? "Player", role == "C" ? "captain" : role == "V" ? "vice-captain" : nil,
                      club?.name, "\(Self.number(row.points)) projected points", Format.price(row.price),
                      row.lock == true ? "in every team" : nil].compactMap { $0 }.joined(separator: ", ")
        return PitchTileModel(playerId: row.playerId, name: player?.webName ?? "Player", colors: club?.colors,
                              clubId: player?.clubId, isGoalkeeper: player?.position == .gk, photo: player?.photo,
                              role: role, status: status, metric: .text("\(Self.number(row.points)) pts"),
                              accessibilityLabel: spoken)
    }

    private func list(_ title: String, _ rows: [FreeHitTeams.Row], _ data: FreeHitTeams) -> some View {
        MarketList(title: title, rows: rows, initial: 11) { row in
            MarketPlayerRow(
                playerId: row.playerId, player: data.player(row.playerId), details: [Format.price(row.price)],
                chips: row.captain == true ? [RowChip(text: "Captain", tone: .accent)]
                    : row.vice == true ? [RowChip(text: "Vice-captain", tone: .accent)] : [],
                trailing: Self.number(row.points))
        }
    }
}
