import Foundation
import Testing
@testable import FPLToolkit

private final class ReviewBundleToken {}

/// Team review and Ask. The fixture is written by hand to the server's shapes, with made-up players.
struct ReviewTests {
    @Test func status() throws {
        let s = try fixture()
        let review = try #require(s.review)
        #expect(s.gameweek == 18 && s.state == ReviewState(label: "New relevant information", tone: .warn))
        #expect(review.narration?.holdCase == "Holding keeps two transfers.")
        #expect(review.findings?.captaincy.ranking.first?.haul == 0.24)
        #expect(review.findings?.availability.first?.playerId == 2)
        #expect(TeamReviewBody.outlook(try #require(review.findings?.outlook), gw: 18)
            == "Expected GW18 points: 58.3 with the best eleven and captain, 55.1 as set.")
        // From the squad, then from the players map, then a plain fallback.
        #expect([1, 3, 9].map(s.name) == ["Alpha", "Charlie", "Player 9"])
        // A failed follow-up doesn't count.
        #expect(s.followUpsLeft == 2)
    }

    @Test func asks() throws {
        let s = try fixture()
        #expect(s.asks[0].results?.options?.first?.inName == "Charlie" && s.asks[0].results?.players.isEmpty == true)
        #expect(AskCard.points(try #require(s.asks[1].results?.players.first)) == "22.4 pts over 5 GWs")
        #expect(TeamReviewView.left(s.allowance, "review", gw: 18) == "This gameweek's free review is used.")
        #expect(TeamReviewView.left(s.askAllowance, "question", gw: 18) == "2 free questions left for GW18.")
    }

    @Test func beforeAnyPlan() throws {
        let json = #"{"gameweek":18,"subject":null,"review":null,"changes":[],"followUps":[],"followUpLimit":3,"recap":null,"allowance":null,"askAllowance":null,"asks":[],"presets":[]}"#
        let s = try APIClient.decode(ReviewStatus.self, from: Data(json.utf8))
        #expect(s.review == nil && s.allowance == nil && s.suggestedQuestions == nil)
    }

    /// The same attempt keeps its id, so a retry can't use the allowance twice.
    @Test func requestIds() {
        var pending = PendingRequest()
        let first = pending.id(for: "gw18")
        #expect(pending.id(for: "gw18") == first && UUID(uuidString: first) != nil)
        #expect(pending.id(for: "gw19") != first)
        pending.finish()
        #expect(pending.id(for: "gw18") != first)
        #expect(PendingRequest.outcomeUnknown(.timedOut) && PendingRequest.outcomeUnknown(.offline))
        #expect(!PendingRequest.outcomeUnknown(.server(code: .allowanceUsed, message: "", retryable: false)))
    }

    @Test func errors() throws {
        let json = #"{"error":{"code":"allowance_used","message":"This gameweek's free review is used.","retryable":false}}"#
        let body = try APIClient.decode(ErrorEnvelope.self, from: Data(json.utf8)).error
        let copy = ReviewModel.copy(.server(code: body.code, message: body.message, retryable: body.retryable))
        #expect(copy.title == "None left for this gameweek" && copy.message == body.message && !copy.canRetry)
    }

    @Test func requestBodyLeavesOutTheUnusedField() throws {
        let request = ReviewAskRequest(draftId: "d", gw: 18, requestId: "r", question: nil, preset: "captain")
        let text = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        #expect(text.contains("captain") && !text.contains("question"))
    }

    private func fixture() throws -> ReviewStatus {
        let url = try #require(Bundle(for: ReviewBundleToken.self).url(forResource: "review-status", withExtension: "json"))
        return try APIClient.decode(Envelope<ReviewStatus>.self, from: Data(contentsOf: url)).data
    }
}

/// The league leverage, match odds and DEFCON additions.
struct ReleaseOneTests {
    @Test func swings() throws {
        let json = #"{"kind":"projected","gameweek":18,"total":3.4,"shared":{"count":6,"points":21.5},"rows":[{"playerId":1,"leverage":1.4,"points":6.2,"swing":8.7,"group":"mine"},{"playerId":2,"leverage":-0.62,"points":5,"swing":-3.1,"group":"theirs"}]}"#
        let swing = try APIClient.decode(LeagueSwing.self, from: Data(json.utf8))
        #expect(LeagueLeverageSection.pickerLabel(swing) == "GW18 projected")
        #expect(swing.rows.map { LeagueLeverageSection.signed($0.swing) } == ["+8.7", "−3.1"])
        #expect(LeagueLeverageSection.signed(-0.62, digits: 2) == "−0.62" && LeagueLeverageSection.signed(-0.04) == "0.0")
        #expect(LeagueLeverageSection.plain(5) == "5" && LeagueLeverageSection.plain(6.2) == "6.2")
    }

    /// A server without the additions still decodes (the saved live response).
    @Test func olderLeagueServer() throws {
        let url = try #require(Bundle(for: ReviewBundleToken.self).url(forResource: "league-players-783382", withExtension: "json"))
        let data = try APIClient.decode(Envelope<LeaguePlayers>.self, from: Data(contentsOf: url)).data
        #expect(data.swings == nil && data.bands == nil)
    }

    /// A connected team is never told to connect one, even when FPL can't be read.
    @Test func emptyLeagueSections() {
        let connected = [LeagueNotice.leverage(served: true, connected: true), LeagueNotice.rivals(connected: true),
                         LeagueNotice.personal(connected: true), LeagueNotice.opportunities(connected: true)]
        #expect(connected.allSatisfy { !$0.contains("Connect") })
        #expect(LeagueNotice.leverage(served: true, connected: false).contains("Connect your FPL team"))
        #expect(!LeagueNotice.leverage(served: false, connected: false).contains("Connect"))
    }

    @Test func oddsMovement() {
        #expect(OddsChance.movement(from: 0.41, to: 0.45) == "↑4" && OddsChance.movement(from: nil, to: 0.45) == nil)
        #expect(OddsChance.spokenMovement("↓3") == "down 3 points")
    }

    @Test func defconReturns() throws {
        let json = #"{"points":42,"goals":1,"assists":2,"xgi":"3.1","xgiPer90":"0.40","expectedPoints":"39.5","vsExpected":"+2.5","sources":[{"key":"defcon","label":"DEFCON","points":12},{"key":"deductions","label":"Deductions","points":-3}]}"#
        let r = try APIClient.decode(Defcon.Returns.self, from: Data(json.utf8))
        #expect(DefconView.returnsLines(r) == ["42 pts · 1 goal · 2 assists · xGI 3.1 (0.40/90)", "Expected 39.5 pts · +2.5 against expected"])
        #expect(DefconView.sourceChips(r) == [RowChip(text: "DEFCON 12"), RowChip(text: "Deductions −3", tone: .down)])
        let repo = ResearchRepository(client: .production, cache: .shared)
        #expect(repo.defcon(position: nil, minStarts: 1, maxPrice: 0, minHitRate: 0.6, sort: "xpts", mapPosition: nil, mapMinStarts: 1)
            .query.map(\.description) == ["minHitRate=0.6", "sort=xpts"])
    }
}
