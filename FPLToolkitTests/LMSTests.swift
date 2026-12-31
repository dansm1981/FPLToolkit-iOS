import Foundation
import Testing
@testable import FPLToolkit

/// Last Man Standing: every answer the server gives, captured from its own tests, and what the app
/// sends back.
struct LMSTests {
    @Test func leaguesAndInvite() throws {
        let card = try #require(fixture("leagues", as: LMS.Leagues.self).active.first)
        #expect(card.needsPick && card.deadline != nil)
        let invite = try fixture("invite", as: LMS.Invite.self)
        #expect(invite.open && invite.leagueId == nil && !invite.sentences.isEmpty)
    }

    @Test func pickingStartsWithNothingSaved() throws {
        let league = try fixture("picking", as: LMS.League.self)
        let picking = try #require(league.picking)
        #expect(picking.saved == nil && picking.revision == 0 && !picking.notes.isEmpty)
        #expect(picking.days.flatMap(\.matches).count == 10)
        #expect(league.selection == nil && league.matches == nil && league.message == nil)
        // Nobody's club is in the standings before the deadline.
        #expect(league.standings.rows.allSatisfy { $0.pick == nil })
    }

    @Test func aSavedPickIsMarkedInItsMatch() throws {
        let picking = try #require(fixture("picked", as: LMS.League.self).picking)
        let saved = try #require(picking.saved)
        let side = try #require(picking.side(for: .init(clubId: saved.clubId, fixtureId: saved.fixtureId)))
        #expect(side.saved && side.name == saved.name && picking.revision > 0)
    }

    /// A used club, or a club in someone else's match, can't be chosen.
    @Test func onlyAvailableClubsCanBeChosen() throws {
        let picking = try #require(fixture("round-two", as: LMS.League.self).picking)
        let matches = picking.days.flatMap(\.matches)
        let used = try #require(matches.first { !$0.home.available || !$0.away.available })
        let club = used.home.available ? used.away : used.home
        #expect(club.note.hasPrefix("Used"))
        #expect(picking.side(for: .init(clubId: club.clubId, fixtureId: used.fixtureId)) == nil)
        #expect(picking.side(for: .init(clubId: matches[0].home.clubId, fixtureId: matches[1].fixtureId)) == nil)
    }

    @Test func afterTheDeadline() throws {
        let locked = try fixture("locked", as: LMS.League.self)
        #expect(locked.picking == nil && locked.selection?.name != nil && locked.matches?.rows.count == 10)
        let out = try fixture("out", as: LMS.League.self)
        #expect(out.picking == nil && out.standings.rows.contains { $0.mine && $0.out })
        let result = try fixture("result", as: LMS.League.self)
        #expect(result.message?.title.isEmpty == false && result.emails == nil)
        #expect(try !fixture("history", as: LMS.History.self).rounds.isEmpty)
    }

    @Test func requestsSendOnlyTheirOwnFields() throws {
        #expect(try Set(object(LMS.LeagueAction.enter).keys) == ["type"])
        #expect(try Set(object(LMS.LeagueAction.emails(false)).keys) == ["type", "on"])
        let pick = LMS.PickBody(roundId: "r", clubId: 1, fixtureId: 2, revision: 0, requestKey: "k")
        #expect(try Set(object(pick).keys) == ["roundId", "clubId", "fixtureId", "revision", "requestKey"])
    }

    @Test func aPickChangedElsewhereIsItsOwnError() throws {
        let json = #"{"error":{"code":"pick_conflict","message":"Your pick was changed somewhere else.","retryable":false}}"#
        let error = try APIClient.decode(ErrorEnvelope.self, from: Data(json.utf8)).error
        #expect(error.code == .pickConflict)
    }

    /// An opened invite outlives the app, so signing in can carry on with it; a reset forgets it.
    @MainActor @Test func inviteIsKeptUntilAnswered() throws {
        let defaults = try #require(UserDefaults(suiteName: "lms-\(UUID().uuidString)"))
        let repository = LMSRepository(session: DeviceSession(client: .production))
        let invite = try fixture("invite", as: LMS.Invite.self)
        LMSStore(repository: repository, defaults: defaults).keep(invite)
        let reopened = LMSStore(repository: repository, defaults: defaults)
        #expect(reopened.pending == .init(sealed: invite.invite, league: invite.name))
        reopened.reset()
        #expect(LMSStore(repository: repository, defaults: defaults).pending == nil)
    }

    private func object(_ body: some Encodable) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])
    }

    private func fixture<T: Decodable & Sendable>(_ name: String, as type: T.Type) throws -> T {
        let bundle = Bundle(for: LMSBundleToken.self)
        let url = try #require(bundle.url(forResource: "lms-\(name)", withExtension: "json", subdirectory: "api-v1")
            ?? bundle.url(forResource: "lms-\(name)", withExtension: "json"))
        return try APIClient.decode(Envelope<T>.self, from: Data(contentsOf: url)).data
    }
}

private final class LMSBundleToken {}
