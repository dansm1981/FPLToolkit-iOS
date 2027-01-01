import SwiftUI

/// The website's Elite 100 teams (/elite/managers): every team in the cohort with its gameweek, and
/// what they bought and sold most. Teams go by their FPL team name, never the manager's.
struct EliteTeamsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var table = ResearchTable<EliteTeams>()
    @State private var search = ""

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: ToolkitSpace.md) {
                ResearchTableView(table: table, caption: "Loading the Elite 100's teams…", retry: reload) { data in
                    if data.teams.isEmpty {
                        RivalNote(text: "The Elite 100's teams aren't in yet. They appear after the nightly sync.")
                    } else if search.isEmpty {
                        traded("Most bought", data.bought, data)
                        traded("Most sold", data.sold, data)
                    }
                }
                if let data = (table.current?.loaded ?? table.previous)?.value { teams(data) }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .refreshable { await table.refresh() }
        .searchable(text: $search, prompt: "Search team names")
        .toolkitScreen()
        .navigationTitle("Elite 100 teams")
        .navigationBarTitleDisplayMode(.inline)
        .task { if table.current == nil { await load() } }
    }

    private func reload() { Task { await load() } }
    private func load() async { await table.load(appModel.eliteRepository.teams) }

    @ViewBuilder private func traded(_ title: String, _ rows: [EliteTeams.Traded], _ data: EliteTeams) -> some View {
        if !rows.isEmpty {
            MarketList(title: title + (data.gw.map { " in GW\($0)" } ?? ""), rows: rows) { row in
                EliteFigureRowView(playerId: row.playerId, figure: "\(row.teams)", player: data.player(row.playerId),
                                   spokenFigure: "\(row.teams) teams")
            }
        }
    }

    @ViewBuilder private func teams(_ data: EliteTeams) -> some View {
        let text = search.trimmingCharacters(in: .whitespaces)
        let shown = text.isEmpty ? data.teams : data.teams.filter { $0.name.localizedCaseInsensitiveContains(text) }
        if !data.teams.isEmpty {
            SectionLabel(text: "The teams" + (data.gw.map { " in GW\($0)" } ?? ""))
            if shown.isEmpty { EliteNote(text: "No Elite 100 team has that name.") }
            ForEach(shown) { team in
                NavigationLink {
                    EliteTeamView(entryId: team.entryId, name: team.name)
                } label: {
                    EliteTeamCard(team: team, data: data)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct EliteTeamCard: View {
    let team: EliteTeams.Team
    let data: EliteTeams

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                NameFigureRow {
                    Text("\(team.rank). \(team.name)")
                        .font(.headline)
                        .foregroundStyle(ToolkitColor.primaryText)
                } details: {
                    Text("Overall rank \(team.overallRank)")
                        .font(.subheadline)
                        .foregroundStyle(ToolkitColor.secondaryText)
                } figure: {
                    Text(team.points.map { "\($0) pts" } ?? "—")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(ToolkitColor.primaryText)
                }
                if let moves = team.moves { EliteTeamMovesView(moves: moves, player: data.player) }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the team")
    }
}

/// A gameweek's transfers, then the captain, chip and hit as chips.
private struct EliteTeamMovesView: View {
    let moves: EliteTeamMoves
    let player: (Int) -> PlayerSummary?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let none = moves.noTransfers {
                Text(none).font(.subheadline).foregroundStyle(ToolkitColor.secondaryText)
            }
            ForEach(moves.transfers, id: \.self) { t in
                EliteSwapText(out: player(t.outId), outId: t.outId, in: player(t.inId), inId: t.inId)
            }
            FlowLayout(spacing: 4, lineSpacing: 4) {
                if let captain = moves.captainId {
                    RowChipView(chip: RowChip(text: "Captain \(EliteFormat.name(player(captain), captain))", tone: .accent))
                }
                if let chip = moves.chip { RowChipView(chip: RowChip(text: chip, tone: .up)) }
                if moves.hit > 0 { RowChipView(chip: RowChip(text: "−\(moves.hit) hit", tone: .down)) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// "Player out → Player in", read as a swap.
private struct EliteSwapText: View {
    let out: PlayerSummary?
    let outId: Int
    let `in`: PlayerSummary?
    let inId: Int

    var body: some View {
        let from = EliteFormat.name(out, outId), to = EliteFormat.name(self.in, inId)
        Text("\(from) → \(to)")
            .font(.subheadline)
            .foregroundStyle(ToolkitColor.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("\(from) out, \(to) in")
    }
}

/// One Elite 100 team (/elite/managers/{id}): its season figures, latest moves, squad by gameweek,
/// every gameweek and every transfer.
struct EliteTeamView: View {
    @Environment(AppModel.self) private var appModel
    let entryId: Int
    let name: String
    @State private var table = ResearchTable<EliteTeam>()
    /// Nil: the newest squad.
    @State private var squadGw: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.xl) {
                ResearchTableView(table: table, caption: "Loading the team…", retry: reload) { content($0) }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .refreshable { await table.refresh() }
        .toolkitScreen()
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .task { if table.current == nil { await load() } }
    }

    private func reload() { Task { await load() } }
    private func load() async { await table.load(appModel.eliteRepository.team(entryId)) }

    private func content(_ team: EliteTeam) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.xl) {
            EliteNote(text: "Number \(team.rank) in the Elite 100.")
            EliteStats(stats: team.stats)
            if let gw = team.gw, let moves = team.moves {
                VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                    SectionLabel(text: "GW\(gw) moves")
                    ToolkitCard { EliteTeamMovesView(moves: moves, player: team.player) }
                }
            }
            if let squad = team.squads.first(where: { $0.gw == squadGw }) ?? team.squads.first { squadSection(squad, team) }
            MarketList(title: "Season", rows: team.season, empty: "No gameweeks yet.", initial: 6) { week($0) }
            MarketList(title: "Every transfer · \(team.transfers.count)",
                       rows: team.transfers.enumerated().map { NumberedTransfer(id: $0, transfer: $1) },
                       empty: "No transfers yet.") { row in
                HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.md) {
                    Text("GW\(row.transfer.gw)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(ToolkitColor.secondaryText)
                    EliteSwapText(out: team.player(row.transfer.outId), outId: row.transfer.outId,
                                  in: team.player(row.transfer.inId), inId: row.transfer.inId)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private struct NumberedTransfer: Identifiable {
        let id: Int
        let transfer: EliteTeam.Transfer
    }

    @ViewBuilder private func squadSection(_ squad: EliteTeam.Squad, _ team: EliteTeam) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            EliteGameweekMenu(gw: $squadGw, gameweeks: team.squads.map(\.gw), shown: squad.gw)
            MarketList(title: "Starting eleven", rows: squad.picks.filter(\.starting), initial: 11) { pick($0, team) }
            MarketList(title: "Bench", rows: squad.picks.filter { !$0.starting }) { pick($0, team) }
        }
    }

    private func pick(_ pick: EliteTeam.Pick, _ team: EliteTeam) -> some View {
        let player = team.player(pick.playerId)
        let role = switch pick.role {
        case "C"?: "Captain"
        case "TC"?: "Triple Captain"
        case "V"?: "Vice-captain"
        default: String?.none
        }
        return MarketPlayerRow(
            playerId: pick.playerId, player: player, details: [],
            chips: role.map { [RowChip(text: $0, tone: .accent)] } ?? [],
            trailing: EliteFormat.price(player) ?? "", roomy: true)
    }

    private func week(_ week: EliteTeam.Week) -> some View {
        var chips: [RowChip] = []
        if let chip = week.chip { chips.append(RowChip(text: chip, tone: .up)) }
        if week.transfers > 0 { chips.append(RowChip(text: "\(week.transfers) transfer\(week.transfers == 1 ? "" : "s")")) }
        if week.hit > 0 { chips.append(RowChip(text: "−\(week.hit) hit", tone: .down)) }
        if let bench = week.bench { chips.append(RowChip(text: "\(bench) on the bench")) }
        return NameFigureRow {
            Text("GW\(week.gw)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ToolkitColor.primaryText)
        } details: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Overall rank \(week.overallRank)")
                    .font(.caption)
                    .foregroundStyle(ToolkitColor.secondaryText)
                if !chips.isEmpty {
                    FlowLayout(spacing: 4, lineSpacing: 4) { ForEach(chips, id: \.self) { RowChipView(chip: $0) } }
                }
            }
        } figure: {
            Text(week.points.map { "\($0) pts" } ?? "—")
                .font(.headline.monospacedDigit())
                .foregroundStyle(ToolkitColor.primaryText)
        }
        .padding(.vertical, ToolkitSpace.sm)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
