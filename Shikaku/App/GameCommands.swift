import SwiftUI

/// One thing the board screen offers the menu bar. Published with
/// `focusedSceneValue` on the Mac only, so the menu item acts on the game in
/// the front window and greys out when no board is showing.
struct BoardAction: Equatable {
    var enabled: Bool
    var perform: () -> Void

    /// By the flag alone. The closure is new on every redraw, and a focused
    /// value that never compares equal is republished on every redraw
    /// (Numeriqo's board screen then never went idle).
    static func == (a: BoardAction, b: BoardAction) -> Bool { a.enabled == b.enabled }
}

extension FocusedValues {
    @Entry var undoAction: BoardAction?
    @Entry var hintAction: BoardAction?
    /// Trial mode (1.3): begin, keep, discard.
    @Entry var tryAction: BoardAction?
    @Entry var keepTrialAction: BoardAction?
    @Entry var discardTrialAction: BoardAction?
}

#if os(macOS)
/// The Mac's menu bar: Undo replaces the Edit menu's (there is no text to
/// edit anywhere in the app), Hint gets a Game menu. ⇧⌘H, because ⌘H is the
/// system's Hide.
struct GameCommands: Commands {
    @FocusedValue(\.undoAction) private var undo
    @FocusedValue(\.hintAction) private var hint
    @FocusedValue(\.tryAction) private var tryIdea
    @FocusedValue(\.keepTrialAction) private var keepTrial
    @FocusedValue(\.discardTrialAction) private var discardTrial

    var body: some Commands {
        // One room, one window: two windows would share one save slot.
        CommandGroup(replacing: .newItem) {}
        CommandGroup(replacing: .undoRedo) {
            Button("Undo Mat") { undo?.perform() }
                .keyboardShortcut("z")
                .disabled(!(undo?.enabled ?? false))
        }
        CommandMenu("Game") {
            Button("Hint") { hint?.perform() }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(!(hint?.enabled ?? false))
            Divider()
            Button("Try an Idea") { tryIdea?.perform() }
                .keyboardShortcut("t")
                .disabled(!(tryIdea?.enabled ?? false))
            Button("Keep the Idea") { keepTrial?.perform() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!(keepTrial?.enabled ?? false))
            Button("Discard the Idea") { discardTrial?.perform() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!(discardTrial?.enabled ?? false))
        }
    }
}
#endif
