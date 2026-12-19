import XCTest

final class KDramaVerseUITests: XCTestCase {
    @MainActor
    private func launch(_ scenario: String, plus: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-scenario", scenario, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if plus { app.launchArguments.append("-plus") }
        app.launch()
        return app
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// True when the "I Watched…" log sheet is on screen. Normally `logSheet` is found directly.
    /// On the slow Intel simulator the app's main thread can stay busy for a long time while the
    /// sheet is presented, so accessibility queries time out ("process main thread busy") and the
    /// sheet only becomes queryable later. Poll generously and also accept the sheet's own
    /// `saveLog` button or its "I Watched…" navigation bar, which are only present on this sheet.
    @MainActor
    private func logSheetShown(_ app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if element(app, "logSheet").exists { return true }
            if element(app, "saveLog").exists { return true }
            if app.navigationBars["I Watched…"].exists { return true }
            sleep(2)
        } while Date() < deadline
        return false
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testCaptureScreenshots() {
        continueAfterFailure = true
        let shots: [(String, Bool, String, String)] = [
            ("discover", false, "discoverScreen", "01_home"),
            ("detail", true, "detailScreen", "02_drama"),
            ("log", true, "logSheet", "03_log"),
            ("diary", true, "diaryScreen", "04_diary"),
            ("profile", true, "profileScreen", "05_profile"),
            ("member", true, "memberScreen", "06_member"),
            ("review", true, "reviewScreen", "07_review"),
            ("list", true, "listScreen", "08_list"),
            ("activity", true, "activityScreen", "09_activity"),
            ("search", true, "searchScreen", "10_search"),
            ("year", true, "yearInReviewScreen", "11_year_in_review"),
            ("boards", true, "communityScreen", "12_boards"),
            ("paywall", false, "paywallScreen", "13_paywall"),
            ("welcome", false, "authScreen", "14_welcome"),
        ]
        for (scenario, plus, key, name) in shots {
            let app = launch(scenario, plus: plus)
            if scenario == "log" {
                XCTAssertTrue(logSheetShown(app, timeout: 150), "\(key) missing in \(name)")
            } else {
                XCTAssertTrue(element(app, key).waitForExistence(timeout: 25), "\(key) missing in \(name)")
            }
            sleep(2)
            capture(app, "v3_" + name)
            app.terminate()
        }
    }

    @MainActor
    func testOpenDramaAndSeeEpisodes() {
        let app = launch("discover")
        let hero = element(app, "heroCard")
        XCTAssertTrue(hero.waitForExistence(timeout: 20))
        XCTAssertTrue(element(app, "demoCatalogNotice").exists, "demo catalog notice should show in demo mode")
        hero.tap()
        XCTAssertTrue(element(app, "detailScreen").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "statusMenu").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "ratingHistogram").waitForExistence(timeout: 10))
    }

    @MainActor
    func testLogDramaWithRating() {
        let app = launch("detail")
        XCTAssertTrue(element(app, "detailScreen").waitForExistence(timeout: 20))
        let log = element(app, "reviewOrLog")
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        log.tap()
        XCTAssertTrue(element(app, "logSheet").waitForExistence(timeout: 10))
        let stars = element(app, "starPicker")
        XCTAssertTrue(stars.waitForExistence(timeout: 5))
        stars.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        element(app, "saveLog").tap()
        XCTAssertFalse(element(app, "logSheet").waitForExistence(timeout: 3) && element(app, "logSheet").isHittable)
        XCTAssertTrue(element(app, "detailScreen").exists)
    }

    @MainActor
    func testFollowToggleOnMemberProfile() {
        let app = launch("member")
        let follow = app.buttons["followButton"]
        XCTAssertTrue(follow.waitForExistence(timeout: 20))
        let before = follow.label
        follow.tap()
        let changed = NSPredicate(format: "label != %@", before)
        expectation(for: changed, evaluatedWith: follow)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testFreeUserSeesLockedStatsAndYearInReview() {
        let app = launch("stats")
        XCTAssertTrue(element(app, "statsScreen").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Unlock with KDramaVerse Plus"].waitForExistence(timeout: 5))
        app.terminate()
        let year = launch("year")
        XCTAssertTrue(element(year, "yearInReviewScreen").waitForExistence(timeout: 20))
        XCTAssertTrue(element(year, "unlockYearInReview").waitForExistence(timeout: 5))
    }
}
