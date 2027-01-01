import UIKit
import XCTest

/// Not an audit: screenshots of the player tools only (best eleven, Free Hit teams, insights, the
/// screener, the comparison and the Elite 100's teams), and a list of what VoiceOver reads on each.
/// Skipped unless `TEST_RUNNER_toolsCapture=1`. Attachments are named `tNN-slug~PP`, then `-large`
/// from the subclass below, which runs the same tour at an accessibility text size.
/// `TEST_RUNNER_toolsBaseURL` points the app at another server. Never commit the screenshots.
@MainActor
class PlayerToolsCaptureTests: XCTestCase {
    /// Nil: the standard size.
    var textSize: String? { nil }
    private var suffix: String { textSize == nil ? "" : "-large" }

    private nonisolated func setting(_ key: String, default value: String) -> String {
        ProcessInfo.processInfo.environment[key] ?? value
    }

    override func setUpWithError() throws {
        let requested = setting("toolsCapture", default: "0") == "1"
        try XCTSkipUnless(requested, "Player tools capture runs only on request")
        continueAfterFailure = true
    }

    // MARK: - Screens

    func testT1Lineups() {
        let app = launch()
        app.tabBars.buttons["Projections"].tap()
        let best = button(app, "Best eleven")
        waitFor(best, "Best eleven link", timeout: 60)
        settle()
        capture(app, "t10-projections-links", pages: 1)
        best.tap()
        waitFor(text(app, "Starting eleven"), "Best eleven", timeout: 60)
        settle(2)
        capture(app, "t11-best-eleven", pages: 5)
        back(app)
        let freeHit = button(app, "Free Hit teams")
        waitFor(freeHit, "Free Hit link")
        freeHit.tap()
        waitFor(app.buttons["Team 2"].firstMatch, "Free Hit teams", timeout: 60)
        settle(2)
        capture(app, "t12-free-hit", pages: 7)
    }

    func testT2Insights() {
        let app = openResearch("Player insights")
        let list = app.staticTexts.matching(NSPredicate(format: "label MATCHES[c] '[0-9]+ players'")).firstMatch
        waitFor(list, "Players", timeout: 60)
        settle(2)
        capture(app, "t20-insights", pages: 2)
        toTop(app)

        let filters = button(app, "Filters")
        reveal(filters, in: app)
        filters.tap()
        waitFor(app.navigationBars["Filters"].firstMatch, "Filters")
        settle()
        capture(app, "t21-insights-filters", pages: 3)
        app.buttons["Done"].firstMatch.tap()
        settle()

        let figures = button(app, "Figures")
        reveal(figures, in: app)
        figures.tap()
        waitFor(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Figures'")).firstMatch, "Figures")
        settle()
        capture(app, "t22-insights-figures", pages: 2)
        app.buttons["Cancel"].firstMatch.tap()
        settle()

        let chart = button(app, "Chart: ")
        reveal(chart, in: app)
        chart.tap()
        button(app, "Price vs").tap()
        let plot = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart of '")).firstMatch
        waitFor(plot, "Chart", timeout: 30)
        reveal(plot, in: app)
        plot.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)).tap()
        settle()
        capture(app, "t23-insights-chart", pages: 2)
    }

    func testT3ScreenerAndCompare() {
        let app = openResearch("Player screener")
        let compare = button(app, "Compare the top")
        waitFor(compare, "Screener", timeout: 60)
        settle(2)
        capture(app, "t30-screener", pages: 2)
        toTop(app)
        let add = button(app, "Add filter")
        reveal(add, in: app)
        add.tap()
        waitFor(app.navigationBars["Add filter"].firstMatch, "Add filter")
        settle()
        capture(app, "t31-screener-filter", pages: 1)
        app.buttons["Cancel"].firstMatch.tap()
        settle()
        reveal(compare, in: app)
        compare.tap()
        waitFor(text(app, "Profile"), "Comparison", timeout: 60)
        settle(2)
        capture(app, "t32-compare-six", pages: 5)
    }

    func testT4EliteTeams() {
        let app = openResearch("Elite 100")
        let teams = button(app, "Elite 100 teams")
        waitFor(teams, "Elite home", timeout: 60)
        reveal(teams, in: app)
        teams.tap()
        waitFor(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Most bought'")).firstMatch, "Elite teams", timeout: 60)
        settle(2)
        capture(app, "t40-elite-teams", pages: 3)
        let team = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Overall rank'")).firstMatch
        reveal(team, in: app)
        team.tap()
        waitFor(text(app, "Starting eleven"), "One team", timeout: 60)
        settle(2)
        capture(app, "t41-elite-team", pages: 6)
    }

    // MARK: - Helpers

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-entryId", setting("toolsTeam", default: "71191")]
        let base = setting("toolsBaseURL", default: "")
        if !base.isEmpty { app.launchArguments += ["-apiBaseURL", base] }
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launch()
        return app
    }

    private func openResearch(_ title: String) -> XCUIApplication {
        let app = launch()
        app.tabBars.buttons["Research"].tap()
        waitFor(app.navigationBars["Research"].firstMatch, "Research hub")
        settle()
        let link = button(app, "\(title),")
        reveal(link, in: app)
        link.tap()
        return app
    }

    private func button(_ app: XCUIApplication, _ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    private func text(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
    }

    private func settle(_ seconds: TimeInterval = 1) { Thread.sleep(forTimeInterval: seconds) }

    private func waitFor(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 20) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(what) didn't appear")
    }

    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        settle()
    }

    private func toTop(_ app: XCUIApplication) {
        for _ in 0..<4 { drag(app, by: app.frame.height * 0.55, velocity: .fast) }
        settle()
    }

    /// Down the left margin, so nothing is tapped by accident.
    private func drag(_ app: XCUIApplication, by distance: CGFloat, velocity: XCUIGestureVelocity = .slow) {
        let height = app.frame.height
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 8, dy: distance > 0 ? height * 0.3 : height * 0.78))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
                    withVelocity: velocity, thenHoldForDuration: 0.2)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<20 {
            let bottom = app.frame.height - 110
            if element.exists {
                let frame = element.frame
                if frame.minY >= 110 && min(frame.maxY, frame.minY + 300) <= bottom && element.isHittable { return }
                let step = app.frame.midY - (frame.minY + min(frame.height, 300) / 2)
                drag(app, by: max(-380, min(380, step)))
            } else {
                drag(app, by: -380)
            }
            settle(0.3)
        }
    }

    /// The middle of the screenshot: no clock, no scroll bar and no see-through tab bar.
    private func content(of shot: XCUIScreenshot) -> Data? {
        guard let image = shot.image.cgImage else { return nil }
        let w = CGFloat(image.width), h = CGFloat(image.height)
        return image.cropping(to: CGRect(x: w * 0.05, y: h * 0.16, width: w * 0.88, height: h * 0.7))
            .flatMap { UIImage(cgImage: $0).pngData() }
    }

    /// A screenshot per screenful, until a drag moves nothing or `pages` screenshots, then what
    /// VoiceOver reads for every control on the screen.
    private func capture(_ app: XCUIApplication, _ name: String, pages: Int) {
        var previous: Data?
        for page in 1...pages {
            let shot = app.screenshot()
            let data = content(of: shot)
            if data != nil && data == previous { break }
            previous = data
            let image = XCTAttachment(screenshot: shot)
            image.name = String(format: "%@%@~%02d", name, suffix, page)
            image.lifetime = .keepAlways
            add(image)
            if page < pages {
                drag(app, by: -app.frame.height * 0.55)
                settle(0.8)
            }
        }
        guard textSize == nil else { return }
        let spoken = XCTAttachment(string: app.debugDescription)
        spoken.name = name + "-spoken"
        spoken.lifetime = .keepAlways
        add(spoken)
    }
}

/// The same tour at the second accessibility text size.
final class PlayerToolsCaptureLargeTextTests: PlayerToolsCaptureTests {
    override var textSize: String? { "UICTContentSizeCategoryAccessibilityL" }
}
