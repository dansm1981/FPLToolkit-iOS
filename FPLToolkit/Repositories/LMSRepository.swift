import Foundation
import Observation

/// Last Man Standing (docs/mobile-lms-api.md in happy-backend-pal). Needs a connection: picks and
/// deadlines are never shown from a saved copy.
struct LMSRepository: Sendable {
    let session: DeviceSession

    func leagues() async throws -> LMS.Leagues { try await call("GET", "leagues") }

    /// Reads a code or a link; works signed out.
    func openInvite(_ text: String) async throws -> LMS.Invite {
        try await call("POST", "invite", body: LMS.InviteBody(invite: text))
    }

    /// Opens an invite again from its sealed copy.
    func reopenInvite(_ sealed: String) async throws -> LMS.Invite {
        try await call("PUT", "invite", body: LMS.InviteBody(invite: sealed))
    }

    func join(_ body: LMS.JoinBody) async throws -> String {
        let joined: LMS.LeagueRef = try await call("POST", "join", body: body)
        return joined.leagueId
    }

    func league(_ id: String, competition: String?) async throws -> LMS.League {
        try await call("GET", "leagues/\(id)", query: competition.map { [URLQueryItem(name: "competition", value: $0)] } ?? [])
    }

    func act(_ id: String, _ action: LMS.LeagueAction) async throws -> LMS.League {
        try await call("POST", "leagues/\(id)/actions", body: action)
    }

    /// Saves the pick; answers with the league as it now is.
    func pick(_ id: String, _ body: LMS.PickBody) async throws -> LMS.League {
        try await call("PUT", "leagues/\(id)/pick", body: body)
    }

    func history(entry: String) async throws -> LMS.History { try await call("GET", "entries/\(entry)") }

    private func call<T: Decodable & Sendable>(
        _ method: String, _ path: String, query: [URLQueryItem] = [], body: (any Encodable & Sendable)? = nil
    ) async throws -> T {
        try await session.send(method, "lms/\(path)", query: query, body: body, as: T.self).envelope.data
    }
}

/// Your Last Man Standing leagues, and an invite you opened but haven't answered.
@MainActor
@Observable
final class LMSStore {
    /// Kept so that signing in, or leaving the app, doesn't lose the invite. The server's sealed
    /// copy, never the code or the link.
    struct PendingInvite: Codable, Equatable {
        let sealed: String
        let league: String
    }

    let repository: LMSRepository
    private(set) var leagues: LMS.Leagues?
    private(set) var error: APIError?
    private(set) var pending: PendingInvite?
    private let defaults: UserDefaults
    private static let pendingKey = "lms.pendingInvite"

    init(repository: LMSRepository, defaults: UserDefaults = .standard) {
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

    func keep(_ invite: LMS.Invite) {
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
