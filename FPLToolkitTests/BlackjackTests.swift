import Foundation
import Testing
@testable import FPLToolkit

/// Football Blackjack (happy-backend-pal#126): every answer the server gives, captured from its
/// own tests, and what the app sends back.
struct BlackjackTests {
    @Test func leagues() throws {
        let leagues = try fixture("leagues", as: Blackjack.Leagues.self)
        let card = try #require(leagues.active.first)
        #expect(card.name == "Saturday Club" && card.canManage && !card.needsHand)
        #expect(leagues.past.isEmpty)
    }

    @Test func inviteAndStart() throws {
        let invite = try fixture("invite", as: Blackjack.Invite.self)
        #expect(invite.open && invite.leagueId == nil && !invite.sentences.isEmpty)
        let start = try fixture("start", as: Blackjack.Start.self)
        #expect(start.closed == nil)
        // The first deadline is the first kick-off, sent as null.
        #expect(start.seasons.first?.deadlines.first?.cutoffAt == nil)
        #expect(start.seasons.first?.deadlines.count == 5)
        // Every question's standard answer is one of its choices, or its menu would start empty.
        #expect(start.rules.allSatisfy { q in q.choices.contains { $0.id == q.standard } })
    }

    @Test func enteringShowsOnlyYourHands() throws {
        let league = try fixture("entering", as: Blackjack.League.self)
        #expect(league.phase == .entering && league.played == nil && league.weekEveryone == nil)
        #expect(league.entering?.hands.first?.accepted == true && league.entering?.nextHandNo == 2)
        #expect(league.tableMessage != nil)
    }

    @Test(arguments: ["demo", "live", "final"])
    func played(name: String) throws {
        let league = try fixture(name, as: Blackjack.League.self)
        let played = try #require(league.played)
        #expect(league.phase == .played && league.entering == nil && league.tableMessage == nil)
        #expect(!played.rows.isEmpty && played.rows.allSatisfy { $0.picks.count == 4 })
        #expect(played.figures.count == 6)
    }

    @Test func pickerSaysWhoFits() throws {
        #expect(try !fixture("picker", as: Blackjack.Picker.self).players.isEmpty)
        let check = try fixture("check", as: Blackjack.Check.self)
        let first = try #require(check.players.first)
        // A chosen player can't be added again, but giving up his place frees it.
        #expect(check.reason(first, swapping: nil) != nil)
        #expect(check.reason(first, swapping: first) == nil)
        #expect(try !fixture("receipt", as: Blackjack.Receipt.self).receipt.isEmpty)
    }

    @Test func manage() throws {
        let manage = try fixture("manage", as: Blackjack.Manage.self)
        #expect(manage.owner && manage.invite?.code.isEmpty == false)
        #expect(manage.members.last?.actions == [.offerAdmin, .remove, .block])
    }

    @Test func unknownValuesFallBack() throws {
        #expect(try JSONDecoder().decode([Blackjack.Tone].self, from: Data(#"["new"]"#.utf8)) == [.info])
        #expect(try JSONDecoder().decode([Blackjack.Accent].self, from: Data(#"["pink"]"#.utf8)) == [.green])
        #expect(try JSONDecoder().decode([Blackjack.League.Phase].self, from: Data(#"["new"]"#.utf8)) == [.unknown])
        #expect(try JSONDecoder().decode([Blackjack.Manage.MemberAction].self, from: Data(#"["new"]"#.utf8)) == [.unknown])
    }

    /// The server refuses a new league without `cutoffAt`, even when it's the first kick-off.
    @Test func createSendsTheFirstKickOffAsNull() throws {
        let body = Blackjack.CreateBody(
            requestKey: UUID(), season: "2027-28", name: "Friday Club", alias: "Alex", playing: true, description: "",
            prizeNote: "", emailReminders: false, accent: "green", cutoffAt: nil, rules: ["handLimit": "2"])
        let json = try object(body)
        #expect(json["cutoffAt"] is NSNull && json.count == 11)
        #expect(json["rules"] as? [String: String] == ["handLimit": "2"])
    }

    /// Fields that don't apply are left out: the server refuses ones it doesn't expect.
    @Test func actionsSendOnlyTheirOwnFields() throws {
        #expect(try Set(object(Blackjack.LeagueAction.emails(false)).keys) == ["type", "on"])
        #expect(try Set(object(Blackjack.LeagueAction.withdraw(handId: "h")).keys) == ["type", "handId"])
        #expect(try Set(object(Blackjack.ManageAction.closeJoining).keys) == ["type", "action"])
        #expect(try Set(object(Blackjack.ManageAction.member("m", .remove, reason: "Left")).keys)
            == ["type", "action", "memberId", "reason"])
        #expect(try Set(object(Blackjack.ManageAction.publish(.init(editionId: "e", version: 3))).keys)
            == ["type", "editionId", "version"])
    }

    /// No account is not the same as an unknown device, which would register the phone again.
    @Test func signInNeededIsItsOwnError() throws {
        let json = #"{"error":{"code":"sign_in_required","message":"Sign in to use your leagues.","retryable":false}}"#
        let error = try APIClient.decode(ErrorEnvelope.self, from: Data(json.utf8)).error
        #expect(error.code == .signInRequired)
        let copy = ErrorCopy(APIError.server(code: error.code, message: error.message, retryable: error.retryable))
        #expect(!copy.canRetry && copy.message == "Sign in to use your leagues.")
    }

    /// An opened invite outlives the app, so signing in can carry on with it; a reset forgets it.
    @MainActor @Test func inviteIsKeptUntilAnswered() throws {
        let defaults = try #require(UserDefaults(suiteName: "blackjack-\(UUID().uuidString)"))
        let repository = BlackjackRepository(session: DeviceSession(client: .production, defaults: defaults))
        let invite = try fixture("invite", as: Blackjack.Invite.self)
        BlackjackStore(repository: repository, defaults: defaults).keep(invite)
        let reopened = BlackjackStore(repository: repository, defaults: defaults)
        #expect(reopened.pending == .init(sealed: invite.invite, league: invite.name))
        reopened.reset()
        #expect(BlackjackStore(repository: repository, defaults: defaults).pending == nil)
    }

    private func object(_ body: some Encodable) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])
    }

    private func fixture<T: Decodable & Sendable>(_ name: String, as type: T.Type) throws -> T {
        let bundle = Bundle(for: BlackjackBundleToken.self)
        let url = try #require(bundle.url(forResource: "blackjack-\(name)", withExtension: "json", subdirectory: "api-v1")
            ?? bundle.url(forResource: "blackjack-\(name)", withExtension: "json"))
        return try APIClient.decode(Envelope<T>.self, from: Data(contentsOf: url)).data
    }
}

private final class BlackjackBundleToken {}
