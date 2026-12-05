import SwiftUI
#if os(macOS)
import AppKit
#endif

/// What a key means on the board (Mac, iPhone and iPad). Built from key codes and characters,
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
    /// ⌘Z and ⇧⌘H on iPhone and iPad (the Mac's menu bar owns them there).
    case undo
    case hint
    /// ⌘T, ⌘Return and ⌘Delete on iPhone and iPad: try an idea, keep it,
    /// discard it (the Mac's Game menu has the same keys).
    case tryIdea
    case keepTrial
    case discardTrial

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

#if os(iOS)
import UIKit
import GameController

extension BoardKey {
    /// The Mac's virtual key code for a key on an iPad keyboard, so iPhone and
    /// iPad share the Mac's tested `from(keyCode:)` mapping.
    static func macKeyCode(for usage: UIKeyboardHIDUsage) -> UInt16? {
        switch usage {
        case .keyboardUpArrow: 126
        case .keyboardDownArrow: 125
        case .keyboardLeftArrow: 123
        case .keyboardRightArrow: 124
        case .keyboardSpacebar: 49
        case .keyboardReturnOrEnter: 36
        case .keypadEnter: 76
        case .keyboardDeleteOrBackspace: 51
        case .keyboardDeleteForward: 117
        case .keyboardEscape: 53
        default: nil
        }
    }

    /// A key on iPhone or iPad. ⌘Z, ⇧⌘H, ⌘T, ⌘Return and ⌘Delete are the
    /// board's here: the iPad has no Mac menu bar to pass them to.
    static func from(usage: UIKeyboardHIDUsage, characters: String,
                     modifiers: UIKeyModifierFlags) -> BoardKey? {
        if modifiers.contains(.command) {
            guard !modifiers.contains(.control), !modifiers.contains(.alternate) else { return nil }
            let shift = modifiers.contains(.shift)
            // Return and Delete by key position: their characters vary.
            switch usage {
            case .keyboardReturnOrEnter, .keypadEnter: return shift ? nil : .keepTrial
            case .keyboardDeleteOrBackspace: return shift ? nil : .discardTrial
            default: break
            }
            switch (characters.lowercased(), shift) {
            case ("z", false): return .undo
            case ("z", true): return nil
            case ("h", true): return .hint
            case ("t", false): return .tryIdea
            default: return nil
            }
        }
        let other = modifiers.contains(.control) || modifiers.contains(.alternate)
        return from(keyCode: macKeyCode(for: usage) ?? .max, hasModifier: other)
    }
}

/// Keeps a first responder in the window while an interactive board is on
/// screen, and hands it every key press.
///
/// The Mac reads keys from the window's event stream (`BoardKeyMonitor`).
/// iPadOS has none, and SwiftUI focus is no substitute: Just Kakuro's iPad
/// board used `.focusable()` + `.onKeyPress` and an attached keyboard did
/// nothing at all (2026-11). A first responder is not subject to focus.
private struct BoardKeyCatcher: UIViewRepresentable {
    let enabled: Bool
    let handle: (BoardKey) -> Bool

    func makeUIView(context: Context) -> BoardKeyCatcherView { BoardKeyCatcherView() }

    func updateUIView(_ view: BoardKeyCatcherView, context: Context) {
        view.enabled = enabled
        view.handle = handle
        // Every redraw is a chance to take the keys back.
        view.claim()
    }
}

final class BoardKeyCatcherView: UIView {
    var handle: ((BoardKey) -> Bool)?
    /// False on a board that is only being shown (a replay, a lesson that is
    /// talking): it must not take the keys from the one being played.
    var enabled = true {
        didSet { if !enabled, isFirstResponder { resignFirstResponder() } }
    }

    private var observers: [any NSObjectProtocol] = []
    private var repeating: Task<Void, Never>?
    private var repeatingKey: UIKeyboardHIDUsage?

    override var canBecomeFirstResponder: Bool { enabled }

    /// A sheet (paywall, settings, a new-board picker) is over the board,
    /// and its keys are not the board's.
    private var isCovered: Bool {
        window?.rootViewController?.presentedViewController != nil
    }

    func claim() {
        guard enabled, window != nil, !isFirstResponder, !isCovered else { return }
        becomeFirstResponder()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        stopRepeating()
        guard window != nil else { return }
        // Back in the app, the window turning key, a keyboard plugged in late.
        for name in [UIScene.didActivateNotification, UIWindow.didBecomeKeyNotification,
                     .GCKeyboardDidConnect] {
            observers.append(NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.claim() }
                })
        }
        Task { @MainActor [weak self] in self?.claim() }
    }

    override func resignFirstResponder() -> Bool {
        stopRepeating()
        return super.resignFirstResponder()
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var passed: Set<UIPress> = []
        for press in presses {
            guard enabled, !isCovered, let key = press.key,
                  let mapped = BoardKey.from(usage: key.keyCode,
                                             characters: key.charactersIgnoringModifiers,
                                             modifiers: key.modifierFlags),
                  handle?(mapped) == true else {
                passed.insert(press)
                continue
            }
            if mapped.repeats { startRepeating(mapped, code: key.keyCode) }
        }
        if !passed.isEmpty { super.pressesBegan(passed, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.key?.keyCode == repeatingKey }) { stopRepeating() }
        super.pressesEnded(presses, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.key?.keyCode == repeatingKey }) { stopRepeating() }
        super.pressesCancelled(presses, with: event)
    }

    /// `pressesBegan` fires once per press; a held key repeats on this timer,
    /// at about the system's rate.
    private func startRepeating(_ key: BoardKey, code: UIKeyboardHIDUsage) {
        stopRepeating()
        repeatingKey = code
        repeating = Task { @MainActor [weak self] in
            guard (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            while !Task.isCancelled {
                _ = self?.handle?(key)
                guard (try? await Task.sleep(for: .milliseconds(80))) != nil else { return }
            }
        }
    }

    private func stopRepeating() {
        repeating?.cancel()
        repeating = nil
        repeatingKey = nil
    }
}
#endif

extension View {
    /// Routes board keys to `handle` while the board is on screen: an
    /// `NSEvent` monitor on the Mac, a first responder on iPhone and iPad,
    /// nothing elsewhere (Apple TV's remote drives focus; Vision Pro has gaze).
    /// `enabled` matters on iOS only, where one board at a time may hold the
    /// keys; the Mac handler guards for itself.
    @ViewBuilder
    func boardKeys(enabled: Bool = true, _ handle: @escaping (BoardKey) -> Bool) -> some View {
        #if os(macOS)
        modifier(BoardKeyMonitor(handle: handle))
        #elseif os(iOS)
        background(BoardKeyCatcher(enabled: enabled, handle: handle)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true))
        #else
        self
        #endif
    }
}

extension BoardKey {
    /// Whether holding the key keeps firing on iPhone and iPad.
    var repeats: Bool {
        if case .move = self { true } else { false }
    }
}
