//
//  HintButton.swift
//  Shikaku
//
//  The hint ladder's controls: the lamp asks, asks again to climb, and the
//  banner shows each rung. Free players get the errors-only policy — the
//  locked nudge stays tappable and opens the paywall (never .disabled).
//

import SwiftUI

struct HintButton: View {
    let game: ShikakuGame
    /// A wide tile (regular-width screens) rather than the phone's lamp.
    var roomy = false

    @Environment(EntitlementStore.self) private var entitlements
    @Environment(MasteryTracker.self) private var mastery
    @Environment(PaywallPresenter.self) private var paywall

    private let engine = HintEngine()

    var body: some View {
        Button {
            advance()
        } label: {
            if roomy {
                ToolTile(title: "Hint", systemImage: game.activeHint == nil ? "lightbulb" : "lightbulb.fill")
            } else {
                Label("Hint", systemImage: game.activeHint == nil ? "lightbulb" : "lightbulb.fill")
                    .toolLabel()
                    .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel(game.activeHint == nil ? "Hint" : "More of the hint")
        // ⇧⌘H on an iPad keyboard (BoardView bumps the counter).
        .onChange(of: game.hintRequests) { advance() }
        #if os(macOS)
        // Game › Hint (⇧⌘H) climbs the same ladder.
        .focusedSceneValue(\.hintAction, BoardAction(enabled: !game.didWin, perform: advance))
        #endif
    }

    private func advance() {
        let policy = FeatureGate.hintPolicy(unlocked: entitlements.isUnlocked)
        if let current = game.activeHint {
            if current.isLocked {
                paywall.present(.teachingHints)
                return
            }
            game.activeHint = engine.escalate(
                current, for: game, mastery: mastery, policy: policy)
        } else {
            // A hint always checks for mistakes first, whatever "Show
            // mistakes" says: that setting only hides the hatching on the
            // board. The solver reasons from the mats on the board, so with
            // a wrong mat there it taught false steps and Apply laid wrong
            // mats (audit SK2, live until 1.3 (13)).
            game.activeHint = engine.hint(for: game, mastery: mastery, policy: policy)
        }
    }
}

/// The rung under the board: hint text, and Apply at the top of the ladder.
struct HintBanner: View {
    private func announce(_ hint: Hint) {
        AccessibilityNotification.Announcement(BoardSpeech.spokenHint(hint)).post()
    }

    let game: ShikakuGame

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let engine = HintEngine()

    var body: some View {
        if let hint = game.activeHint {
            // Scrolls when the layout gives it less height than it needs (a
            // long hint at accessibility sizes keeps the board usable).
            ViewThatFits(in: .vertical) {
                rail(hint)
                ScrollView { rail(hint) }
            }
            // Under Reduce Motion the banner fades instead of sliding up.
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            // Spoken with positions, since the drawn marks it refers to
            // ("the marked cell") can't be seen; re-spoken on every rung.
            .onAppear { announce(hint) }
            .onChange(of: hint) { _, now in announce(now) }
        }
    }

    private func rail(_ hint: Hint) -> some View {
        AnnotationRail(marked: true) {
            HStack(alignment: .firstTextBaseline, spacing: Layout.s3) {
                Text(hint.text)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if hint.level == .resolution && (hint.step?.placement != nil
                    || hint.isError || !(hint.step?.eliminations.isEmpty ?? true)) {
                    Button("Apply") {
                        engine.apply(hint, to: game)
                        game.activeHint = nil
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.heri)
                    .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget)
                    .contentShape(Rectangle())
                    .bareButton()
                }
                Button {
                    game.activeHint = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget)
                }
                .bareButton()
                .accessibilityLabel("Dismiss hint")
            }
        }
    }
}
