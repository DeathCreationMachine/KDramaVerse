import XCTest

final class DramaverseUITests: XCTestCase {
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
            ("discover", false, "discoverScreen", "01_discover"),
            ("detail", false, "detailScreen", "02_detail"),
            ("library", true, "libraryScreen", "03_my_lists"),
            ("community", true, "communityScreen", "04_community"),
            ("thread", true, "threadScreen", "05_thread"),
            ("profile", true, "profileScreen", "06_profile"),
            ("stats", true, "statsScreen", "07_stats"),
            ("paywall", false, "paywallScreen", "08_paywall"),
        ]
        for (scenario, plus, key, name) in shots {
            let app = launch(scenario, plus: plus)
            XCTAssertTrue(element(app, key).waitForExistence(timeout: 25), "\(key) missing in \(name)")
            sleep(2)
            capture(app, "v1_" + name)
            app.terminate()
        }
    }

    @MainActor
    func testOpenDramaAndSeeEpisodes() {
        let app = launch("discover")
        let hero = element(app, "heroCard")
        XCTAssertTrue(hero.waitForExistence(timeout: 20))
        XCTAssertTrue(element(app, "tmdbPlaceholder").exists, "demo catalog notice should show without a TMDB key")
        hero.tap()
        XCTAssertTrue(element(app, "detailScreen").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "statusMenu").waitForExistence(timeout: 10))
    }

    @MainActor
    func testFreeUserSeesLockedStats() {
        let app = launch("stats")
        XCTAssertTrue(element(app, "statsScreen").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Unlock with KDramaVerse Plus"].waitForExistence(timeout: 5))
    }
}
