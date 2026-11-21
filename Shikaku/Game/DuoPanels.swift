//
//  DuoPanels.swift
//  Shikaku
//
//  The pieces a regular-width screen has room for (an iPad, an iPhone Duo
//  open): the note on the mat being drawn, the quiet session card beside the
//  room, and Undo/Hint as wide tiles on the bottom edge.
//

import SwiftUI

/// A note on the room under the finger: its sum while drawing, how many
/// rooms are down otherwise. Two lines always, so the rail never changes
/// height mid-drag.
struct RoomNote: View {
    let game: ShikakuGame

    var body: some View {
        let (title, detail) = words
        AnnotationRail {
            VStack(alignment: .leading, spacing: Layout.s1) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(2, reservesSpace: true)
            }
        }
        .accessibilityElement(children: .combine)
        // While drawing, VoiceOver users hear the board's own announcements.
        .accessibilityHidden(game.preview != nil)
    }

    private var words: (String, String) {
        guard let preview = game.preview else {
            let laid = game.board.placed.count
            let rooms = game.puzzle.clues.count
            return ("\(laid) of \(rooms) rooms laid",
                    laid == 0 ? "Drag from corner to corner to lay the first mat." : "Drag across a mat to redraw it.")
        }
        let rect = preview.rect
        let shape = "\(rect.width) × \(rect.height)"
        guard preview.clueCount == 1, let index = preview.clueIndex else {
            return (shape, preview.clueCount == 0 ? "No number inside yet." : "A room holds exactly one number.")
        }
        let value = game.puzzle.clues[index].value
        guard rect.area == value else {
            return ("\(shape) = \(rect.area)", "This room needs \(value).")
        }
        var others: [String] = []
        for fit in game.geometricFits(forClue: index) where fit.width != rect.width || fit.height != rect.height {
            let name = "\(fit.width) × \(fit.height)"
            if !others.contains(name) { others.append(name) }
        }
        let detail = others.isEmpty
            ? "The only shape that fits this number."
            : "Also fits as " + ListFormatter.localizedString(byJoining: others).replacingOccurrences(of: " and ", with: " or ") + "."
        return ("\(value) = \(shape)", detail)
    }
}

/// The quiet card beside the room: the best time at this size, the seal
/// path, today's room.
struct RoomSessionCard: View {
    let game: ShikakuGame

    @Environment(ProgressStore.self) private var progress
    @Environment(MasteryTracker.self) private var mastery
    @Environment(TodayClock.self) private var clock

    var body: some View {
        let learned = Technique.allCases.filter { mastery.stage(for: $0) == .learned }.count
        VStack(spacing: 0) {
            row("Best \(game.size.label) \(game.difficulty.label.lowercased())",
                progress.bestTime(size: game.size, difficulty: game.difficulty).map(TimeFormatting.clock) ?? "none yet")
            Theme.hairline.frame(height: 1)
            row("Seal path", "\(learned) of \(Technique.allCases.count)")
            Theme.hairline.frame(height: 1)
            row("Today's room", progress.hasCompletedDaily(clock.today) ? "finished" : "open")
        }
        .padding(.horizontal, Layout.s4)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(Theme.inkSoft)
            Spacer(minLength: Layout.s3)
            Text(value).fontWeight(.semibold).foregroundStyle(Theme.ink).monospacedDigit()
        }
        .font(.subheadline)
        .padding(.vertical, Layout.s3)
    }
}

/// Undo or Hint as a wide tile: icon over word, 66pt tall.
struct ToolTile: View {
    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: Layout.s1) {
            Image(systemName: systemImage).font(.title3)
            Text(title).font(.caption.weight(.medium))
        }
        .frame(maxWidth: .infinity, minHeight: 66)
        .background(Theme.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
    }
}
