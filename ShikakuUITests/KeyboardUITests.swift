import XCTest

/// A hardware keyboard on iPhone and iPad, end to end: keys lift a mat and
/// ⌘Z puts it back. The mapping has unit tests; what broke in Just Kakuro was
/// delivery, which only a running app shows.
@MainActor
final class KeyboardUITests: XCTestCase {
    func testKeysLiftAMatAndCommandZPutsItBack() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestResetState", "-ShikakuScreenshotScene", "game"]
        app.launch()
        // The scene's board has a 1×5 mat ending at the top-right clue.
        let clue = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Row 1, column 7,'")).firstMatch
        XCTAssertTrue(clue.waitForExistence(timeout: 15))
        let before = clue.label
        XCTAssertTrue(before.contains("rectangle"), "the scene starts with a mat there: \(before)")

        // The first arrow puts the cursor on the top-left cell; six more walk
        // it to the clue. Space twice on one cell is a tap: it lifts the mat.
        for _ in 0..<7 { app.typeKey(.rightArrow, modifierFlags: []) }
        app.typeKey(" ", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        let lifted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", before), object: clue)
        XCTAssertEqual(XCTWaiter().wait(for: [lifted], timeout: 3), .completed,
                       "the keys lifted the mat (still: \(clue.label))")

        app.typeKey("z", modifierFlags: .command)
        let back = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", before), object: clue)
        XCTAssertEqual(XCTWaiter().wait(for: [back], timeout: 3), .completed,
                       "⌘Z put it back (now: \(clue.label))")
    }
}
