import Foundation

/// A figure that can be missing: `display` is then "—".
struct ShownFigure: Decodable, Sendable, Hashable {
    let value: Double?
    let display: String
}

/// `GET /players/explorer`: the website's player insights over a period
/// (happy-backend-pal docs/mobile-player-tools-api.md).
struct PlayerExplorer: Decodable, Sendable {
    struct Period: Decodable, Sendable {
        /// "Season totals", "GW13–17 (5 gameweeks)".
        let label: String
        /// The newest gameweek with a finished match; 0 before any.
        let latest: Int
        /// The "last N" choices.
        let lastChoices: [Int]
    }

    struct Sort: Decodable, Sendable {
        let key: String
        let dir: String
    }

    struct Column: Decodable, Sendable, Hashable, Identifiable {
        let key: String
        let label: String
        let title: String
        let group: String
        var id: String { key }
    }

    struct Preset: Decodable, Sendable, Hashable, Identifiable {
        let key: String
        let label: String
        let columns: [String]
        var id: String { key }
    }

    struct Row: Decodable, Sendable, Hashable, Identifiable {
        let playerId: Int
        let values: [String: ShownFigure]
        var id: Int { playerId }
    }

    struct ChartChoice: Decodable, Sendable, Hashable, Identifiable {
        let key: String
        let label: String
        var id: String { key }
    }

    struct Chart: Decodable, Sendable {
        struct Point: Decodable, Sendable, Hashable, Identifiable {
            let playerId: Int
            let name: String
            let detail: String
            let x: Double
            let y: Double
            var id: Int { playerId }
        }

        let key: String
        let label: String
        let xLabel: String
        let yLabel: String
        /// Draw the line where x equals y.
        let diagonal: Bool
        let note: String
        let points: [Point]
    }

    let gw: Int
    let period: Period
    let per90Note: String
    let fdrHorizon: Int
    let sort: Sort
    let columns: [Column]
    let presets: [Preset]
    let shown: [String]
    let maxColumns: Int
    let count: Int
    let rows: [Row]
    let charts: [ChartChoice]
    let chart: Chart?
    let players: [String: PlayerSummary]

    func player(_ id: Int) -> PlayerSummary? { players[String(id)] }
    func column(_ key: String) -> Column? { columns.first { $0.key == key } }
}

/// `GET /players/screener`: every player who passes your thresholds.
struct PlayerScreener: Decodable, Sendable {
    struct Metric: Decodable, Sendable, Hashable, Identifiable {
        let key: String
        let label: String
        let section: String
        /// "%" or "m" (£m).
        let unit: String?
        /// Only numbers can be filtered.
        let numeric: Bool
        let lowFirst: Bool
        var id: String { key }
    }

    struct Preset: Decodable, Sendable, Hashable, Identifiable {
        let id: String
        let label: String
        let detail: String
        let position: Position?
        /// Its filters, as the API takes them.
        let f: String
        let cols: [String]
        let sort: String
        let dir: String
        let active: Bool
    }

    struct Filter: Decodable, Sendable, Hashable, Identifiable {
        let key: String
        /// "ge" or "le".
        let op: String
        let value: Double
        /// "Minutes at least 270".
        let label: String
        var id: String { "\(key).\(op)" }
    }

    struct Query: Decodable, Sendable {
        let position: Position?
        let filters: [Filter]
        let cols: [String]
        let sort: String
        let dir: String
    }

    struct Row: Decodable, Sendable, Hashable, Identifiable {
        let playerId: Int
        let values: [String: String]
        var id: Int { playerId }
    }

    let metrics: [Metric]
    let presets: [Preset]
    let query: Query
    let maxFilters: Int
    let maxColumns: Int
    let headline: String
    let countText: String
    let count: Int
    let rows: [Row]
    let notes: [String]
    let players: [String: PlayerSummary]

    func player(_ id: Int) -> PlayerSummary? { players[String(id)] }
    func metric(_ key: String) -> Metric? { metrics.first { $0.key == key } }
}

/// `GET /players/compare`: up to six players, every figure, the best of each marked.
struct PlayerComparison: Decodable, Sendable {
    struct Value: Decodable, Sendable, Hashable {
        let display: String
        let best: Bool
    }

    struct Row: Decodable, Sendable, Hashable, Identifiable {
        let key: String
        let label: String
        /// One a player, in `playerIds` order.
        let values: [Value]
        var id: String { key }
    }

    struct Section: Decodable, Sendable, Identifiable {
        let title: String
        let detail: String?
        let rows: [Row]
        var id: String { title }
    }

    let playerIds: [Int]
    let max: Int
    let sections: [Section]
    let players: [String: PlayerSummary]

    func player(_ id: Int) -> PlayerSummary? { players[String(id)] }
}
