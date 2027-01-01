import Foundation
import Testing
@testable import FPLToolkit

private final class PlayerToolsBundleToken {}

/// Best eleven, Free Hit teams, player insights, the screener, the comparison and the Elite 100's
/// teams. The fixtures are an invented league, written by happy-backend-pal's own tests
/// (APP_TOOLS_FIXTURES, docs/mobile-player-tools-api.md there).
struct PlayerToolsTests {
    @Test func bestEleven() throws {
        let d = try fixture("best-eleven-draft", as: BestEleven.self)
        let eleven = try #require(d.eleven)
        #expect(d.gw == 7 && d.gameweeks == Array(7...12) && d.squad.name == "My plan" && d.squad.note == nil)
        #expect(eleven.starters.count == 11 && eleven.bench.count == 4 && !eleven.alreadySet)
        #expect(eleven.starters.filter(\.captain).count == 1 && eleven.starters.filter(\.vice).count == 1)
        #expect(eleven.starters.allSatisfy { d.player($0.playerId) != nil && $0.sharePct != nil })

        let empty = try fixture("best-eleven-empty", as: BestEleven.self)
        #expect(empty.eleven == nil && empty.message != nil)
    }

    @Test func freeHit() throws {
        let d = try fixture("free-hit", as: FreeHitTeams.self)
        #expect(d.gw == 7 && d.budget == 95 && d.budgets.count == 31 && d.message == nil)
        #expect(d.teams.map(\.label) == ["Team 1", "Team 2", "Team 3"])
        #expect(d.teams.allSatisfy { $0.starters.count == 11 && $0.bench.count == 4 && $0.cost <= 95 })
        let locks = Set(d.locks.map(\.playerId))
        #expect(d.teams.allSatisfy { team in Set(team.starters.filter { $0.lock == true }.map(\.playerId)) == locks })
    }

    @Test func explorer() throws {
        let d = try fixture("players-explorer", as: PlayerExplorer.self)
        #expect(d.count == 130 && d.rows.count == 100 && d.period.label == "Season totals" && d.period.latest == 6)
        #expect(d.chart == nil && d.charts.map(\.key) == ["price", "finish", "xgxa"])
        #expect(d.rows.allSatisfy { row in d.shown.allSatisfy { row.values[$0] != nil } && d.player(row.playerId) != nil })
        #expect(d.presets.allSatisfy { $0.columns.count <= d.maxColumns && $0.columns.allSatisfy { d.column($0) != nil } })

        let charted = try fixture("players-explorer-chart", as: PlayerExplorer.self)
        let chart = try #require(charted.chart)
        #expect(chart.key == "price" && !chart.diagonal && !chart.points.isEmpty && charted.period.label == "GW2–6 (5 gameweeks)")
    }

    @Test func screener() throws {
        let d = try fixture("players-screener", as: PlayerScreener.self)
        #expect(d.query.filters.map(\.label) == ["Minutes at least 270"] && d.query.position == nil)
        #expect(d.headline.hasPrefix("Players with minutes at least 270"))
        #expect(d.rows.allSatisfy { row in d.query.cols.allSatisfy { row.values[$0] != nil } })
        #expect(d.presets.count == 6 && d.presets.contains { $0.position == .def } && !d.presets.contains(where: \.active))
        // The screen on show, asked for again, is the same screen.
        #expect(ScreenerQuery(d.query).filters == "minutes.ge.270")
    }

    @Test func comparison() throws {
        let d = try fixture("players-compare", as: PlayerComparison.self)
        #expect(d.playerIds.count == 6 && d.max == PlayerCompareView.maxPlayers)
        #expect(d.sections.allSatisfy { $0.rows.allSatisfy { $0.values.count == 6 } })
        #expect(d.sections.flatMap(\.rows).contains { $0.values.contains(where: \.best) })
    }

    @Test func eliteTeams() throws {
        let d = try fixture("elite-teams", as: EliteTeams.self)
        #expect(d.gw == 6 && d.teams.map(\.rank) == [1, 2, 3, 4])
        #expect(d.teams[1].moves?.hit == 4 && d.teams[2].moves?.noTransfers == "Saved the transfer" && d.teams[3].moves?.chip == "Wildcard")
        #expect(d.bought.allSatisfy { d.player($0.playerId) != nil })

        let team = try fixture("elite-team", as: EliteTeam.self)
        #expect(team.stats.count == 4 && team.squads.map(\.gw) == [6, 5] && team.squads.allSatisfy { $0.picks.count == 15 })
        #expect(team.squads[1].picks.contains { $0.role == "TC" })
        #expect(team.season.first?.gw == 6 && team.transfers.first?.gw == 6)
    }

    @Test func explorerQuery() {
        var q = ExplorerQuery()
        #expect(q.items.map(\.description) == ["sort=total_points", "fdr=6"] && q.extraFilters == 0)
        q.period = .lastMatches(5)
        q.minPrice = 4.5
        q.maxOwnership = 10
        q.minMinutes = 270
        q.ids = []
        q.columns = ["minutes", "xgi90"]
        q.chart = "finish"
        q.search = " sa "
        #expect(q.items.map(\.description) == ["sort=total_points", "fdr=6", "gws=5", "unit=match", "minPrice=4.5", "maxOwn=10.0",
                                              "minMinutes=270", "ids=", "cols=minutes,xgi90", "chart=finish", "q=sa"])
        #expect(q.extraFilters == 3)
        q = ExplorerQuery(period: .range(4, 9))
        #expect(q.items.map(\.description).contains("gws=4-9"))
    }

    @Test func screenerQuery() {
        #expect(ScreenerQuery.text([]) == "none")
        #expect(ScreenerQuery.text([("minutes", "ge", 1450), ("xgi_per_90", "ge", 0.45), ("transfers_net", "le", -2)])
            == "minutes.ge.1450,xgi_per_90.ge.0.45,transfers_net.le.-2")
    }

    @Test func bestElevenAction() {
        let action = PlannerAction.bestEleven(gw: 7)
        #expect(action.type == "bestEleven" && action.gw == 7 && action.isSquadEdit)
    }

    private func fixture<T: Decodable & Sendable>(_ name: String, as type: T.Type) throws -> T {
        let url = try #require(Bundle(for: PlayerToolsBundleToken.self).url(forResource: name, withExtension: "json"))
        return try APIClient.decode(Envelope<T>.self, from: Data(contentsOf: url)).data
    }
}
