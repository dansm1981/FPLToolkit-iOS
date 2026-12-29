import Foundation
import Observation

/// Signing in to an FPL Toolkit account from the app. Blackjack leagues belong to that account, so
/// the game stays hidden until the app's shared sign-in is built and sets this to true.
enum AccountSignIn {
    static let isAvailable = false
}

/// Football Blackjack (docs/mobile-blackjack-api.md in happy-backend-pal). Needs a connection:
/// hands and deadlines are never shown from a saved copy.
struct BlackjackRepository: Sendable {
    let session: DeviceSession

    func example() async throws -> Blackjack.League { try await call("GET", "demo") }

    func leagues() async throws -> Blackjack.Leagues { try await call("GET", "leagues") }

    func start() async throws -> Blackjack.Start { try await call("GET", "start") }

    func create(_ body: Blackjack.CreateBody) async throws -> String {
        let made: Blackjack.LeagueRef = try await call("POST", "leagues", body: body)
        return made.leagueId
    }

    /// Reads a code or a link; works signed out.
    func openInvite(_ text: String) async throws -> Blackjack.Invite {
        try await call("POST", "invite", body: Blackjack.InviteBody(invite: text))
    }

    /// Opens an invite again from its sealed copy.
    func reopenInvite(_ sealed: String) async throws -> Blackjack.Invite {
        try await call("PUT", "invite", body: Blackjack.InviteBody(invite: sealed))
    }

    func join(_ body: Blackjack.JoinBody) async throws -> String {
        let joined: Blackjack.LeagueRef = try await call("POST", "join", body: body)
        return joined.leagueId
    }

    func league(_ id: String, season: String?) async throws -> Blackjack.League {
        try await call("GET", "leagues/\(id)", query: season.map { [URLQueryItem(name: "season", value: $0)] } ?? [])
    }

    func act(_ id: String, _ action: Blackjack.LeagueAction) async throws -> Blackjack.League {
        try await call("POST", "leagues/\(id)/actions", body: action)
    }

    func picker(_ id: String, hand: Int) async throws -> Blackjack.Picker {
        try await call("GET", "leagues/\(id)/hands/\(hand)")
    }

    /// Keeps the draft and answers with what the rules make of it.
    func saveDraft(_ id: String, hand: Int, players: [Int]) async throws -> Blackjack.Check {
        try await call("PUT", "leagues/\(id)/hands/\(hand)", body: Blackjack.DraftBody(players: players))
    }

    func submit(_ id: String, hand: Int, _ body: Blackjack.SubmitBody) async throws -> Blackjack.Receipt {
        try await call("POST", "leagues/\(id)/hands/\(hand)", body: body)
    }

    func manage(_ id: String) async throws -> Blackjack.Manage { try await call("GET", "leagues/\(id)/manage") }

    func manage(_ id: String, _ action: Blackjack.ManageAction) async throws -> Blackjack.Manage {
        try await call("POST", "leagues/\(id)/manage", body: action)
    }

    private func call<T: Decodable & Sendable>(
        _ method: String, _ path: String, query: [URLQueryItem] = [], body: (any Encodable & Sendable)? = nil
    ) async throws -> T {
        try await session.send(method, "blackjack/\(path)", query: query, body: body, as: T.self).envelope.data
    }
}

/// Your Blackjack leagues, and an invite you opened but haven't answered.
@MainActor
@Observable
final class BlackjackStore {
    /// Kept so that signing in, or leaving the app, doesn't lose the invite. The server's sealed
    /// copy, never the code or the link.
    struct PendingInvite: Codable, Equatable {
        let sealed: String
        let league: String
    }

    let repository: BlackjackRepository
    private(set) var leagues: Blackjack.Leagues?
    private(set) var error: APIError?
    private(set) var pending: PendingInvite?
    private let defaults: UserDefaults
    private static let pendingKey = "blackjack.pendingInvite"

    init(repository: BlackjackRepository, defaults: UserDefaults = .standard) {
        self.repository = repository
        self.defaults = defaults
        self.pending = defaults.data(forKey: Self.pendingKey)
            .flatMap { try? JSONDecoder().decode(PendingInvite.self, from: $0) }
    }

    func load() async {
        do {
            leagues = try await repository.leagues()
            error = nil
        } catch let error as APIError {
            self.error = error
            // Someone else's leagues must not stay up after signing out.
            if error.code == .signInRequired { leagues = nil }
        } catch {}
    }

    func keep(_ invite: Blackjack.Invite) {
        setPending(PendingInvite(sealed: invite.invite, league: invite.name))
    }

    func clearPending() { setPending(nil) }

    func reset() {
        leagues = nil
        error = nil
        setPending(nil)
    }

    private func setPending(_ value: PendingInvite?) {
        pending = value
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: Self.pendingKey)
        } else {
            defaults.removeObject(forKey: Self.pendingKey)
        }
    }
}
