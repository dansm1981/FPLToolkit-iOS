import Foundation

/// An Elite 100 team's gameweek: its transfers, hit, chip and captain.
struct EliteTeamMoves: Decodable, Sendable, Hashable {
    struct Transfer: Decodable, Sendable, Hashable {
        let outId: Int
        let inId: Int
    }

    let transfers: [Transfer]
    /// "Saved the transfer", when there were none.
    let noTransfers: String?
    /// Points spent on extra transfers; 0 for none.
    let hit: Int
    let chip: String?
    let captainId: Int?
}

/// `GET /elite/teams`: the Elite 100, by FPL team name.
struct EliteTeams: Decodable, Sendable {
    struct Traded: Decodable, Sendable, Hashable, Identifiable {
        let playerId: Int
        let teams: Int
        var id: Int { playerId }
    }

    struct Team: Decodable, Sendable, Hashable, Identifiable {
        let entryId: Int
        let rank: Int
        let name: String
        let points: Int?
        let overallRank: String
        /// Nil until the gameweek's deadline has passed and been read.
        let moves: EliteTeamMoves?
        var id: Int { entryId }
    }

    let gw: Int?
    let bought: [Traded]
    let sold: [Traded]
    let teams: [Team]
    let players: [String: PlayerSummary]

    func player(_ id: Int) -> PlayerSummary? { players[String(id)] }
}

/// `GET /elite/teams/{entryId}`: one Elite 100 team's squads, season and transfers.
struct EliteTeam: Decodable, Sendable {
    struct Pick: Decodable, Sendable, Hashable, Identifiable {
        let playerId: Int
        let starting: Bool
        /// "C", "TC" or "V".
        let role: String?
        var id: Int { playerId }
    }

    struct Squad: Decodable, Sendable, Hashable, Identifiable {
        let gw: Int
        let picks: [Pick]
        var id: Int { gw }
    }

    struct Week: Decodable, Sendable, Hashable, Identifiable {
        let gw: Int
        let points: Int?
        let overallRank: String
        let rank: Int?
        let transfers: Int
        let hit: Int
        let bench: Int?
        let chip: String?
        var id: Int { gw }
    }

    struct Transfer: Decodable, Sendable, Hashable {
        let gw: Int
        let outId: Int
        let inId: Int
    }

    let entryId: Int
    let rank: Int
    let name: String
    let stats: [EliteStat]
    let gw: Int?
    let moves: EliteTeamMoves?
    let squads: [Squad]
    let season: [Week]
    let transfers: [Transfer]
    let players: [String: PlayerSummary]

    func player(_ id: Int) -> PlayerSummary? { players[String(id)] }
}
