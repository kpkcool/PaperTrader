//
//  PaperTraderUITests.swift
//  PaperTraderUITests
//

import XCTest

/// Smoke test: the app launches and every tab opens.
final class PaperTraderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEveryTabOpens() throws {
        let app = XCUIApplication()
        app.launch()

        for tab in ["Portfolio", "History", "Settings", "Trade"] {
            app.tabBars.buttons[tab].tap()
            XCTAssertTrue(app.navigationBars[tab].waitForExistence(timeout: 5), "\(tab) screen did not open")
        }
    }
}
