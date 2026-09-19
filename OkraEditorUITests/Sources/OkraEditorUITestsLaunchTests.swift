//
//  OkraEditorUITestsLaunchTests.swift
//  OkraEditorUITests
//
//  Created by Yoshimasa Niwa on 7/28/26.
//

import Foundation
import XCTest

final class OkraEditorUITestsLaunchTests: XCTestCase {
    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        true
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunch() {
        let app = XCUIApplication()
        app.launch()
    }
}
