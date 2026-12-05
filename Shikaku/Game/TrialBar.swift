//
//  TrialBar.swift
//  Shikaku
//
//  Shown while a trial is open (1.3): what the loose mats mean, and the two
//  ways out. Discard puts the room back as it was when the trial began; Keep
//  makes the loose mats ordinary ones.
//

import SwiftUI

struct TrialBar: View {
    let game: ShikakuGame

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AnnotationRail {
            VStack(alignment: .leading, spacing: Layout.s2) {
                HStack(spacing: Layout.s2) {
                    Image(systemName: "square.dashed")
                        .foregroundStyle(Theme.inkSoft)
                        .accessibilityHidden(true)
                    Text("Trying an idea")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                }
                Text("Loose mats are the guess. Follow it; if it breaks, discard it and the room goes back to where you began.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Layout.s4) {
                    Button("Discard") { game.discardTrial() }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityHint("Lifts every loose mat and puts the room back")
                    Spacer(minLength: 0)
                    Button("Keep") { game.keepTrial() }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.heri)
                        .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget)
                        .contentShape(Rectangle())
                        .bareButton()
                        .accessibilityHint("The loose mats become ordinary mats")
                }
            }
        }
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        // The spoken "Trying an idea", "Kept" and "Discarded" come from
        // ShikakuGame's begin/keep/discard, so they are said once, whichever
        // way the trial was opened or closed (button, menu, keyboard).
    }
}
