import Foundation
import Observation

struct AccountRepository: Sendable {
    let session: DeviceSession

    func current() async throws -> Account.Details? {
        try await call("GET", "account", as: Account.Current.self).account
    }

    func signIn(_ proof: Account.Proof, connecting apple: Account.AppleProof?) async throws -> Account.Answer {
        try await call("POST", "account/sign-in", body: Account.SignInBody(proof: proof, connectApple: apple))
    }

    func signUp(email: String, password: String) async throws -> Account.Answer {
        try await call("POST", "account/sign-up", body: Account.EmailBody(email: email, password: password))
    }

    func sendPasswordLink(to email: String) async throws -> String {
        try await call("POST", "account/password-reset", body: Account.EmailBody(email: email), as: Account.Notice.self).notice
    }

    func saveTeam(_ entryId: Int) async throws -> Account.Details? {
        try await call("PUT", "account", body: Account.TeamBody(entryId: entryId), as: Account.Current.self).account
    }

    func signOut() async throws {
        _ = try await call("POST", "account/sign-out", as: Account.Current.self)
    }

    /// The whole account, on the website too. Answers with anything left for the person to do.
    func delete() async throws -> String? {
        try await call("DELETE", "account", as: Account.Deleted.self).notice
    }

    private func call<T: Decodable & Sendable>(
        _ method: String, _ path: String, body: (any Encodable & Sendable)? = nil, as type: T.Type = T.self
    ) async throws -> T {
        try await session.send(method, path, body: body, as: T.self).envelope.data
    }
}

/// The FPL Toolkit account this iPhone is signed in to. The server decides; this is its last answer.
@MainActor
@Observable
final class AccountStore {
    let repository: AccountRepository
    private(set) var details: Account.Details?
    /// The account changed and the screens still show the old one's plans and leagues.
    private var needsRefresh = false
    private let onChange: @MainActor (_ signedIn: Bool) async -> Void

    init(repository: AccountRepository, onChange: @escaping @MainActor (_ signedIn: Bool) async -> Void = { _ in }) {
        self.repository = repository
        self.onChange = onChange
    }

    var isSignedIn: Bool { details != nil }

    /// Asks the server at launch and on coming back: the account may have been deleted on the website.
    func load() async {
        // Not `try?`: that makes "signed out" (nil) look the same as no answer.
        let latest: Account.Details?
        do { latest = try await repository.current() } catch { return }
        let wasSignedIn = isSignedIn
        details = latest
        if wasSignedIn && latest == nil { await onChange(false) }
    }

    /// The screens change once the sign-in sheet has closed (`refreshIfNeeded`), not under it.
    func signIn(_ proof: Account.Proof, connecting apple: Account.AppleProof?) async throws -> Account.Answer {
        take(try await repository.signIn(proof, connecting: apple))
    }

    func signUp(email: String, password: String) async throws -> Account.Answer {
        take(try await repository.signUp(email: email, password: password))
    }

    func saveTeam(_ entryId: Int) async throws {
        if let saved = try await repository.saveTeam(entryId) { details = saved }
    }

    func signOut() async throws {
        try await repository.signOut()
        clear()
        await onChange(false)
    }

    func delete() async throws -> String? {
        let notice = try await repository.delete()
        clear()
        await onChange(false)
        return notice
    }

    func refreshIfNeeded() async {
        guard needsRefresh else { return }
        needsRefresh = false
        await onChange(true)
    }

    func clear() {
        details = nil
        needsRefresh = false
    }

    private func take(_ answer: Account.Answer) -> Account.Answer {
        if answer.status == .signedIn, let account = answer.account {
            details = account
            needsRefresh = true
        }
        return answer
    }
}
