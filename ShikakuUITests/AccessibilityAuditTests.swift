import XCTest

/// Xcode's automated accessibility audit, one screen at a time
/// (docs/ACCESSIBILITY.md). Every screen is reached the way a VoiceOver user
/// would: by its labels. Audits see only what is on screen, so each test
/// navigates first.
@MainActor
final class AccessibilityAuditTests: XCTestCase {

    private lazy var app: XCUIApplication = {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestResetState", "-ShikakuScreenshotUnlock"]
        return app
    }()

    /// Set on screens that are system Lists (see `audit`).
    private var acceptListFalsePositives = false
    private var acceptScrolledHint = false
    /// Set on the new-room sheet (see `audit`).
    private var acceptUnattributedText = false

    private func launch(free: Bool = false) {
        if free { app.launchArguments = ["-uiTestResetState"] }
        app.launch()
    }

    private func audit(_ file: StaticString = #filePath, _ line: UInt = #line) throws {
        try app.performAccessibilityAudit { issue in
            // One line per issue in the test log, so findings can be traced
            // to the element without opening the result bundle.
            print("AUDIT | \(issue.compactDescription) | \(issue.element?.elementType.rawValue ?? 0) | \(issue.element?.label ?? "-") | \(issue.element.map { "\($0.frame)" } ?? "") | \(issue.detailedDescription)")
            // Accepted, documented in docs/ACCESSIBILITY.md.
            // The wordmark and the kanji seals are fixed-size drawings,
            // hidden from VoiceOver (the card text carries the meaning).
            let fixedGlyphs: Set<String> = ["Just", "Shikaku", "Just Shikaku", "学", "段", "今", "済", "週"]
            if issue.auditType == .dynamicType, fixedGlyphs.contains(issue.element?.label ?? "") { return true }
            // At @2x (iPad) the audit flags the open 今 seal although its
            // rendered glyph measures 13.2:1 on the frame (measured with ink;
            // inkSoft is the shipped colour, ~9:1 computed); 段, same style,
            // 8.2:1, passes. 今 has too few stroke pixels for the heuristic.
            // Measured from the simulator screenshot, 2026-10-21.
            if issue.auditType == .contrast, issue.element?.label == "今" { return true }
            // System List screens (Settings, Statistics, Learn) are flagged
            // although their rows scale and wrap; checked at AX5 by hand.
            if self.acceptListFalsePositives, [.dynamicType, .textClipped].contains(issue.auditType) { return true }
            // 1.4: at accessibility sizes the hint banner scrolls under a board
            // that keeps 70% of the width (DuoGameLayout.boardFloorShare). The
            // audit reads the scrolled hint text as partly unscaled; it is full
            // size and scrolls (checked at AX5 from screenshots, 2026-12-13).
            if self.acceptScrolledHint, issue.auditType == .dynamicType,
               self.app.buttons["Dismiss hint"].exists,
               issue.element?.elementType == .staticText { return true }
            // On iPad the Learn list reports contrast for whichever row is cut
            // off by the bottom edge (unattributed on one run, "Practice
            // drills" at y 1206 of 1210 on the next): the audit samples pixels
            // under the home indicator. Every string on screen measured 6.2:1
            // or better, 2026-10-21. Only rows that run past the window's
            // bottom are excused.
            if self.acceptListFalsePositives, issue.auditType == .contrast {
                guard let frame = issue.element?.frame else { return true }
                if frame.maxY > self.app.windows.firstMatch.frame.maxY - 24 { return true }
            }
            // The new-room sheet reports one "potentially inaccessible text"
            // with no element; every visible string there is in the tree.
            if self.acceptUnattributedText, issue.element == nil, issue.auditType == .elementDetection { return true }
            return false
        }
    }

    private func startRoom(_ size: String = "5×5") {
        app.buttons["Lay out a room"].firstMatch.tap()
        app.buttons[size].tap()
        app.buttons["Lay out a room"].firstMatch.tap()
        XCTAssertTrue(app.otherElements["Row 1, column 1"].firstMatch.waitForExistence(timeout: 5)
                      || app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Row 1, column 1'")).firstMatch.waitForExistence(timeout: 5))
    }

    func testHome() throws {
        launch()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        try audit()
    }

    func testNewRoomSheet() throws {
        launch()
        app.buttons["Lay out a room"].tap()
        XCTAssertTrue(app.buttons["5×5"].waitForExistence(timeout: 5))
        acceptUnattributedText = true
        try audit()
    }

    func testBoard() throws {
        launch()
        startRoom()
        let cells = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Row '"))
        XCTAssertEqual(cells.count, 25, "every cell of a 5×5 board is a VoiceOver element")
        try audit()
    }

    func testHint() throws {
        launch()
        startRoom()
        app.buttons["Hint"].tap()
        XCTAssertTrue(app.buttons["Dismiss hint"].waitForExistence(timeout: 5))
        acceptScrolledHint = true
        try audit()
    }

    func testLearnMenu() throws {
        launch()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'New here?'")).firstMatch.tap()
        sleep(1)
        acceptListFalsePositives = true
        try audit()
    }

    /// 1.4: a "Reading the room" lesson, its first step with marked cells.
    func testStrategyLesson() throws {
        launch()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'New here?'")).firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start in the corners'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["Next"].waitForExistence(timeout: 5))
        try audit()
    }

    func testStatistics() throws {
        launch()
        app.buttons["Statistics"].tap()
        sleep(1)
        acceptListFalsePositives = true
        try audit()
    }

    func testSettings() throws {
        launch()
        app.buttons["Settings"].tap()
        sleep(1)
        acceptListFalsePositives = true
        try audit()
    }

    func testPaywall() throws {
        launch(free: true)
        app.buttons["Lay out a room"].tap()
        app.buttons["12×12, locked"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5))
        try audit()
    }

    /// The largest accessibility text size: the audit's Dynamic Type and
    /// clipping checks bite here.
    func testHomeAtLargestTextSize() throws {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        try audit()
    }
}
