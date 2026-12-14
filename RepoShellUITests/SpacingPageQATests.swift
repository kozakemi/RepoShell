import XCTest

final class SpacingPageQATests: XCTestCase {
    func testSearchAndComparisonPages() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--gesture-qa", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let searchFiles = app.buttons["Search Files"].firstMatch
        XCTAssertTrue(searchFiles.waitForExistence(timeout: 15), app.debugDescription)
        searchFiles.tap()
        XCTAssertTrue(app.navigationBars["Search Files"].waitForExistence(timeout: 8))
        // The system search bar is on the page but not active, so the back button stays available.
        let query = app.searchFields.firstMatch
        XCTAssertTrue(query.waitForExistence(timeout: 8), app.debugDescription)
        query.tap()
        query.typeText("gesture")
        XCTAssertTrue(app.staticTexts["gesture.md"].firstMatch.waitForExistence(timeout: 10))
        query.typeText("\n")
        capture("Search files", app)
        // Older iOS uses Cancel where newer versions use Close.
        let dismissSearch = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "Cancel"])).firstMatch
        if dismissSearch.isHittable { dismissSearch.tap() }
        let back = app.navigationBars["Search Files"].buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 8), app.debugDescription)
        back.tap()

        let commits = app.tabBars.buttons["Commits"].firstMatch
        XCTAssertTrue(commits.waitForExistence(timeout: 8))
        commits.tap()
        let searchHistory = app.buttons["Search History"].firstMatch
        XCTAssertTrue(searchHistory.waitForExistence(timeout: 8))
        searchHistory.tap()
        XCTAssertTrue(app.navigationBars["Search History"].waitForExistence(timeout: 8))
        capture("Search commits", app)
        app.navigationBars["Search History"].buttons.firstMatch.tap()

        let compare = app.buttons["comparison.open"].firstMatch
        XCTAssertTrue(compare.waitForExistence(timeout: 8))
        compare.tap()
        XCTAssertTrue(app.navigationBars["Compare Commits"].waitForExistence(timeout: 8))
        capture("Compare commits", app)
    }

    func testSettingsAndCloneForms() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 12), app.debugDescription)
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 8))
        capture("Settings", app)
        app.navigationBars["Settings"].buttons["OK"].firstMatch.tap()

        app.buttons["Add repository"].firstMatch.tap()
        app.buttons.containing(.staticText, identifier: "New Local Repository").firstMatch.tap()
        app.buttons["Clone"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Clone"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.textFields["Remote URL"].exists)
        capture("Clone", app)
    }

    func testChineseFileHistoryWithAccessibilityTextSize() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--gesture-qa", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        app.launch()
        let file = app.staticTexts["gesture.md"].firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 15), app.debugDescription)
        file.tap()
        let menu = app.buttons["file.preview.more"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), app.debugDescription)
        menu.tap()
        let history = app.buttons["文件历史"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 8), app.debugDescription)
        history.tap()
        let explanation = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "历史从 HEAD")).firstMatch
        let statistics = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "已显示")).firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(statistics.exists, app.debugDescription)
        XCTAssertEqual(statistics.frame.minY - explanation.frame.maxY, 5, accuracy: 1)
        XCTAssertGreaterThan(explanation.frame.height, 30)
        capture("Chinese history accessibility", app)
    }

    func testFileAndFolderOperations() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--gesture-qa", "--file-operations-qa", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        func row(_ name: String) -> XCUIElement { app.staticTexts[name].firstMatch }
        func ready(_ element: XCUIElement) -> XCUIElement {
            let visible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND hittable == true"), object: element)
            XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 15), .completed, app.debugDescription)
            return element
        }
        func menu(_ name: String, action: String) {
            ready(row(name)).press(forDuration: 1.1)
            XCTAssertTrue(app.buttons[action].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
            if name == "gesture.md" && action == "Copy" { capture("File actions", app) }
            app.buttons[action].firstMatch.tap()
        }
        func paste(_ action: String) {
            let add = app.buttons["files.add"].firstMatch
            XCTAssertTrue(add.waitForExistence(timeout: 10), app.debugDescription)
            add.tap()
            XCTAssertTrue(app.buttons[action].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
            capture("Destination actions", app)
            app.buttons[action].firstMatch.tap()
        }
        func back() { app.navigationBars.buttons.element(boundBy: 0).tap() }
        func rename(_ name: String, to newName: String) {
            menu(name, action: "Rename")
            let field = app.textFields["File name"].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
            field.tap()
            let value = field.value as? String ?? ""
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count) + newName)
            let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", newName), object: field)
            XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 10), .completed, app.debugDescription)
            ready(app.navigationBars["Rename"].buttons["Rename"]).tap()
            XCTAssertTrue(row(newName).waitForExistence(timeout: 10), app.debugDescription)
        }
        func remove(_ name: String) {
            menu(name, action: "Delete")
            // The context menu and confirmation sheet both contain a Delete button.
            // XCTest reports the dialog as Other on iOS 17 and Sheet on iOS 26.
            let sheet = app.descendants(matching: .any).matching(identifier: "Delete this item?")
                .containing(.button, identifier: "Delete").firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(sheet.staticTexts[name].waitForExistence(timeout: 5), app.debugDescription)
            ready(sheet.buttons["Delete"]).tap()
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(row(name).waitForNonExistence(timeout: 10), app.debugDescription)
        }
        XCTAssertTrue(row("gesture.md").waitForExistence(timeout: 20), app.debugDescription)
        menu("gesture.md", action: "Copy")
        ready(row("Destination")).tap()
        paste("Paste")
        XCTAssertTrue(row("gesture.md").waitForExistence(timeout: 10), app.debugDescription)
        rename("gesture.md", to: "renamed.md")
        menu("renamed.md", action: "Cut")
        back()
        paste("Move Here")
        XCTAssertTrue(row("renamed.md").waitForExistence(timeout: 10), app.debugDescription)
        remove("renamed.md")
        menu("Folder", action: "Copy")
        ready(row("Destination")).tap()
        paste("Paste")
        XCTAssertTrue(row("Folder").waitForExistence(timeout: 10), app.debugDescription)
        ready(row("Folder")).tap()
        XCTAssertTrue(row("inside.txt").waitForExistence(timeout: 10), app.debugDescription)
        back()
        rename("Folder", to: "Renamed Folder")
        menu("Renamed Folder", action: "Cut")
        back()
        paste("Move Here")
        XCTAssertTrue(row("Renamed Folder").waitForExistence(timeout: 10), app.debugDescription)
        remove("Renamed Folder")
        XCTAssertTrue(row("Folder").exists)
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testCommitRowMenuOffersBranchCheckoutAndCompare() {
        let app = XCUIApplication()
        app.launchArguments = ["--gesture-qa", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Commits"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Commits"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Gesture fixture")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.press(forDuration: 1.2)
        for title in ["Compare with HEAD", "New Branch from Here…", "Check Out Commit…", "Cherry-pick", "Copy commit hash"] {
            XCTAssertTrue(app.buttons[title].firstMatch.waitForExistence(timeout: 5), title)
        }
    }

    func testStatusKeepsVisibleButtonsAtAccessibilitySizes() {
        let app = XCUIApplication()
        app.launchArguments = ["--gesture-qa", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        app.launch()
        let status = app.tabBars.buttons["Status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 20)); status.tap()
        XCTAssertTrue(app.staticTexts["repository.status.summary"].firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        // Swipe actions are hard to use at these sizes, so the row keeps its own buttons.
        XCTAssertTrue(app.buttons["Stage"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["Discard Changes…"].firstMatch.exists)
    }

    func testStatusOfACleanRepositoryIsOneLineWithNoSections() {
        let app = XCUIApplication()
        app.launchArguments = ["--gesture-qa", "--gesture-qa-clean", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let status = app.tabBars.buttons["Status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 20)); status.tap()
        let summary = app.staticTexts["repository.status.summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(summary.label, "Working tree clean")
        for gone in ["Stage All", "Unstage All"] {
            XCTAssertFalse(app.buttons[gone].exists, "\(gone) has nothing to act on")
        }
        XCTAssertFalse(app.staticTexts["Staged Changes"].exists || app.staticTexts["Unstaged Changes"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Resolve conflicts")).firstMatch.exists)
    }
}
