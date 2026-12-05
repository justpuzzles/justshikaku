#if os(iOS)
import Testing
import UIKit
@testable import Shikaku

/// The iPhone and iPad keyboard: physical keys map onto the Mac's tested
/// `BoardKey`s, and the shortcuts the Mac's menu bar owns come to the board.
@Suite struct iPadKeyboardTests {
    private func key(_ usage: UIKeyboardHIDUsage, _ characters: String = "",
                     _ modifiers: UIKeyModifierFlags = []) -> BoardKey? {
        BoardKey.from(usage: usage, characters: characters, modifiers: modifiers)
    }

    @Test func arrowsAndActionKeysMatchTheMac() {
        #expect(key(.keyboardUpArrow) == .move(dRow: -1, dCol: 0))
        #expect(key(.keyboardRightArrow) == .move(dRow: 0, dCol: 1))
        #expect(key(.keyboardSpacebar, " ") == .press)
        #expect(key(.keyboardReturnOrEnter, "\r") == .press)
        #expect(key(.keyboardDeleteOrBackspace) == .remove)
        #expect(key(.keyboardEscape) == .cancel)
    }

    @Test func shortcutsTheMacMenuOwns() {
        #expect(key(.keyboardZ, "z", .command) == .undo)
        #expect(key(.keyboardZ, "z", [.command, .shift]) == nil)
        #expect(key(.keyboardH, "h", [.command, .shift]) == .hint)
        #expect(key(.keyboardH, "h", .command) == nil, "⌘H alone is not Hint")
        #expect(key(.keyboard1, "1", .command) == nil)
    }

    /// The Mac's Game menu keys for trial mode, on an iPad keyboard (audit C2).
    @Test func trialKeysMatchTheMacMenu() {
        #expect(key(.keyboardT, "t", .command) == .tryIdea)
        #expect(key(.keyboardT, "t") == nil, "T alone does nothing")
        #expect(key(.keyboardReturnOrEnter, "\r", .command) == .keepTrial)
        #expect(key(.keypadEnter, "\r", .command) == .keepTrial)
        #expect(key(.keyboardDeleteOrBackspace, "\u{7f}", .command) == .discardTrial)
        #expect(key(.keyboardDeleteOrBackspace, "\u{8}", .command) == .discardTrial)
        #expect(key(.keyboardReturnOrEnter, "\r", [.command, .shift]) == nil)
        // Without ⌘ they are still the board's corner and lift keys.
        #expect(key(.keyboardReturnOrEnter, "\r") == .press)
        #expect(key(.keyboardDeleteOrBackspace) == .remove)
    }

    @Test func otherModifiersAndStrayKeysPassThrough() {
        #expect(key(.keyboardUpArrow, "", .control) == nil)
        #expect(key(.keyboardSpacebar, " ", .alternate) == nil)
        #expect(key(.keyboardQ, "q") == nil)
    }

    @Test func repeating() {
        #expect(BoardKey.move(dRow: 0, dCol: 1).repeats, "a held arrow stretches a rectangle")
        #expect(!BoardKey.press.repeats)
    }
}
#endif
