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
}

#if os(macOS)
/// The Mac's menu bar: Undo replaces the Edit menu's (there is no text to
/// edit anywhere in the app), Hint gets a Game menu. ⇧⌘H, because ⌘H is the
/// system's Hide.
struct GameCommands: Commands {
    @FocusedValue(\.undoAction) private var undo
    @FocusedValue(\.hintAction) private var hint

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
        }
    }
}
#endif
