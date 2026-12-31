import Foundation

// Last Man Standing (docs/mobile-lms-api.md in happy-backend-pal). The server sends finished
// sentences, labels and order; the app draws them and works nothing out.

enum LMS {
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
        let deadline: String?
        /// This round's pick is still to make.
        let needsPick: Bool
    }

    // MARK: Invites

    struct Invite: Decodable, Sendable {
        /// The server's sealed copy of the invite, for joining or opening it again.
        let invite: String
        let name: String
        let subtitle: String
        /// Set when you're already in: open the league instead.
        let leagueId: String?
        let open: Bool
        let deadline: String
        let rules: String
        let sentences: [String]
        let description: String?
        let prizeNote: String?
        let prizeDisclaimer: String
        let suggestedAlias: String?
    }

    struct LeagueRef: Decodable, Sendable {
        let leagueId: String
    }

    // MARK: One league

    struct League: Decodable, Sendable, Identifiable {
        let id: String
        let competitionId: String
        let name: String
        let subtitle: String
        /// "1 life left", or that you're out; nil when you aren't playing.
        let standing: String?
        let deadline: String?
        /// An earlier competition in this league.
        let past: Bool
        /// What the first tab is called.
        let roundLabel: String
        /// Seconds until it's worth asking again.
        let refreshAfter: Int
        let notices: [Notice]
        let updates: [Update]
        /// In place of a round: the result, or why there isn't one.
        let message: Message?
        /// You're in the league but not yet in this competition.
        let enter: Message?
        let picking: Picking?
        /// Your pick once the deadline has passed.
        let selection: Selection?
        let matches: Matches?
        let standings: Standings
        let myEntryId: String?
        let rounds: [Round]
        let allUpdates: [Update]
        /// The league's other competitions.
        let competitions: [Competition]
        let rules: Rules
        let emails: Emails?
        /// For its organiser: where to run it.
        let manage: Web?
    }

    struct Notice: Decodable, Sendable, Hashable {
        let tone: GameTone
        let text: String
    }

    struct Update: Decodable, Sendable, Hashable {
        let text: String
        let at: String
    }

    struct Message: Decodable, Sendable {
        let title: String
        let text: String?
    }

    struct Picking: Decodable, Sendable {
        struct Saved: Decodable, Sendable, Hashable {
            let clubId: Int
            let fixtureId: Int
            let name: String
            let line: String
        }
        struct Day: Decodable, Sendable, Identifiable {
            let title: String
            let matches: [Match]
            var id: String { title }
        }
        struct Match: Decodable, Sendable, Identifiable {
            let fixtureId: Int
            let time: String
            let home: Side
            let away: Side
            var id: Int { fixtureId }
        }
        struct Side: Decodable, Sendable, Hashable {
            let clubId: Int
            let name: String
            /// "Home", "Used R2", "Saved"…
            let note: String
            let available: Bool
            let saved: Bool
            let line: String
        }
        let roundId: String
        /// Goes back with the pick, so a change made elsewhere is noticed.
        let revision: Int
        let notes: [Notice]
        let saved: Saved?
        let deadline: String
        let footnote: String
        let days: [Day]

        /// The club in that match, while it can still be picked.
        func side(for choice: Choice) -> Side? {
            guard let match = days.lazy.flatMap(\.matches).first(where: { $0.fixtureId == choice.fixtureId }) else { return nil }
            return [match.home, match.away].first { $0.clubId == choice.clubId && $0.available }
        }
    }

    /// A club in one match: it may play twice in a round.
    struct Choice: Hashable, Sendable {
        let clubId: Int
        let fixtureId: Int
    }

    struct Selection: Decodable, Sendable {
        let name: String?
        let line: String?
        let result: String?
        let why: String
    }

    struct Matches: Decodable, Sendable {
        struct Row: Decodable, Sendable, Identifiable {
            let id: Int
            let home: String
            let away: String
            let score: String
            let note: String?
        }
        let title: String
        let note: String
        let rows: [Row]
        let footnote: String?
    }

    struct Standings: Decodable, Sendable {
        struct Row: Decodable, Sendable, Identifiable {
            let entryId: String
            let name: String
            let mine: Bool
            let stillIn: Bool
            let out: Bool
            let status: String
            let pick: String?
            var id: String { entryId }

            private enum CodingKeys: String, CodingKey {
                case entryId, name, mine, out, status, pick
                case stillIn = "in"
            }
        }
        let note: String
        let rows: [Row]
    }

    struct Round: Decodable, Sendable, Identifiable {
        let id: String
        let title: String
        let text: String
    }

    struct Competition: Decodable, Sendable, Identifiable {
        let id: String
        let name: String
        let detail: String
    }

    struct Rules: Decodable, Sendable {
        struct Group: Decodable, Sendable, Identifiable {
            let title: String
            let items: [String]
            var id: String { title }
        }
        let summary: String
        let sentences: [String]
        let description: String?
        let prizeNote: String?
        let prizeDisclaimer: String
        let groups: [Group]
    }

    struct Emails: Decodable, Sendable {
        let on: Bool
        let hint: String
    }

    struct Web: Decodable, Sendable {
        let url: String
        let text: String
    }

    /// One player's rounds.
    struct History: Decodable, Sendable {
        let rounds: [Round]
    }

    // MARK: Requests

    struct InviteBody: Encodable, Sendable { let invite: String }

    struct JoinBody: Encodable, Sendable {
        let invite: String
        let alias: String
        let emailReminders: Bool
    }

    struct PickBody: Encodable, Sendable {
        let roundId: String
        let clubId: Int
        let fixtureId: Int
        let revision: Int
        /// Lowercase, one per choice, so a retry after a lost answer isn't a second pick.
        let requestKey: String
    }

    /// A small change to your own membership. Fields that don't apply are left out.
    struct LeagueAction: Encodable, Sendable {
        let type: String
        var on: Bool?

        static let enter = Self(type: "enter")
        static func emails(_ on: Bool) -> Self { Self(type: "emails", on: on) }
    }
}
