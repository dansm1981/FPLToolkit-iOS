import Foundation
import Testing
@testable import FPLToolkit

struct TeamNewsTests {
    /// The v1 shape since happy-backend-pal#97 (camelCase keys, `counts.reported`, `sources`).
    @Test func decodesTheV1Payload() throws {
        let json = """
        {"gameweek": 6, "deadline": "2026-10-10T10:00:00+00:00", "readAt": null, "since": "2026-10-06T08:00:00.000Z",
         "sources": [{"name": "theguardian.com", "articles": 2, "claims": 1}],
         "counts": {"claims": 1, "reported": 1, "flagged": 3, "clubs": 1},
         "clubs": [{"clubId": 1, "name": "Arsenal", "shortName": "ARS", "reported": 1, "flagged": 0,
           "players": [{"playerId": 7, "webName": "Saka", "position": 3, "nowCost": 100, "ownedPct": 45.3,
             "fplStatus": "d", "fplChance": 75, "fplNews": "Knock - 75% chance of playing", "fplNewsAdded": null,
             "fplEffect": "75% available", "claims": [{"id": "c1", "claim": "fit", "basis": "implied", "label": "Fit", "tone": "good",
             "quote": "Bukayo trained today", "sourceName": "theguardian.com", "sourceUrl": "https://example.com",
             "observedAt": "2026-10-09T13:05:12.123456+00:00", "effect": "100% available for GW6"}]}]}]}
        """
        let page = try APIClient.decode(TeamNewsPage.self, from: Data(json.utf8))
        let player = try #require(page.clubs.first?.players.first)
        #expect(player.id == 7)
        #expect(page.clubs.first?.id == 1)
        #expect(player.claims.first?.effect == "100% available for GW6")
        #expect(player.claims.first?.basis == "implied")
        #expect(TeamNewsText.summary(page) == "GW6 · 1 claim about 1 player · 3 flagged by FPL")
        #expect(TeamNewsText.playerLine(player) == "MID · £10.0m · 45.3% owned")
        #expect(TeamNewsText.sources(page) == "Read from theguardian.com.")
        #expect(TeamNewsText.when("2026-10-09T13:05:12.123456+00:00") != "2026-10-09T13:05:12.123456+00:00")
    }

    /// Production's answer on 31 Oct 2026 (two clubs kept), inside the v1 envelope.
    @Test func decodesTheProductionFixture() throws {
        let bundle = Bundle(for: TeamNewsBundleToken.self)
        let url = try #require(
            bundle.url(forResource: "team-news", withExtension: "json")
                ?? bundle.url(forResource: "team-news", withExtension: "json", subdirectory: "api-v1"),
            "fixture team-news.json is not in the test bundle")
        let page = try APIClient.decode(Envelope<TeamNewsPage>.self, from: Data(contentsOf: url)).data
        #expect(page.gameweek == 9)
        #expect(page.counts.reported == 127)
        #expect(page.clubs.map(\.name) == ["Arsenal", "Aston Villa"])
        let saka = try #require(page.clubs.first?.players.first)
        #expect(saka.webName == "Saka")
        #expect(saka.fplStatus == "i")
        #expect(saka.claims.count == 3)
        #expect(TeamNewsText.playerLine(saka) == "MID · £9.5m · 7.1% owned")
        #expect(TeamNewsText.sources(page) == "Read from theguardian.com, skysports.com and bbc.co.uk.")
        #expect(TeamNewsText.summary(page).hasPrefix("GW9 · 165 claims about 127 players"))
    }

    @Test func playerLineLeavesOutWhatIsMissing() {
        let json = """
        {"playerId": 1, "webName": "X", "position": null, "nowCost": null, "ownedPct": null, "fplStatus": null,
         "fplChance": null, "fplNews": null, "fplEffect": "", "claims": []}
        """
        let player = try? APIClient.decode(TeamNewsPage.Player.self, from: Data(json.utf8))
        #expect(player.map(TeamNewsText.playerLine) == "")
    }
}

private final class TeamNewsBundleToken {}
