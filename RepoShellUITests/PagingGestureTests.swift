import XCTest

final class PagingGestureTests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--gesture-qa", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }
    override func tearDownWithError() throws { app.terminate() }

    private func waitFor(_ predicate: String, element: XCUIElement, timeout: TimeInterval = 15) {
        let condition = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: element)
        let result = XCTWaiter.wait(for: [condition], timeout: timeout)
        if result != .completed {
            print(app.debugDescription)
            capture("Failed gesture state")
        }
        XCTAssertEqual(result, .completed)
    }
    private func dragMiddle(_ element: XCUIElement, left: Bool) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.8 : 0.2, dy: 0.5))
        let end = element.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.2 : 0.8, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
    }
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testSwitchingTabsParksAndResumesTheSameShell() {
        let console = app.tabBars.buttons["Console"].firstMatch
        XCTAssertTrue(console.waitForExistence(timeout: 15)); console.tap()
        let phase = app.staticTexts["gesture.qa.phase"]
        waitFor("label == 'running'", element: phase, timeout: 120)
        let surface = app.descendants(matching: .any).matching(identifier: "terminal.surface").firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 10))
        surface.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        // The keyboard covers the tab bar, so a person dismisses it first with the terminal's own button.
        let hide = app.buttons["terminal.keyboard.hide"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 5)); hide.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10), "The tab bar is only tappable once the keyboard is gone")
        app.tabBars.buttons["Status"].firstMatch.tap()
        waitFor("selected == true", element: app.tabBars.buttons["Status"].firstMatch)
        waitFor("label == 'suspended'", element: phase)
        waitFor("exists == true", element: app.staticTexts["repository.status.summary"].firstMatch, timeout: 10)
        capture("Status tab parks the terminal")
        console.tap()
        waitFor("selected == true", element: console)
        waitFor("label == 'running'", element: phase)
        capture("Returning to the same terminal")
    }
    func testPreviewMiddleSwipesMatchTheVisibleTabOrder() {
        let file = app.staticTexts["gesture.md"].firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 15)); file.tap()
        let contents = app.segmentedControls.buttons["Contents"].firstMatch
        XCTAssertTrue(contents.waitForExistence(timeout: 15))
        let pager = app.otherElements["file.inspect.pages"].firstMatch
        XCTAssertTrue(pager.waitForExistence(timeout: 10))
        dragMiddle(pager, left: true)
        waitFor("selected == true", element: app.segmentedControls.buttons["File History"].firstMatch)
        XCTAssertTrue(app.staticTexts["Gesture fixture"].firstMatch.waitForExistence(timeout: 10))
        capture("Left swipe shows file history")
        dragMiddle(pager, left: true)
        waitFor("selected == true", element: app.segmentedControls.buttons["Blame"].firstMatch)
        capture("Next left swipe shows blame")
        dragMiddle(pager, left: false)
        waitFor("selected == true", element: app.segmentedControls.buttons["File History"].firstMatch)
        dragMiddle(pager, left: false)
        waitFor("selected == true", element: contents)
        capture("Right swipes return to file contents")
    }

    func testDirectFileTabsAndNestedDestinations() {
        XCTAssertTrue(app.staticTexts["gesture.md"].firstMatch.waitForExistence(timeout: 12))
        app.staticTexts["gesture.md"].firstMatch.tap()
        let picker = app.segmentedControls["file.inspect.section"].firstMatch
        let history = picker.buttons["File History"]
        XCTAssertTrue(history.waitForExistence(timeout: 10))
        let pager = app.otherElements["file.inspect.pages"].firstMatch
        XCTAssertTrue(pager.waitForExistence(timeout: 10))
        func checkTopSpacing() {
            XCTAssertEqual(pager.frame.minY - picker.frame.maxY, 12, accuracy: 1)
        }
        checkTopSpacing()
        capture("Contents spacing")
        history.tap()
        let commit = app.staticTexts["Gesture fixture"].firstMatch
        XCTAssertTrue(commit.waitForExistence(timeout: 10), app.debugDescription)
        let explanation = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "History follows HEAD")).firstMatch
        let statistics = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "results shown")).firstMatch
        XCTAssertTrue(explanation.exists)
        XCTAssertTrue(statistics.exists)
        XCTAssertEqual(statistics.frame.minY - explanation.frame.maxY, 5, accuracy: 1)
        checkTopSpacing()
        capture("History spacing")
        commit.tap()
        XCTAssertTrue(history.waitForNonExistence(timeout: 6), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Gesture fixture"].firstMatch.exists)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        let blame = app.segmentedControls.buttons["Blame"].firstMatch
        XCTAssertTrue(blame.waitForExistence(timeout: 8))
        blame.tap()
        let viewCommit = app.buttons["View commit"].firstMatch
        XCTAssertTrue(viewCommit.waitForExistence(timeout: 10), app.debugDescription)
        checkTopSpacing()
        capture("Blame spacing")
        viewCommit.tap()
        XCTAssertTrue(app.staticTexts["commit.detail.files"].firstMatch.waitForExistence(timeout: 8), app.debugDescription)
    }

    func testReturningFromShellReloadsTheCachedFileTree() {
        let console = app.tabBars.buttons["Console"].firstMatch
        XCTAssertTrue(console.waitForExistence(timeout: 15)); console.tap()
        waitFor("label == 'running'", element: app.staticTexts["gesture.qa.phase"], timeout: 120)
        let surface = app.descendants(matching: .any).matching(identifier: "terminal.surface").firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 10)); surface.tap()
        surface.typeText("touch /shared/from-shell.txt\n")
        app.tabBars.buttons["Files"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["from-shell.txt"].firstMatch.waitForExistence(timeout: 15))
    }
}
