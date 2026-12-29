import Foundation

// MARK: - Team review and Ask (happy-backend-pal docs/mobile-review-api.md)

/// `GET /review/status`: the saved review for the gameweek and whether it still holds, this
/// gameweek's questions, the suggested ones, and what's left of both allowances.
struct ReviewStatus: Decodable, Sendable {
    let gameweek: Int
    let review: TeamReview?
    /// How the saved review stands now, in the website's words; nil without one.
    let state: ReviewState?
    let changes: [ReviewChange]
    let followUps: [ReviewFollowUp]
    let followUpLimit: Int
    let suggestedQuestions: [String]?
    let recap: ReviewRecap?
    let recapLines: [String]?
    /// nil when this device has no plans yet.
    let allowance: ReviewAllowance?
    let askAllowance: ReviewAllowance?
    let asks: [ReviewAsk]
    let presets: [ReviewPreset]
    let players: [String: PlayerSummary]?

    func name(_ id: Int) -> String {
        review?.findings?.squad.first { $0.player.id == id }?.player.name
            ?? players?[String(id)]?.webName ?? "Player \(id)"
    }

    /// Follow-up questions left on the saved review.
    var followUpsLeft: Int { max(0, followUpLimit - followUps.filter { $0.answer != nil }.count) }
}

struct ReviewAllowance: Decodable, Sendable, Hashable {
    let used: Int
    let limit: Int
    var left: Int { max(0, limit - used) }
}

struct ReviewState: Decodable, Sendable, Hashable {
    enum Tone: String, FallbackDecodable {
        case ok, warn, info
        static let fallback = Self.info
    }
    let label: String
    let tone: Tone
}

struct ReviewChange: Decodable, Sendable, Hashable {
    let detail: String
}

struct ReviewPreset: Decodable, Sendable, Hashable, Identifiable {
    let key: String
    let label: String
    let question: String
    var id: String { key }
}

struct TeamReview: Decodable, Sendable, Identifiable {
    /// The written review. Its figures come from `findings`.
    struct Narration: Decodable, Sendable, Hashable {
        let headline: String
        let summary: String
        let captaincy: String
        let lineup: String
        let transfers: String
        let holdCase: String
        let watch: [String]
        let caveats: [String]

        private enum CodingKeys: String, CodingKey {
            case headline, summary, captaincy, lineup, transfers, watch, caveats
            case holdCase = "hold_case"
        }
    }

    let id: String
    let draftName: String
    let gameweek: Int
    let createdAt: Date
    let findings: ReviewFindings?
    let narration: Narration?
    /// Figures in the write-up the server couldn't match to its evidence.
    let unverifiedNumbers: [String]
}

/// What the server worked out before anything was written.
struct ReviewFindings: Decodable, Sendable {
    struct SquadEntry: Decodable, Sendable {
        struct Player: Decodable, Sendable { let id: Int; let name: String }
        let player: Player
    }
    struct Outlook: Decodable, Sendable { let expectedBest: Double; let expectedCurrent: Double }
    struct Lineup: Decodable, Sendable {
        let bestXi: [Int]
        let bestFormation: String
        let gain: Double
        let ins: [Int]
        let outs: [Int]
        let benchOrder: [Int]
    }
    struct Captaincy: Decodable, Sendable {
        struct Row: Decodable, Sendable, Identifiable {
            let id: Int
            let mean: Double
            /// Chance of 10 or more points, 0 to 1.
            let haul: Double?
            private enum CodingKeys: String, CodingKey { case id, mean, haul = "p_haul" }
        }
        let ranking: [Row]
        let currentCaptain: Int?
        let currentVice: Int?
        let recommendedCaptain: Int?
    }
    struct Transfers: Decodable, Sendable {
        struct Option: Decodable, Sendable, Hashable {
            let out: Int
            let `in`: Int
            let gainHorizon: Double?
            let gainGw: Double
            /// £m; positive costs money.
            let priceDelta: Double
            let bankAfter: Double?
        }
        let freeTransfers: Int?
        let hitPoints: Int
        let options: [Option]
        let searchNote: String
    }
    struct Availability: Decodable, Sendable, Hashable {
        let playerId: Int
        let starter: Bool
        let chance: Double?
        let news: String?
        private enum CodingKeys: String, CodingKey { case playerId = "player_id", starter, chance, news }
    }

    let squad: [SquadEntry]
    let outlook: Outlook
    let lineup: Lineup
    let captaincy: Captaincy
    let transfers: Transfers
    let availability: [Availability]
    let limitations: [String]
}

/// What happened, once the gameweek's points are in.
struct ReviewRecap: Decodable, Sendable {
    let gameweek: Int
    let state: String
    let asSet: Double?
    let asRecommended: Double?
    let pending: [Int]
    let notes: [String]
    var isFinal: Bool { state == "finished" }
}

struct ReviewFollowUp: Decodable, Sendable, Identifiable, Hashable {
    struct Answer: Decodable, Sendable, Hashable {
        let answer: String
        let needsNewAnalysis: Bool
        let caveats: [String]
        private enum CodingKeys: String, CodingKey { case answer, caveats, needsNewAnalysis = "needs_new_analysis" }
    }
    let id: String
    let question: String
    let answer: Answer?
}

/// A question about a plan, what was calculated for it, and the answer.
struct ReviewAsk: Decodable, Sendable, Identifiable {
    struct Answer: Decodable, Sendable, Hashable { let answer: String; let caveats: [String] }

    /// The calculation's rows. The server sends one of a few shapes, so each part is optional.
    struct Results: Decodable, Sendable {
        struct Row: Decodable, Sendable, Identifiable {
            let id: Int
            let name: String
            let team: String
            let price: Double
            let gwMean: Double
            let horizonMean: Double?
            let horizonWeeks: Int?
            private enum CodingKeys: String, CodingKey {
                case id, name, team, price
                case gwMean = "gw_mean", horizonMean = "horizon_mean", horizonWeeks = "horizon_weeks"
            }
        }
        struct Move: Decodable, Sendable, Hashable {
            let outName: String
            let inName: String
            let gainHorizon: Double?
            let gainGw: Double
            let bankAfter: Double?
            private enum CodingKeys: String, CodingKey {
                case outName = "out_name", inName = "in_name", gainHorizon = "gain_horizon"
                case gainGw = "gain_gw", bankAfter = "bank_after"
            }
        }
        let rows: [Row]?
        let ranking: [Row]?
        let options: [Move]?
        let note: String?
        var players: [Row] { rows ?? ranking ?? [] }
    }

    let id: String
    let draftName: String
    let question: String
    /// One line on what was calculated.
    let taskText: String?
    let results: Results?
    let answer: Answer?
    let createdAt: Date
}

struct ReviewRunResult: Decodable, Sendable { let review: TeamReview; let allowance: ReviewAllowance }
struct ReviewAskResult: Decodable, Sendable { let ask: ReviewAsk; let allowance: ReviewAllowance }
struct ReviewFollowUpResult: Decodable, Sendable { let followUp: ReviewFollowUp; let remaining: Int }

struct ReviewRunRequest: Encodable, Sendable { let draftId: String; let gw: Int; let requestId: String }
struct ReviewFollowUpRequest: Encodable, Sendable { let reviewId: String; let question: String }
struct ReviewAskRequest: Encodable, Sendable {
    let draftId: String
    let gw: Int
    let requestId: String
    /// One of these two; the other is left out.
    let question: String?
    let preset: String?
}
