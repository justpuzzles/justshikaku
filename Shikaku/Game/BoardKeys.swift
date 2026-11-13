import SwiftUI
#if os(macOS)
import AppKit
#endif

/// What a key means on the board (Mac). Built from key codes and characters,
/// so the mapping is testable without synthesising events.
nonisolated enum BoardKey: Equatable, Sendable {
    /// Arrows: move the cursor one cell.
    case move(dRow: Int, dCol: Int)
    /// Space or Return: a corner (see `ShikakuGame.pressCorner`).
    case press
    /// Delete: lift the mat under the cursor.
    case remove
    /// Escape: drop the pending corner.
    case cancel

    static func from(keyCode: UInt16, hasModifier: Bool) -> BoardKey? {
        guard !hasModifier else { return nil }   // ⌘Z, ⇧⌘H belong to the menu bar
        switch keyCode {
        case 126: return .move(dRow: -1, dCol: 0)
        case 125: return .move(dRow: 1, dCol: 0)
        case 123: return .move(dRow: 0, dCol: -1)
        case 124: return .move(dRow: 0, dCol: 1)
        case 49, 36, 76: return .press             // space, return, keypad enter
        // Backspace arrives as U+007F, not SwiftUI's U+0008 (Just Kakuro), so
        // both delete keys are matched by code.
        case 51, 117: return .remove
        case 53: return .cancel
        default: return nil
        }
    }

    /// The cursor after a move on a `size`×`size` board, kept on the board.
    /// With no cursor yet, the first press puts it on the top-left cell.
    static func moved(_ cursor: Cell?, dRow: Int, dCol: Int, size: Int) -> Cell {
        guard let cursor else { return Cell(row: 0, col: 0) }
        return Cell(row: min(max(cursor.row + dRow, 0), size - 1),
                    col: min(max(cursor.col + dCol, 0), size - 1))
    }
}

#if os(macOS)
extension View {
    /// Routes board keys to `handle` while the board is on screen. Read from
    /// the window's event stream, not SwiftUI focus: focus set on appear lands
    /// before the window is key and clicks never restore it, so a focus-based
    /// board drops every key (Numeriqo's first Mac build).
    func macBoardKeys(_ handle: @escaping (BoardKey) -> Bool) -> some View {
        modifier(BoardKeyMonitor(handle: handle))
    }
}

private struct BoardKeyMonitor: ViewModifier {
    let handle: (BoardKey) -> Bool
    @State private var monitor: Any?
    /// The board's own window. The monitor sees every key in the app, so
    /// without this a paywall sheet's Return laid a corner on the hidden
    /// board, and a second window's arrows drove this one.
    @State private var window: NSWindow?

    func body(content: Content) -> some View {
        content
            .background(WindowReader(window: $window).frame(width: 0, height: 0))
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard let window, event.window === window, window.attachedSheet == nil,
                          !(window.firstResponder is NSTextView)
                    else { return event }
                    let flags = event.modifierFlags.intersection([.command, .control, .option])
                    guard let key = BoardKey.from(keyCode: event.keyCode, hasModifier: !flags.isEmpty)
                    else { return event }
                    return MainActor.assumeIsolated { handle(key) } ? nil : event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}

/// Reports the `NSWindow` a view sits in.
private struct WindowReader: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { window = view.window }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if view.window !== window {
            DispatchQueue.main.async { window = view.window }
        }
    }
}
#endif
