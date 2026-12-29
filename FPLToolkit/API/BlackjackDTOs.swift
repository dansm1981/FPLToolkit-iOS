import SwiftUI

// Football Blackjack (docs/mobile-blackjack-api.md in happy-backend-pal). The server sends finished
// sentences, labels and order; the app draws them and works nothing out.

enum Blackjack {
    // MARK: My leagues

    struct Leagues: Decodable, Sendable {
        let active: [Card]
        let past: [Card]
    }

    struct Card: Decodable, Sendable, Identifiable, Hashable {
        let id: String
        let name: String
        let detail: String
        let line: String
        let entry: String?
        let note: String?
        let deadline: String?
        /// You still have a hand to enter.
        let needsHand: Bool
        let canManage: Bool
    }

    // MARK: Invites and creating

    struct Invite: Decodable, Sendable {
        /// The server's sealed copy of the invite, for joining or opening it again.
        let invite: String
        let name: String
        let accent: Accent
        let subtitle: String
        /// Set when there's nothing left to do here: open the league instead.
        let leagueId: String?
        let open: Bool
        let deadline: String
        let rules: String
        let sentences: [String]
        let assisted: String?
        let description: String?
        let prizeNote: String?
        let prizeDisclaimer: String
        let suggestedAlias: String?
    }

    struct Start: Decodable, Sendable {
        struct Season: Decodable, Sendable, Identifiable {
            let id: String
            let name: String
            let note: String?
            let deadlines: [Deadline]
        }
        struct Deadline: Decodable, Sendable, Hashable {
            /// Sent back as it came; nil is the first kick-off.
            let cutoffAt: String?
            let label: String
        }
        struct Question: Decodable, Sendable, Identifiable {
            let id: String
            let title: String
            let standard: String
            let choices: [Choice]
        }
        struct Choice: Decodable, Sendable, Identifiable {
            let id: String
            let label: String
            let help: String?
        }
        let alias: String?
        /// Why no league can be made now.
        let closed: String?
        let seasons: [Season]
        let rules: [Question]
    }

    struct LeagueRef: Decodable, Sendable {
        let leagueId: String
    }

    // MARK: One league

    struct League: Decodable, Sendable, Identifiable {
        enum Phase: String, FallbackDecodable {
            case waiting, entering, closed, played
            case sittingOut = "sitting_out"
            case unknown
            static let fallback = Self.unknown
        }
        struct Headline: Decodable, Sendable {
            let text: String
            let detail: String?
        }
        struct Notice: Decodable, Sendable, Hashable {
            let tone: Tone
            let text: String
        }
        struct Message: Decodable, Sendable {
            let title: String
            let text: String
        }
        struct Season: Decodable, Sendable, Identifiable {
            let id: String
            let name: String
            let result: String?
            let current: Bool
        }

        let id: String
        let editionId: String
        let name: String
        let accent: Accent
        let subtitle: String
        /// Set when this is an earlier season.
        let past: String?
        let canManage: Bool
        let manageLabel: String
        let headline: Headline?
        let notices: [Notice]
        let coAdminOffer: String?
        let updates: [Update]
        let phase: Phase
        let refreshAfter: Int
        let message: Message?
        let closedHands: [ClosedHand]
        let entering: Entering?
        let played: Played?
        let tableMessage: String?
        let week: Week
        let weekEveryone: Week?
        let rules: Rules
        let seasons: [Season]
    }

    struct Update: Decodable, Sendable, Hashable {
        let text: String
        let at: String
    }

    struct Pick: Decodable, Sendable, Hashable, Identifiable {
        let playerId: Int
        let name: String
        let team: String
        var id: Int { playerId }
    }

    struct ClosedHand: Decodable, Sendable, Identifiable {
        let id: String
        let title: String
        let picks: [Pick]
    }

    struct Entering: Decodable, Sendable {
        struct Hand: Decodable, Sendable, Identifiable {
            let id: String
            let handNo: Int
            let title: String
            let accepted: Bool
            let state: String
            let picks: [Pick]
            let detail: String
            let warning: String?
        }
        let rules: String
        /// Why your hands can't be changed.
        let sealed: String?
        let nextHandNo: Int?
        let progress: String?
        let hands: [Hand]
    }

    struct Played: Decodable, Sendable {
        struct Figure: Decodable, Sendable {
            let label: String
            let value: String
        }
        struct Row: Decodable, Sendable, Identifiable {
            let id: String
            let name: String
            let title: String
            let mine: Bool
            let rank: Int?
            let rankLabel: String
            let status: String
            let statusMeaning: String
            let tone: Tone
            let total: Int?
            let projected: Int?
            let bustRisk: Int?
            let story: String?
            let picks: [Scorer]
        }
        struct Scorer: Decodable, Sendable, Identifiable {
            let playerId: Int
            let name: String
            let team: String
            let goals: Int?
            let goalsLabel: String
            let live: String?
            let detail: String?
            var id: Int { playerId }
        }
        struct Band: Decodable, Sendable, Identifiable {
            let label: String
            let hands: Int
            var id: String { label }
        }
        struct Picked: Decodable, Sendable, Identifiable {
            let playerId: Int
            let name: String
            let team: String
            let hands: Int
            let share: Int
            let goals: Int?
            var id: Int { playerId }
        }
        let asOf: String
        let note: String
        let figures: [Figure]
        let rows: [Row]
        let spread: [Band]
        let picked: [Picked]
    }

    struct Week: Decodable, Sendable {
        struct Match: Decodable, Sendable, Identifiable {
            let id: Int
            let title: String
            let state: String
            let live: Bool
            let players: [Player]
        }
        struct Player: Decodable, Sendable, Identifiable {
            let playerId: Int
            let name: String
            let detail: String
            let story: String?
            let field: String?
            var id: Int { playerId }
        }
        let title: String
        let message: String?
        let matches: [Match]
        let blanks: String?
        let footnote: String?
    }

    struct Rules: Decodable, Sendable {
        struct Status: Decodable, Sendable, Identifiable {
            let label: String
            let meaning: String
            var id: String { label }
        }
        let summary: String
        let sentences: [String]
        let assisted: String?
        let description: String?
        let prizeNote: String?
        let prizeDisclaimer: String
        let statuses: [Status]
        let emails: Bool
    }

    // MARK: Picking a hand

    struct Picker: Decodable, Sendable {
        struct Club: Decodable, Sendable, Identifiable, Hashable {
            let id: Int
            let name: String
        }
        struct Player: Decodable, Sendable, Identifiable, Hashable {
            let id: Int
            let name: String
            let fullName: String
            let clubId: Int
            let club: String
            let clubShort: String
            let position: String
            let news: String?
            let last: String?
        }
        let title: String
        let rules: String
        let clubs: [Club]
        /// In the server's order.
        let players: [Player]
        let check: Check
    }

    /// What the league's rules make of the players chosen so far.
    struct Check: Decodable, Sendable {
        let players: [Int]
        let revision: Int
        let problems: [String]
        let canSubmit: Bool
        let submitLabel: String
        let progress: String
        let note: String?
        /// Why a player can't be added, by player id.
        let blocked: [String: String]
        /// The same while one of the four is being swapped, by that player's id.
        let blockedWhenSwapping: [String: [String: String]]

        /// Why this player can't go in, or nil when he can.
        func reason(_ playerId: Int, swapping: Int?) -> String? {
            guard let swapping else { return blocked[String(playerId)] }
            return blockedWhenSwapping[String(swapping)]?[String(playerId)]
        }
    }

    struct Receipt: Decodable, Sendable {
        let receipt: String
        let detail: String
    }

    // MARK: The organiser

    struct Manage: Decodable, Sendable {
        enum MemberAction: String, FallbackDecodable {
            case remove, block, unblock
            case offerAdmin = "offer_admin"
            case revokeAdmin = "revoke_admin"
            case unknown
            static let fallback = Self.unknown

            var label: String {
                switch self {
                case .remove: "Remove"
                case .block: "Block"
                case .unblock: "Unblock"
                case .offerAdmin: "Make co-admin"
                case .revokeAdmin: "Take away co-admin"
                case .unknown: ""
                }
            }
        }
        struct Invite: Decodable, Sendable {
            let code: String
            let url: String
            let message: String
        }
        struct Reminder: Decodable, Sendable {
            let title: String
            let message: String
        }
        struct Member: Decodable, Sendable, Identifiable {
            let id: String
            let name: String
            let status: String
            let waiting: Bool
            let actions: [MemberAction]
        }
        struct Publish: Decodable, Sendable {
            let editionId: String
            let version: Int
        }
        struct Result: Decodable, Sendable {
            let title: String
            let text: String?
            let announcement: String?
            let publish: Publish?
        }
        struct Details: Decodable, Sendable {
            let name: String
            let description: String
            let prizeNote: String
            let accent: Accent
        }
        struct Web: Decodable, Sendable {
            let url: String
            let text: String
        }
        let id: String
        let name: String
        let stage: String
        let owner: Bool
        let open: Bool
        let invite: Invite?
        let inviteNote: String?
        let entered: String
        let privacy: String?
        let reminder: Reminder?
        let members: [Member]
        let result: Result?
        let details: Details?
        let canCancel: Bool
        let web: Web
        let log: [Update]
    }

    // MARK: Shared

    enum Tone: String, FallbackDecodable {
        case good, warn, bad, info
        static let fallback = Self.info

        var foreground: Color {
            switch self {
            case .good: ToolkitColor.positive
            case .warn: ToolkitColor.warning
            case .bad: ToolkitColor.error
            case .info: ToolkitColor.information
            }
        }
        var fill: Color {
            switch self {
            case .good: ToolkitColor.positiveFill
            case .warn: ToolkitColor.warningFill
            case .bad: ToolkitColor.errorFill
            case .info: ToolkitColor.informationFill
            }
        }
    }

    /// The colour an organiser picks for their league.
    enum Accent: String, FallbackDecodable, CaseIterable, Identifiable {
        case green, blue, red, purple, amber
        static let fallback = Self.green
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
        /// Decorative only: names and statuses never depend on it.
        var color: Color {
            switch self {
            case .green: ToolkitColor.positive
            case .blue: ToolkitColor.information
            case .red: ToolkitColor.error
            case .purple: .purple
            case .amber: ToolkitColor.warning
            }
        }
    }

    // MARK: Requests

    struct InviteBody: Encodable, Sendable { let invite: String }

    struct JoinBody: Encodable, Sendable {
        let invite: String
        let alias: String
        let emailReminders: Bool
    }

    struct CreateBody: Encodable, Sendable {
        let requestKey: UUID
        let season: String
        let name: String
        let alias: String
        let playing: Bool
        let description: String
        let prizeNote: String
        let emailReminders: Bool
        let accent: String
        let cutoffAt: String?
        /// Question id to choice id, as `Start` listed them.
        let rules: [String: String]

        private enum CodingKeys: String, CodingKey {
            case requestKey, season, name, alias, playing, description, prizeNote, emailReminders, accent, cutoffAt, rules
        }

        /// By hand so that `cutoffAt` is sent as null: the server wants the field either way.
        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(requestKey.uuidString.lowercased(), forKey: .requestKey)
            try c.encode(season, forKey: .season)
            try c.encode(name, forKey: .name)
            try c.encode(alias, forKey: .alias)
            try c.encode(playing, forKey: .playing)
            try c.encode(description, forKey: .description)
            try c.encode(prizeNote, forKey: .prizeNote)
            try c.encode(emailReminders, forKey: .emailReminders)
            try c.encode(accent, forKey: .accent)
            try c.encode(cutoffAt, forKey: .cutoffAt)
            try c.encode(rules, forKey: .rules)
        }
    }

    struct DraftBody: Encodable, Sendable { let players: [Int] }

    struct SubmitBody: Encodable, Sendable {
        let players: [Int]
        let revision: Int
        let requestKey: String
    }

    /// A small change to your own membership. Fields that don't apply are left out.
    struct LeagueAction: Encodable, Sendable {
        let type: String
        var on: Bool?
        var accept: Bool?
        var handId: String?

        static let enter = Self(type: "enter")
        static func emails(_ on: Bool) -> Self { Self(type: "emails", on: on) }
        static func coAdmin(accept: Bool) -> Self { Self(type: "co_admin", accept: accept) }
        static func withdraw(handId: String) -> Self { Self(type: "withdraw", handId: handId) }
    }

    /// An organiser's change. Fields that don't apply are left out.
    struct ManageAction: Encodable, Sendable {
        let type: String
        var action: String?
        var memberId: String?
        /// Kept in the league's list of changes; the server wants one to remove or block someone.
        var reason: String?
        var name: String?
        var description: String?
        var prizeNote: String?
        var accent: String?
        var editionId: String?
        var version: Int?

        static let replaceInvite = Self(type: "invite", action: "replace")
        static let closeJoining = Self(type: "invite", action: "close")
        static let cancel = Self(type: "cancel")
        static func member(_ id: String, _ action: Manage.MemberAction, reason: String? = nil) -> Self {
            Self(type: "member", action: action.rawValue, memberId: id, reason: reason)
        }
        static func details(name: String, description: String, prizeNote: String, accent: Accent) -> Self {
            Self(type: "details", name: name, description: description, prizeNote: prizeNote, accent: accent.rawValue)
        }
        static func publish(_ publish: Manage.Publish) -> Self {
            Self(type: "publish", editionId: publish.editionId, version: publish.version)
        }
    }
}
