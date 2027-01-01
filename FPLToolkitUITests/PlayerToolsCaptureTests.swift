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

    // MARK: - Changing things

    func testT5InsightsFilters() {
        let app = openResearch("Player insights")
        var seen = playerCount(app, not: nil)
        app.segmentedControls.buttons["MID"].tap()
        seen = playerCount(app, not: seen)

        button(app, "Filters").tap()
        choose("Highest price", "6.0", in: app)
        choose("Played at least", "270 minutes", in: app)
        app.buttons["Done"].firstMatch.tap()
        waitFor(button(app, "Filters (2)"), "Two filters on the button")
        seen = playerCount(app, not: seen)
        capture(app, "t24-insights-filtered", pages: 2)
        toTop(app)

        button(app, "Period: ").tap()
        button(app, "Each club").tap()
        button(app, "Last 5 matches").tap()
        waitFor(button(app, "Period: Last 5 matches"), "The period on its button")
        seen = playerCount(app, not: seen)
        let period = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'last 5 matches'")).firstMatch
        waitFor(period, "The period line")

        button(app, "Figures").tap()
        button(app, "Defensive").tap()
        app.buttons["Done"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Clean sheets' OR label CONTAINS 'CS'")).firstMatch
        waitFor(row, "The defensive figures on a row", timeout: 30)
        settle(2)
        capture(app, "t25-insights-last-5-defensive", pages: 2)
        toTop(app)

        for (chart, name) in [("xG vs goals", "t26-insights-chart-finishing"), ("xG/90 vs xA/90", "t27-insights-chart-xg-xa")] {
            button(app, "Chart: ").tap()
            app.buttons[chart].firstMatch.tap()
            waitFor(button(app, "Chart: \(chart)"), "\(chart) on its button")
            let plot = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart of '")).firstMatch
            waitFor(plot, chart, timeout: 30)
            settle(2)
            capture(app, name, pages: 2)
            toTop(app)
        }
    }

    func testT6ScreenerChanges() {
        let app = openResearch("Player screener")
        waitFor(button(app, "Compare the top"), "Screener", timeout: 60)
        button(app, "Ready-made screens").tap()
        button(app, "Budget regulars").tap()
        waitFor(button(app, "Ready-made screens: Budget regulars"), "The chosen screen", timeout: 30)
        settle(2)
        capture(app, "t33-screener-budget", pages: 1)
        let filters = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove filter: '"))
        XCTAssertEqual(filters.count, 2)

        // The same figure and direction replaces the threshold.
        addFilter(nil, "900", in: app)
        waitFor(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove filter: ' AND label CONTAINS '900'")).firstMatch,
                "The new threshold", timeout: 30)
        XCTAssertEqual(filters.count, 2, "Changing a threshold shouldn't add a filter")
        settle(2)
        capture(app, "t34-screener-threshold", pages: 1)

        addFilter("Form (last 30 days)", "3", in: app)
        let form = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove filter: Form'")).firstMatch
        waitFor(form, "The added filter", timeout: 30)
        settle(2)
        capture(app, "t35-screener-added", pages: 1)
        form.tap()
        XCTAssertTrue(form.waitForNonExistence(timeout: 30), "The filter wasn't removed")
        settle(2)

        app.segmentedControls.buttons["DEF"].tap()
        settle(4)
        XCTAssertTrue(app.segmentedControls.buttons["DEF"].isSelected)
        capture(app, "t36-screener-defenders", pages: 1)
    }

    func testT7CompareChanges() {
        let app = openResearch("Player screener")
        let compare = button(app, "Compare the top")
        waitFor(compare, "Screener", timeout: 60)
        reveal(compare, in: app)
        compare.tap()
        waitFor(text(app, "Profile"), "Comparison", timeout: 60)
        XCTAssertFalse(app.buttons["Six players chosen"].firstMatch.isEnabled)
        let players = app.buttons.matching(NSPredicate(format: "label != '' AND identifier == '' AND NOT (label IN %@)",
                                                       ["Six players chosen", "Clear", "Add player"]))
        let first = players.allElementsBoundByIndex.first { $0.frame.minY > 110 && $0.frame.width < 90 && $0.frame.minX > 60 && $0.frame.minY < 330 }
        guard let first else { return XCTFail("No players at the top") }
        let removed = first.label
        first.press(forDuration: 1.2)
        app.buttons["Remove from the comparison"].firstMatch.tap()
        let add = app.buttons["Add player"].firstMatch
        waitFor(add, "Add player")
        XCTAssertTrue(app.buttons[removed].firstMatch.waitForNonExistence(timeout: 30), "\(removed) is still there")
        settle(2)
        capture(app, "t37-compare-removed", pages: 1)

        add.tap()
        let search = app.searchFields.firstMatch
        waitFor(search, "Search")
        search.tap()
        search.typeText("Kinsky")
        let kinsky = button(app, "Kinsky")
        waitFor(kinsky, "Kinsky", timeout: 30)
        settle()
        capture(app, "t38-compare-add", pages: 1)
        kinsky.tap()
        waitFor(app.buttons["Six players chosen"].firstMatch, "Six again", timeout: 30)
        waitFor(app.buttons["Kinsky"].firstMatch, "Kinsky at the top", timeout: 30)
        settle(2)
        capture(app, "t39-compare-added", pages: 1)

        // Leaving, then a fresh start of the app.
        for restart in [false, true] {
            let again: XCUIApplication
            if restart {
                app.terminate()
                again = openResearch("Compare players")
            } else {
                back(app)
                back(app)
                let link = button(app, "Compare players,")
                reveal(link, in: app)
                link.tap()
                again = app
            }
            waitFor(text(again, "Profile"), "Comparison again", timeout: 60)
            XCTAssertTrue(again.buttons["Kinsky"].firstMatch.exists, "Kinsky wasn't kept")
            XCTAssertFalse(again.buttons[removed].firstMatch.exists, "\(removed) came back")
            XCTAssertTrue(again.buttons["Six players chosen"].firstMatch.exists)
        }
        settle(2)
        capture(app, "t39-compare-kept", pages: 1)
    }

    /// Needs a server with one plan whose first saves fail and a later one works (never the live
    /// one), so it has its own switch: `TEST_RUNNER_toolsPlan=<the plan's id>`.
    func testT8BestElevenInPlan() throws {
        try XCTSkipIf(setting("toolsPlan", default: "").isEmpty, "Needs a stand-in server with a plan")
        let app = launch()
        app.tabBars.buttons["Planner"].tap()
        waitFor(button(app, "Plan: "), "The plan", timeout: 60)
        settle(2)
        capture(app, "t50-plan-before", pages: 1)
        let link = button(app, "Best eleven")
        reveal(link, in: app)
        link.tap()
        let save = button(app, "Save to ")
        waitFor(save, "Save", timeout: 60)
        settle(2)
        capture(app, "t51-plan-best-eleven", pages: 1)
        let saved = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Saved to '")).firstMatch
        for attempt in 1...6 where !saved.exists {
            save.tap()
            settle(3)
            capture(app, saved.exists ? "t53-plan-saved" : "t52-plan-save-failed-\(attempt)", pages: 1)
        }
        XCTAssertTrue(saved.exists, "Never saved")
        XCTAssertFalse(save.exists, "Save should go once the plan has this eleven")
        back(app)
        waitFor(button(app, "Plan: "), "Back on the plan")
        settle(2)
        toTop(app)
        capture(app, "t54-plan-after", pages: 2)
    }

    /// One look at each screen in dark mode. Set the simulator to dark first
    /// (`xcrun simctl ui <id> appearance dark`) and run it without parallel clones.
    func testT9Dark() {
        var app = launch()
        app.tabBars.buttons["Projections"].tap()
        for (link, ready, name) in [("Best eleven", "Starting eleven", "t60-dark-best-eleven"), ("Free Hit teams", "Team 2", "t61-dark-free-hit")] {
            let row = button(app, link)
            waitFor(row, link, timeout: 60)
            row.tap()
            waitFor(app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", ready)).firstMatch, link, timeout: 60)
            settle(2)
            capture(app, name, pages: 2)
            back(app)
        }
        app.terminate()
        app = openResearch("Player insights")
        _ = playerCount(app, not: nil)
        button(app, "Chart: ").tap()
        button(app, "Price vs").tap()
        waitFor(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart of '")).firstMatch, "Chart", timeout: 30)
        settle(2)
        capture(app, "t62-dark-insights", pages: 2)
        app.terminate()
        app = openResearch("Player screener")
        let compare = button(app, "Compare the top")
        waitFor(compare, "Screener", timeout: 60)
        settle(2)
        capture(app, "t63-dark-screener", pages: 1)
        reveal(compare, in: app)
        compare.tap()
        waitFor(text(app, "Profile"), "Comparison", timeout: 60)
        settle(2)
        capture(app, "t64-dark-compare", pages: 2)
        app.terminate()
        app = openResearch("Elite 100")
        let teams = button(app, "Elite 100 teams")
        waitFor(teams, "Elite home", timeout: 60)
        reveal(teams, in: app)
        teams.tap()
        let team = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Overall rank'")).firstMatch
        waitFor(team, "Elite teams", timeout: 60)
        settle(2)
        capture(app, "t65-dark-elite-teams", pages: 1)
        reveal(team, in: app)
        team.tap()
        waitFor(text(app, "Starting eleven"), "One team", timeout: 60)
        settle(2)
        capture(app, "t66-dark-elite-team", pages: 2)
    }

    // MARK: - Helpers

    /// The "N players" heading, once it says something other than `old`.
    private func playerCount(_ app: XCUIApplication, not old: String?) -> String? {
        let heading = app.staticTexts.matching(NSPredicate(format: "label MATCHES[c] '[0-9]+ players'")).firstMatch
        waitFor(heading, "Players", timeout: 60)
        for _ in 0..<30 {
            if heading.exists, heading.label != old { return heading.label }
            settle(0.5)
        }
        XCTFail("Still \(old ?? "nothing")")
        return old
    }

    /// Picks an option from a menu-style picker in a list.
    private func choose(_ picker: String, _ option: String, in app: XCUIApplication) {
        let control = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", picker)).firstMatch
        waitFor(control, picker)
        control.tap()
        let choice = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", option)).firstMatch
        waitFor(choice, option)
        choice.tap()
        settle()
    }

    private func addFilter(_ figure: String?, _ value: String, in app: XCUIApplication) {
        button(app, "Add filter").tap()
        waitFor(app.navigationBars["Add filter"].firstMatch, "Add filter")
        if let figure {
            button(app, "Figure").tap()
            settle()
            let choice = app.buttons[figure].firstMatch
            for _ in 0..<12 where !(choice.exists && choice.isHittable) { app.swipeUp(velocity: .slow) }
            choice.tap()
            settle()
        }
        let number = app.textFields.firstMatch
        number.tap()
        number.typeText(value)
        app.navigationBars.buttons["Add"].firstMatch.tap()
        settle()
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-entryId", setting("toolsTeam", default: "71191")]
        let base = setting("toolsBaseURL", default: "")
        if !base.isEmpty { app.launchArguments += ["-apiBaseURL", base] }
        // As if that plan had been opened, so rows have their "+" too.
        let plan = setting("toolsPlan", default: "")
        if !plan.isEmpty { app.launchArguments += ["-planner.lastDraftId", plan] }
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
