import XCTest

final class PagingGestureTests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--gesture-qa", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchArguments += ["--gesture-qa-first-terminal"]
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
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testAlpineNoticesAreReadableBeforeInitialization() {
        let console = app.tabBars.buttons["Console"].firstMatch
        XCTAssertTrue(console.waitForExistence(timeout: 15))
        console.tap()
        let licenses = app.buttons["terminal.licenses"]
        XCTAssertTrue(licenses.waitForExistence(timeout: 5))
        licenses.tap()
        let alpine = app.buttons["licenses.alpine"]
        XCTAssertTrue(alpine.waitForExistence(timeout: 5))
        alpine.tap()
        let base = app.buttons["alpine.rootfs.alpine-baselayout.3.4.3-r2"]
        XCTAssertTrue(base.waitForExistence(timeout: 5))
        base.tap()
        let gpl = app.staticTexts["alpine.text.libidn2/COPYINGv2"]
        XCTAssertTrue(gpl.waitForExistence(timeout: 5))
        XCTAssertTrue(gpl.label.contains("GNU GENERAL PUBLIC LICENSE"))
    }

    func testTerminalSetupCanBeDeferred() {
        let console = app.tabBars.buttons["Console"].firstMatch
        XCTAssertTrue(console.waitForExistence(timeout: 15))
        console.tap()
        let later = app.buttons["terminal.defer"]
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["gesture.qa.phase"].label, "stopped")
        app.buttons["terminal.licenses"].tap()
        XCTAssertTrue(app.navigationBars["Open Source Licenses"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        later.tap()
        waitFor("selected == true", element: app.tabBars.buttons["Files"].firstMatch)
        console.tap()
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["gesture.qa.phase"].label, "stopped")
    }

    func testSwitchingTabsParksAndResumesTheSameShell() {
        let console = app.tabBars.buttons["Console"].firstMatch
        XCTAssertTrue(console.waitForExistence(timeout: 15)); console.tap()
        let initialize = app.buttons["terminal.initialize"]
        XCTAssertTrue(initialize.waitForExistence(timeout: 5))
        initialize.tap()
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
    private func openDeepFolder() {
        for folder in ["docs", "guides", "deep"] {
            let row = app.staticTexts[folder].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "\(folder): " + app.debugDescription)
            row.tap()
        }
        XCTAssertTrue(app.staticTexts["note.txt"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.buttons["Files"].isHittable, "Three folders down the tab bar is covered")
    }

    func testDeepFolderReturnsToTheFirstLevelInOneTap() {
        XCTAssertTrue(app.staticTexts["docs"].firstMatch.waitForExistence(timeout: 15))
        openDeepFolder()
        capture("Three folders down")
        let top = app.buttons["files.top-level"].firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 5)); top.tap()
        XCTAssertTrue(app.tabBars.buttons["Files"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Files"].isHittable, "The tab bar must be back")
        XCTAssertTrue(app.staticTexts["gesture.md"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["note.txt"].exists)
        capture("Back at the first level")
        // One or two folders down the ordinary back button is enough; the shortcut appears from the second folder.
        app.staticTexts["docs"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["guides"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["files.top-level"].exists, "One folder down needs no shortcut")
        app.staticTexts["guides"].firstMatch.tap()
        XCTAssertTrue(app.buttons["files.top-level"].firstMatch.waitForExistence(timeout: 10), "Two folders down needs the shortcut")
    }

    func testDeepFileReturnsToTheFirstLevelToo() {
        XCTAssertTrue(app.staticTexts["docs"].firstMatch.waitForExistence(timeout: 15))
        openDeepFolder()
        app.staticTexts["note.txt"].firstMatch.tap()
        let top = app.buttons["files.top-level"].firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 10), app.debugDescription); top.tap()
        XCTAssertTrue(app.tabBars.buttons["Files"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Files"].isHittable)
        XCTAssertTrue(app.staticTexts["gesture.md"].firstMatch.exists)
    }

    func testFileOpenedFromSearchAlsoReturnsToTheFirstLevel() {
        let search = app.buttons["Search Files"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15)); search.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8)); field.tap(); field.typeText("note")
        let hit = app.staticTexts["docs/guides/deep/note.txt"].firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 10)); field.typeText("\n"); hit.tap()
        let top = app.buttons["files.top-level"].firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 10)); top.tap()
        XCTAssertTrue(app.tabBars.buttons["Files"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons["Files"].isHittable)
        XCTAssertTrue(app.staticTexts["gesture.md"].firstMatch.exists)
    }

    // MARK: File pages

    private func openFile(_ name: String) {
        let row = app.staticTexts[name].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), app.debugDescription); row.tap()
        XCTAssertTrue(moreMenu.waitForExistence(timeout: 10))
    }
    private var moreMenu: XCUIElement { app.buttons["file.preview.more"].firstMatch }

    private func openInspection(_ name: String) {
        moreMenu.tap()
        let action = app.buttons[name].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 8), app.debugDescription)
        action.tap()
    }

    func testMarkdownStartsBelowTheNavigationBar() {
        openFile("GUIDE.md")
        let bar = app.navigationBars["GUIDE.md"]
        let heading = app.staticTexts["RepoShell Guide"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(heading.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.segmentedControls.firstMatch.exists)
        XCTAssertLessThan(heading.frame.minY - bar.frame.maxY, 40)
        capture("Markdown below the navigation bar")
    }

    func testLongSourceScrollsWithLineNumbers() {
        openFile("Sample.swift")
        let source = app.textViews.firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 10), app.debugDescription)
        let scrollbar = source.otherElements.matching(NSPredicate(format: "label BEGINSWITH %@", "Vertical scroll bar")).firstMatch
        // iOS 17 exposes each line but can omit the scroll indicator.
        if #unavailable(iOS 18), !scrollbar.exists {
            let first = source.textViews["let value1 = 1 // line 1"]
            XCTAssertTrue(first.waitForExistence(timeout: 5), app.debugDescription)
            let initialY = first.frame.minY
            source.swipeUp()
            let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                first.exists && first.frame.minY < initialY - 5
            }, object: first)
            XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 5), .completed)
            return
        }
        XCTAssertTrue(scrollbar.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertEqual(scrollbar.value as? String, "0%")
        source.swipeUp()
        waitFor("value != '0%'", element: scrollbar)
    }

    func testMarkdownSourceAndRenderedSwitchFromTheNavigationBar() {
        openFile("GUIDE.md")
        let toggle = app.buttons["file.preview.markdown.mode"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["RepoShell Guide"].firstMatch.waitForExistence(timeout: 10), "Markdown opens rendered")
        toggle.tap()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 10), "Source mode shows the raw text")
        XCTAssertTrue(app.textViews.firstMatch.value as? String != nil)
        XCTAssertTrue((app.textViews.firstMatch.value as? String ?? "").contains("# RepoShell Guide"))
        toggle.tap()
        XCTAssertTrue(app.staticTexts["RepoShell Guide"].firstMatch.waitForExistence(timeout: 10), "Back to rendered")
    }

    func testFileMenuOffersFindCopyShareAndEncoding() {
        openFile("Sample.swift")
        XCTAssertTrue(moreMenu.waitForExistence(timeout: 10)); moreMenu.tap()
        for title in ["Find in File", "Copy Text", "Copy Path", "Line numbers"] {
            XCTAssertTrue(app.buttons[title].firstMatch.waitForExistence(timeout: 5), title)
        }
        // Sharing now exports the original file, including non-text formats.
        let share = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", "file.preview.share", "Share File")).firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(share.label, "Share File")
        XCTAssertTrue(share.isEnabled)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "UTF-8")).firstMatch.exists, "The encoding is in the menu now")
        XCTAssertFalse(app.buttons["file.preview.markdown.mode"].exists, "A source file has no rendered mode")
    }

    func testFindInFileOpensTheSystemFindBarForSourceAndMarkdown() {
        openFile("Sample.swift")
        XCTAssertTrue(moreMenu.waitForExistence(timeout: 10)); moreMenu.tap()
        app.buttons["Find in File"].firstMatch.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 8), "The system find bar appears: " + app.debugDescription)
        app.searchFields.firstMatch.typeText("value7")
        capture("Find in source")
        // The system find bar closes with its own X (labelled Close or Done depending on the OS release).
        let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "Done", "关闭", "完成"])).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5), app.debugDescription); close.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForNonExistence(timeout: 8), "Closing the find bar removes it")
        app.navigationBars.buttons.firstMatch.tap()

        openFile("GUIDE.md")
        XCTAssertTrue(app.staticTexts["RepoShell Guide"].firstMatch.waitForExistence(timeout: 10))
        moreMenu.tap()
        app.buttons["Find in File"].firstMatch.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 8), "Find also works on the rendered page")
    }

    func testLineNumbersToggleLivesInTheMenuAndHidesWhileMarkdownIsRendered() {
        openFile("GUIDE.md")
        XCTAssertTrue(moreMenu.waitForExistence(timeout: 10)); moreMenu.tap()
        XCTAssertFalse(app.buttons["Line numbers"].exists, "Rendered Markdown has no line numbers to switch")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.9)).tap()
        app.buttons["file.preview.markdown.mode"].firstMatch.tap()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 10))
        moreMenu.tap()
        XCTAssertTrue(app.buttons["Line numbers"].firstMatch.waitForExistence(timeout: 5))
    }

    // MARK: Markdown links

    private func markdownLink(_ title: String) -> XCUIElement { app.links[title].firstMatch }

    func testRelativeMarkdownLinkOpensTheFileInTheApp() {
        openFile("GUIDE.md")
        let link = markdownLink("Sample source")
        XCTAssertTrue(link.waitForExistence(timeout: 15), app.debugDescription)
        link.tap()
        XCTAssertTrue(app.navigationBars["Sample.swift"].waitForExistence(timeout: 10), "The linked file opens as a page in the stack: " + app.debugDescription)
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue((app.textViews.firstMatch.value as? String ?? "").contains("let value1 = 1"))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(markdownLink("Sample source").waitForExistence(timeout: 10), "Back returns to the Markdown page")
    }

    func testRelativeMarkdownLinkToANestedFileOffersTheWayBackToTheTopLevel() {
        openFile("GUIDE.md")
        let link = markdownLink("Deep note")
        XCTAssertTrue(link.waitForExistence(timeout: 15)); link.tap()
        XCTAssertTrue(app.navigationBars["note.txt"].waitForExistence(timeout: 10))
        let top = app.buttons["files.top-level"].firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 5), "A file three folders down gets the shortcut"); top.tap()
        XCTAssertTrue(app.tabBars.buttons["Files"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Files"].isHittable)
    }

    func testPageAnchorLinkScrollsToTheHeading() {
        openFile("GUIDE.md")
        let usage = app.staticTexts["Usage"].firstMatch
        let link = markdownLink("Jump to usage")
        XCTAssertTrue(link.waitForExistence(timeout: 15))
        let before = usage.exists ? usage.frame.minY : CGFloat.greatestFiniteMagnitude
        link.tap()
        XCTAssertTrue(usage.waitForExistence(timeout: 10), "The target heading scrolled into view")
        XCTAssertLessThan(usage.frame.minY, before - 100, "It moved up the screen: before \(before), after \(usage.frame.minY)")
        XCTAssertTrue(app.navigationBars["GUIDE.md"].exists, "An in-page jump stays on the page")
    }

    func testWebLinkOpensTheInAppBrowserAndDoneComesBack() {
        openFile("GUIDE.md")
        let link = markdownLink("Web page")
        XCTAssertTrue(link.waitForExistence(timeout: 15)); link.tap()
        // The browser runs out of process; the host only sees that its own page is covered.
        let covered = NSPredicate(format: "isHittable == false")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: covered, object: app.navigationBars["GUIDE.md"])], timeout: 15), .completed,
                       "A full-screen browser now covers the page: " + app.debugDescription)
        capture("In-app browser")
    }

    func testRelativeLinkInAnOldVersionOpensThatVersionOfTheLinkedFile() {
        openFile("GUIDE.md")
        openInspection("File History")
        let revision = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Gesture fixture")).firstMatch
        XCTAssertTrue(revision.waitForExistence(timeout: 10)); revision.tap()
        // A relative link from a historical Markdown file opens the target at the same revision.
        let link = markdownLink("Sample source")
        XCTAssertTrue(link.waitForExistence(timeout: 15), app.debugDescription); link.tap()
        XCTAssertTrue(app.navigationBars["Sample.swift"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue((app.textViews.firstMatch.value as? String ?? "").contains("let value1 = 1"), "The file shows as it was at that commit")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(markdownLink("Sample source").waitForExistence(timeout: 10), "Back returns to the old version of the Markdown file")
    }

    func testScriptLinkIsPlainTextAndDoesNothing() {
        openFile("GUIDE.md")
        XCTAssertTrue(markdownLink("Sample source").waitForExistence(timeout: 15), "Real links are exposed as links")
        let inert = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Script link")).firstMatch
        XCTAssertTrue(inert.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(markdownLink("Script link").exists, "A javascript: target is not exposed as a link")
        inert.tap()
        XCTAssertTrue(app.navigationBars["GUIDE.md"].isHittable, "Nothing opened and nothing covered the page")
        XCTAssertTrue(markdownLink("Sample source").exists)
    }

    func testBlameShowsCodeBlocksAndViewCommitOpensAndReturns() {
        openFile("Sample.swift")
        openInspection("Blame")
        let code = app.textViews.firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue((code.value as? String ?? "").contains("let value1 = 1"), "The block's own lines are shown")
        let view = app.buttons["View commit"].firstMatch
        XCTAssertTrue(view.waitForExistence(timeout: 5)); capture("Blame")
        view.tap()
        XCTAssertTrue(app.staticTexts["commit.detail.files"].firstMatch.waitForExistence(timeout: 10), "The commit page opens: " + app.debugDescription)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 10), "Back returns to the blame page, still on the Blame tab")
    }

    func testFileHistoryListsTheCommitFirstWithTheExplanationUnderneath() {
        openFile("Sample.swift")
        openInspection("File History")
        let commit = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Gesture fixture")).firstMatch
        XCTAssertTrue(commit.waitForExistence(timeout: 10), app.debugDescription)
        let explanation = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "History follows HEAD")).firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(explanation.frame.minY, commit.frame.maxY, "The explanation moved below the list")
        capture("File history")
    }

    // MARK: Status tab

    private func openStatus() {
        let status = app.tabBars.buttons["Status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 15)); status.tap()
        XCTAssertTrue(app.staticTexts["repository.status.summary"].firstMatch.waitForExistence(timeout: 10), app.debugDescription)
    }
    private func statusRow(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    func testStatusShowsOneSummaryLineInsteadOfTheGitStatusDump() {
        openStatus()
        XCTAssertEqual(app.staticTexts["repository.status.summary"].firstMatch.label, "Changed files: 2")
        for dumped in ["On branch", "Changes not staged", "Untracked files:", "nothing to commit"] {
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", dumped)).firstMatch.exists, dumped)
        }
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Resolve conflicts")).firstMatch.exists,
                       "There is no conflict, so no conflict row")
        XCTAssertFalse(app.buttons["Unstage All"].exists, "An empty Staged section is not shown")
        XCTAssertTrue(app.buttons["Stage All"].exists)
        capture("Status summary")
    }

    func testSwipingARowRightStagesTheFile() {
        openStatus()
        let draft = statusRow("draft.txt")
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        draft.swipeRight()
        // A full swipe runs the action by itself; a shorter one leaves the button to tap.
        let stage = app.buttons["Stage"].firstMatch
        if stage.waitForExistence(timeout: 2) { stage.tap() }
        XCTAssertTrue(app.buttons["Unstage All"].firstMatch.waitForExistence(timeout: 10), "The Staged section must appear")
        XCTAssertEqual(app.staticTexts["repository.status.summary"].firstMatch.label, "Changed files: 2", "Staging does not change the file count")
    }

    func testSwipingATrackedRowLeftAsksBeforeDiscardingAndUntrackedHasNoDiscard() {
        openStatus()
        let note = statusRow("note.txt")
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.swipeLeft()
        let discard = app.buttons["Discard Changes…"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5)); discard.tap()
        XCTAssertTrue(app.navigationBars["Discard Unstaged Changes?"].waitForExistence(timeout: 10), "Discarding must be confirmed")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Discard Unstaged Changes?"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(note.waitForExistence(timeout: 5), "Cancelling keeps the file's changes")
        XCTAssertEqual(app.staticTexts["repository.status.summary"].firstMatch.label, "Changed files: 2")

        statusRow("draft.txt").swipeLeft()
        XCTAssertFalse(app.buttons["Discard Changes…"].firstMatch.waitForExistence(timeout: 2), "An untracked file has nothing to restore")
    }

    func testLongPressOnAStatusRowOffersStageAndDiscard() {
        openStatus()
        let note = statusRow("note.txt")
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Stage"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["Discard Changes…"].firstMatch.exists)
    }

    // MARK: Console

    private func openConsole() -> XCUIElement {
        let console = app.tabBars.buttons["Console"].firstMatch
        XCTAssertTrue(console.waitForExistence(timeout: 15)); console.tap()
        let initialize = app.buttons["terminal.initialize"]
        XCTAssertTrue(initialize.waitForExistence(timeout: 5))
        initialize.tap()
        waitFor("label == 'running'", element: app.staticTexts["gesture.qa.phase"], timeout: 120)
        let surface = app.descendants(matching: .any).matching(identifier: "terminal.surface").firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 10))
        return surface
    }

    func testExitingTheShellSaysSoAndRestartOffersANewOne() {
        let surface = openConsole()
        let phase = app.staticTexts["gesture.qa.phase"]
        XCTAssertFalse(app.staticTexts["terminal.ended"].exists, "A live shell shows no banner")
        surface.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        surface.typeText("exit\n")
        waitFor("label == 'stopped'", element: phase, timeout: 30)
        XCTAssertTrue(app.staticTexts["terminal.ended"].firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        capture("Session ended")
        let restart = app.buttons["terminal.restart"].firstMatch
        XCTAssertTrue(restart.waitForExistence(timeout: 5)); restart.tap()
        waitFor("label == 'running'", element: phase, timeout: 120)
        XCTAssertTrue(app.staticTexts["terminal.ended"].waitForNonExistence(timeout: 10), "The banner goes away with the new shell")
        capture("Restarted")
    }

    func testKeyboardButtonFollowsTheKeyboard() {
        let surface = openConsole()
        let show = app.buttons["terminal.keyboard.show"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 5), "With no keyboard the button offers to show it")
        show.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "Show must raise the keyboard")
        let hide = app.buttons["terminal.keyboard.hide"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 5), "With the keyboard up the button offers to hide it")
        hide.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["terminal.keyboard.show"].firstMatch.waitForExistence(timeout: 5))
        // Tapping the terminal itself raises it too, and the button follows.
        surface.tap()
        XCTAssertTrue(app.buttons["terminal.keyboard.hide"].firstMatch.waitForExistence(timeout: 10))
    }

    func testConsoleBranchAndControlsShareOneRow() {
        let console = app.tabBars.buttons["Console"].firstMatch
        XCTAssertTrue(console.waitForExistence(timeout: 15)); console.tap()
        let initialize = app.buttons["terminal.initialize"]
        XCTAssertTrue(initialize.waitForExistence(timeout: 5))
        initialize.tap()
        let branch = app.staticTexts["terminal.branch"].firstMatch
        XCTAssertTrue(branch.waitForExistence(timeout: 10), app.debugDescription)
        // Nothing has focus yet, so the keyboard button offers to show it.
        let hide = app.buttons["terminal.keyboard.show"].firstMatch
        let settings = app.buttons["terminal.settings"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 15)); XCTAssertTrue(settings.exists)
        XCTAssertEqual(branch.frame.midY, hide.frame.midY, accuracy: 6, "The branch name and the controls must be on one line")
        XCTAssertEqual(branch.frame.midY, settings.frame.midY, accuracy: 6)
        let sameName = app.staticTexts.matching(NSPredicate(format: "label == %@", branch.label))
        XCTAssertEqual(sameName.count, 1, "The branch must not also be shown on a separate line above")
        capture("Console header on one line")
    }

    func testStatusCommitFieldReleasesTheKeyboardSoOtherTabsStayReachable() {
        let status = app.tabBars.buttons["Status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 15)); status.tap()
        let field = app.descendants(matching: .any).matching(identifier: "status.commit.message").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), app.debugDescription)
        field.tap(); field.typeText("draft message")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5)); done.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10), "Done must dismiss the keyboard")
        let commits = app.tabBars.buttons["Commits"].firstMatch
        commits.tap()
        waitFor("selected == true", element: commits)
        capture("Reached another tab after dismissing the keyboard")
    }

    func testReturningFromShellReloadsTheCachedFileTree() {
        let console = app.tabBars.buttons["Console"].firstMatch
        XCTAssertTrue(console.waitForExistence(timeout: 15)); console.tap()
        let initialize = app.buttons["terminal.initialize"]
        XCTAssertTrue(initialize.waitForExistence(timeout: 5))
        initialize.tap()
        waitFor("label == 'running'", element: app.staticTexts["gesture.qa.phase"], timeout: 120)
        let surface = app.descendants(matching: .any).matching(identifier: "terminal.surface").firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 10)); surface.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        surface.typeText("touch /shared/from-shell.txt\n")
        let hide = app.buttons["terminal.keyboard.hide"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 8))
        hide.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        let files = app.tabBars.buttons["Files"].firstMatch
        XCTAssertTrue(files.isHittable)
        files.tap()
        waitFor("label == 'suspended'", element: app.staticTexts["gesture.qa.phase"])
        XCTAssertTrue(app.staticTexts["from-shell.txt"].firstMatch.waitForExistence(timeout: 15), app.debugDescription)
    }
}
