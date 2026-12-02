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
        // The scene's room is generated, so find any cell under a mat
        // rather than assuming one.
        let covered = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Row ' AND label CONTAINS 'rectangle'")).firstMatch
        XCTAssertTrue(covered.waitForExistence(timeout: 15), "the scene starts with mats laid")
        let before = covered.label
        let numbers = before.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        XCTAssertGreaterThanOrEqual(numbers.count, 2)
        let row = numbers[0], column = numbers[1]
        let clue = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Row \(row), column \(column),")).firstMatch

        // The first arrow puts the cursor on the top-left cell; then walk to
        // the covered cell. Space twice on one cell is a tap: it lifts the mat.
        app.typeKey(.rightArrow, modifierFlags: [])
        for _ in 1..<column { app.typeKey(.rightArrow, modifierFlags: []) }
        for _ in 1..<row { app.typeKey(.downArrow, modifierFlags: []) }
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
