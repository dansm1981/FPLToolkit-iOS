import Foundation

/// `GET /team/{id}/best-eleven` and `GET /planner/drafts/{id}/best-eleven`: the best eleven a squad
/// can field on projected points (happy-backend-pal docs/mobile-player-tools-api.md).
struct BestEleven: Decodable, Sendable {
    struct Squad: Decodable, Sendable {
        let name: String
        /// Where a real team's squad comes from, and what FPL doesn't show.
        let note: String?
    }

    struct Row: Decodable, Sendable, Hashable, Identifiable {
        let playerId: Int
        let points: Double
        /// "In my XI", out of 100; nil when it couldn't be worked out.
        let sharePct: Int?
        let fixtures: String
        let captain: Bool
        let vice: Bool
        /// Not where the squad has him now.
        let moved: Bool
        var id: Int { playerId }
    }

    struct Eleven: Decodable, Sendable {
        let formation: String
        let total: Double
        let gain: Double
        let summary: String
        let alreadySet: Bool
        let starters: [Row]
        let bench: [Row]
    }

    let gw: Int
    let gameweeks: [Int]
    let squad: Squad
    let eleven: Eleven?
    /// Why there is no eleven.
    let message: String?
    let shareNote: String
    let players: [String: PlayerSummary]

    func player(_ id: Int) -> PlayerSummary? { players[String(id)] }
}

/// `GET /projections/free-hit`: three squads for one gameweek within a budget.
struct FreeHitTeams: Decodable, Sendable {
    struct Row: Decodable, Sendable, Hashable, Identifiable {
        let playerId: Int
        let points: Double
        let price: Double
        // Starters only.
        let captain: Bool?
        let vice: Bool?
        let lock: Bool?
        let onlyHere: Bool?
        var id: Int { playerId }
    }

    struct Team: Decodable, Sendable, Hashable, Identifiable {
        let label: String
        let formation: String
        let cost: Double
        let bank: Double
        let points: Double
        /// "projected pts", or "−1.2 vs team 1".
        let pointsNote: String
        let starters: [Row]
        let bench: [Row]
        var id: String { label }
    }

    let gw: Int?
    let budget: Double
    let budgets: [Double]
    let intro: String
    let locks: [Row]
    let teams: [Team]
    let message: String?
    let note: String
    let players: [String: PlayerSummary]

    func player(_ id: Int) -> PlayerSummary? { players[String(id)] }
}
