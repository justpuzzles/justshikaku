import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if os(macOS)
import AppKit
#endif

// Where iPhone, iPad, Mac, Apple TV and Vision Pro differ. Each seam says why
// the platform needs something else; the views call the seam, never `#if`.

extension View {
    /// `navigationBarTitleDisplayMode(.inline)`, which neither tvOS nor the Mac
    /// has: a television shows the system's title, a Mac window its title bar.
    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(tvOS) || os(macOS)
        self
        #else
        navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// Hides a list's scroll background so the room's floor shows. tvOS has
    /// no hideable background; there the list keeps the system's grouped look.
    @ViewBuilder
    func groundListBackground() -> some View {
        #if os(tvOS)
        self
        #else
        scrollContentBackground(.hidden)
        #endif
    }

    /// Makes focus (tvOS) or gaze (visionOS) visible on buttons that draw
    /// themselves. A custom style or `.plain` gets no focus effect on a
    /// television, and with a remote focus is the only cursor there is.
    func focusLift() -> some View {
        modifier(FocusLift())
    }

    /// A button drawn as a bare icon or label (the game's tools, a card's
    /// close cross). The Mac's default style would box it in a grey bezel,
    /// Vision Pro's in a tinted pill; borderless keeps the gaze highlight.
    @ViewBuilder
    func bareButton() -> some View {
        #if os(macOS) || os(visionOS)
        buttonStyle(.borderless)
        #else
        self
        #endif
    }

    /// A button that draws its own chip (the size and difficulty pickers).
    /// The default style puts it on a grey bezel on the Mac and a white plate
    /// on a television, which hides which chip is chosen.
    @ViewBuilder
    func chipButton() -> some View {
        #if os(iOS)
        self
        #else
        buttonStyle(.tile)
        #endif
    }

    /// A tool's label (Undo, Hint): an icon alone on a touch screen, the
    /// word beside it on a television, read from across the room.
    @ViewBuilder
    func toolLabel() -> some View {
        #if os(tvOS)
        labelStyle(.titleAndIcon)
        #else
        labelStyle(.iconOnly)
        #endif
    }

    /// A screen that stacks a board over its talk (lessons, drills, the
    /// Climb). A phone's width is the right column; a Mac or Vision Pro
    /// window and a television are wider than tall, and a full-width prompt
    /// and button there read as a banner, so the stack keeps a column.
    @ViewBuilder
    func boardColumn() -> some View {
        #if os(iOS)
        self
        #else
        frame(maxWidth: Metrics.isTelevision ? 1100 : 760)
            .frame(maxWidth: .infinity)
        #endif
    }

    /// A list row that only shows text. A television scrolls by moving
    /// focus, so on tvOS each such row takes focus, or everything below the
    /// first screen is out of reach. Elsewhere it is the row as it was.
    @ViewBuilder
    func readableRow() -> some View {
        #if os(tvOS)
        focusLift().focusable()
        #else
        self
        #endif
    }

    /// A button in a list. tvOS lifts a focused row onto a white plate, and
    /// the room's bone text vanishes on it; there the
    /// row draws its own focus instead. Elsewhere the system row is right.
    @ViewBuilder
    func listRowButton() -> some View {
        #if os(tvOS)
        buttonStyle(.tile)
        #else
        self
        #endif
    }
}

/// The trailing toolbar slot: the navigation bar's on iPhone, iPad and
/// Vision Pro; the window toolbar's on the Mac.
extension ToolbarItemPlacement {
    static var barTrailing: ToolbarItemPlacement {
        #if os(macOS)
        .primaryAction
        #elseif os(tvOS)
        .automatic
        #else
        .topBarTrailing
        #endif
    }
}

private struct FocusLift: ViewModifier {
    func body(content: Content) -> some View {
        #if os(tvOS)
        Lifted(content: content)
        #elseif os(visionOS)
        content
            .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 12, style: .continuous))
            .hoverEffect(.highlight)
        #else
        content
        #endif
    }

    #if os(tvOS)
    private struct Lifted: View {
        let content: Content
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            content
                // A plate behind, for text-only rows: brightening paper text
                // on paper changes nothing.
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.ink.opacity(isFocused ? 0.18 : 0))
                        .padding(-8)
                )
                .brightness(isFocused ? 0.06 : 0)
                .shadow(color: .black.opacity(isFocused ? 0.35 : 0),
                        radius: isFocused ? 16 : 0, y: isFocused ? 8 : 0)
                .scaleEffect(isFocused ? 1.03 : 1)
                .animation(.easeOut(duration: 0.15), value: isFocused)
        }
    }
    #endif
}

/// `.plain` with a focus effect on tvOS and a gaze highlight on visionOS. Use
/// it where `.plain` was: cards and rows that draw their own background.
struct TileButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.5)
            .focusLift()
    }
}

#if os(iOS)
/// On iPhone and iPad `.tile` *is* `.plain`, which these buttons were before
/// the other platforms arrived: the same pressed and disabled look, so the
/// port changes nothing there.
extension PrimitiveButtonStyle where Self == PlainButtonStyle {
    static var tile: PlainButtonStyle { .plain }
}
#else
extension ButtonStyle where Self == TileButtonStyle {
    static var tile: TileButtonStyle { TileButtonStyle() }
}
#endif

/// Sizes that change with the distance to the screen.
nonisolated enum Metrics {
    #if os(tvOS)
    /// Read from the sofa: type and columns grow.
    static let isTelevision = true
    /// Fixed sizes (numbers, glyph boxes, seals) grow by this on a
    /// television, which has no Dynamic Type to grow them.
    static let typeScale: CGFloat = 1.75
    #else
    static let isTelevision = false
    static let typeScale: CGFloat = 1
    #endif

    /// The largest board cell. 96 keeps an iPad board reading as a room
    /// rather than a floor plan (BoardGeometry); a television is seen from
    /// across the room, where a 3×3 lesson at 96 is a postage stamp.
    #if os(tvOS)
    static let maxCellSize: CGFloat = 220
    #elseif os(iOS)
    static let maxCellSize: CGFloat = 96
    #else
    static let maxCellSize: CGFloat = 120
    #endif

    /// The smallest control: Apple's 60pt for look-and-pinch on Vision Pro,
    /// 44pt elsewhere.
    #if os(visionOS)
    static let minTarget: CGFloat = 60
    #else
    static let minTarget: CGFloat = 44
    #endif

    /// A fixed size, grown on a television.
    static func scaled(_ size: CGFloat) -> CGFloat { size * typeScale }

    /// A fixed control size, grown on a television and never under the
    /// platform's minimum target.
    static func target(_ size: CGFloat) -> CGFloat { max(size * typeScale, minTarget) }
}

/// The verb for pressing a control in instructions: there is nothing to tap
/// on a television, and on a Mac you click.
nonisolated enum InputVerb {
    #if os(tvOS)
    static let press = "Press"
    #elseif os(macOS)
    static let press = "Click"
    #else
    static let press = "Tap"
    #endif
}

/// Whether VoiceOver is speaking, on every platform (UIKit and AppKit ask
/// differently).
@MainActor
enum VoiceOver {
    static var isRunning: Bool {
        #if os(macOS)
        NSWorkspace.shared.isVoiceOverEnabled
        #else
        UIAccessibility.isVoiceOverRunning
        #endif
    }
}
