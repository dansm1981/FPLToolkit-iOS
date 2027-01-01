import Foundation
import Testing
@testable import FPLToolkit

struct TeamIDInputTests {
    @Test(arguments: [
        ("1234567", 1234567),
        ("  71191 \n", 71191),
        ("https://fantasy.premierleague.com/entry/3612045/event/5", 3612045),
        ("fantasy.premierleague.com/entry/895045/history", 895045),
    ])
    func parses(input: String, expected: Int) {
        #expect(TeamIDInput.parse(input) == expected)
    }

    @Test(arguments: ["", "   ", "abc", "12a34", "https://fantasy.premierleague.com/leagues"])
    func rejects(input: String) {
        #expect(TeamIDInput.parse(input) == nil)
    }
}

struct ErrorCopyTests {
    @Test func invalidIdIsNotFPLDown() {
        let invalid = ErrorCopy(.server(code: .invalidEntryId, message: "", retryable: false))
        let notFound = ErrorCopy(.server(code: .entryNotFound, message: "", retryable: false))
        let down = ErrorCopy(.server(code: .upstreamUnavailable, message: "", retryable: true))
        #expect(!invalid.canRetry)
        #expect(!notFound.canRetry)
        #expect(down.canRetry)
        #expect(down.message.contains("doesn't mean your ID is wrong"))
        #expect(Set([invalid.title, notFound.title, down.title]).count == 3)
    }

    @Test func aFailedSaveDoesntTalkOfLoading() {
        for code in [APIErrorCode.internal, .dataUnavailable, .upstreamUnavailable, .rateLimited] {
            let copy = ErrorCopy(saving: .server(code: code, message: "", retryable: true))
            #expect(copy.title == "We couldn't save that just now")
            #expect(copy.canRetry)
        }
        // The server's reason still shows when it refuses the change.
        #expect(ErrorCopy(saving: .server(code: .invalidAction, message: "No projections yet.", retryable: false)).message == "No projections yet.")
        #expect(ErrorCopy(saving: .offline) == ErrorCopy(.offline))
    }
}
