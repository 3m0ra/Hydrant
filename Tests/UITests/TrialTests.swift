import XCTest

/// Uses the app the way a person would, on the synthetic home made by scripts/make-fixture.py.
/// Run by scripts/ui-tests.sh, meant for GitHub's Macs: it takes over keyboard and pointer.
@MainActor final class TrialTests: XCTestCase {
    private let app = XCUIApplication()
    private var home: String { ProcessInfo.processInfo.environment["HYDRANT_TEST_HOME"] ?? "" }

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipIf(home.isEmpty, "Run through scripts/ui-tests.sh")
    }

    func testTrial() throws {
        launch()
        grantHome()
        analyze()
        try cleanUpAndPutBack()
        try uninstallAndPutBack()
        visitEverySection()
        // Granted folders survive a new launch.
        app.terminate()
        launch()
        analyze()
    }

    private func launch() {
        app.launchEnvironment["HYDRANT_TEST_HOME"] = home
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        expect(app.windows.firstMatch, "main window")
    }

    private func grantHome() {
        app.buttons["Choose Folders"].firstMatch.click()
        let allow = app.buttons["Allow"].firstMatch
        expect(allow, "folder panel")
        app.typeKey("g", modifierFlags: [.command, .shift])
        sleep(2)
        app.typeText(home + "\r")
        sleep(2)
        allow.click()
        expect(app.buttons["Scan"].firstMatch, "granted folder")
    }

    private func analyze() {
        app.buttons["Scan"].firstMatch.click()
        expect(app.buttons["Review Results"].firstMatch, "results of the scan")
    }

    private func cleanUpAndPutBack() throws {
        let installer = home + "/Downloads/Installer.dmg"
        XCTAssertTrue(exists(installer))
        open("Cleanup")
        app.radioButtons["System"].firstMatch.click()
        app.checkBoxes["Select Installer.dmg"].firstMatch.click()
        app.buttons["Review Selection…"].firstMatch.click()
        app.sheets.buttons["Simulate"].firstMatch.click()
        expect(app.staticTexts["Simulation: 1 items would move, 0 would be refused."].firstMatch, "simulation")
        XCTAssertTrue(exists(installer), "a simulation must not move anything")
        confirmMove()
        XCTAssertFalse(exists(installer), "the file should be in the Trash")
        putBack()
        XCTAssertTrue(exists(installer), "the file should be back")
    }

    private func uninstallAndPutBack() throws {
        let player = home + "/Applications/Trial Player.app"
        XCTAssertTrue(exists(player))
        open("Applications")
        let search = app.searchFields.firstMatch
        expect(search, "search field")
        search.click()
        app.typeText("Trial Player")
        let row = app.staticTexts["Trial Player"].firstMatch
        expect(row, "app in the list")
        row.click()
        expect(app.staticTexts["Settings"].firstMatch, "files of the app")
        app.buttons["Review Selection…"].firstMatch.click()
        confirmMove()
        XCTAssertFalse(exists(player), "the app should be in the Trash")
        XCTAssertTrue(exists(home + "/Library/Preferences/org.trial.player.plist"), "settings stay unless chosen")
        putBack()
        XCTAssertTrue(exists(player), "the app should be back")
    }

    private func confirmMove() {
        let move = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Move ' AND label ENDSWITH 'to Trash…'")).firstMatch
        expect(move, "move button")
        move.click()
        let confirm = app.buttons["Move to Trash"].firstMatch
        expect(confirm, "confirmation")
        confirm.click()
        expect(app.staticTexts["Cleanup finished"].firstMatch, "report")
        XCTAssertFalse(app.staticTexts["Not moved"].exists, "something was refused: \(tree())")
        app.buttons["Done"].firstMatch.click()
    }

    /// Puts back everything the latest cleanup moved.
    private func putBack() {
        open("History")
        let entry = app.disclosureTriangles.element(boundBy: 0)
        expect(entry, "history entry")
        entry.click()
        let button = app.buttons["Restore"].firstMatch
        expect(button, "restore button")
        for _ in 0..<10 where button.exists {
            button.click()
            sleep(1)
        }
        XCTAssertFalse(app.staticTexts["Something went wrong"].exists, tree())
    }

    private func visitEverySection() {
        for name in ["Overview", "Cleanup", "Applications", "Leftovers", "Disk Map", "Large Files", "Duplicates", "Disks and Backups", "Cloud", "Login Items", "History"] {
            open(name)
            sleep(1)
            XCTAssertEqual(app.state, .runningForeground, name)
            let image = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
            var unnamed: [String] = []
            do {
                try app.performAccessibilityAudit(for: .sufficientElementDescription) { issue in
                    unnamed.append(issue.compactDescription + " " + (issue.element?.debugDescription.prefix(300) ?? ""))
                    return true
                }
            } catch { XCTFail("\(name): \(error)") }
            // Reported as text: the public log of a run is the only thing everyone can read.
            for item in unnamed { print("AUDIT \(name): \(item.replacingOccurrences(of: "\n", with: " "))") }
        }
    }

    // MARK: - Helpers

    private func open(_ section: String) {
        let row = app.outlines.firstMatch.staticTexts[section].firstMatch
        expect(row, "\(section) in the sidebar")
        row.click()
    }

    private func expect(_ element: XCUIElement, _ what: String) {
        if !element.waitForExistence(timeout: 20) { XCTFail("Missing: \(what). \(tree())") }
    }

    private func tree() -> String { String(app.debugDescription.prefix(6000)) }
    private func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }
}
