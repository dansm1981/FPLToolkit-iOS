import Foundation
import Testing
@testable import FPLToolkit

/// Reporting and blocking names other people chose (App Review 1.2).
struct GameSafetyTests {
    @Test func maskHidesWholeNamesOnly() {
        let mask = NameMask(names: ["Sam", "Sam B", "a.b"])
        #expect(mask("Sam · Hand 2") == "Blocked player · Hand 2")
        #expect(mask("Sam B and Samuel") == "Blocked player and Samuel")
        #expect(mask("axb, a.b") == "axb, Blocked player")
        #expect(NameMask()("Sam") == "Sam")
    }

    @MainActor @Test func blockedNamesAreKeptPerLeague() throws {
        let suite = "game-safety-tests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = BlockedNames(defaults: defaults)
        store.set("Sam", in: "one", blocked: true)
        #expect(BlockedNames(defaults: defaults).names(in: "one") == ["Sam"])
        #expect(store.names(in: "two").isEmpty)
        store.set("Sam", in: "one", blocked: false)
        #expect(BlockedNames(defaults: defaults).byLeague.isEmpty)
    }

    @Test func reportsNameTheLeagueAndPerson() throws {
        let url = try #require(GameReportButton.url(game: .lastManStanding, league: "A & B", name: "Sam"))
        #expect(url.absoluteString.hasPrefix("mailto:info@fpltoolkit.co.uk?subject=Report"))
        let body = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.last?.value)
        #expect(body.contains("League: A & B") && body.contains("Name: Sam"))
    }
}
