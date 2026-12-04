//
//  markdown_mdUITests.swift
//  markdown.mdUITests
//
//  Created by Jjjjkooo on 2026/2/22.
//

import XCTest

final class markdown_mdUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testEditorWorkspaceIsAccessible() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(
            app.otherElements["markdown.toolbar"].waitForExistence(timeout: 8),
            "The editor toolbar should be visible after launch."
        )
        XCTAssertTrue(
            app.textViews["markdown.editor"].waitForExistence(timeout: 4),
            "The Markdown text editor should expose an accessibility identifier."
        )
        XCTAssertTrue(
            app.otherElements["markdown.status"].exists,
            "The document status bar should be available to assistive technology."
        )
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
