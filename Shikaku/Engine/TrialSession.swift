import Foundation

/// Trial mode (1.3): "what if this mat goes here?" played out as loose mats,
/// then kept or thrown away in one step.
///
/// The session remembers the position when the trial began and how deep the
/// undo stack was. Everything laid after that is tentative: Keep forgets the
/// session (the mats stay, ordinary and undoable), Discard puts the
/// remembered position back and drops the undo entries made since. Undo
/// cannot reach past the start while a trial is open, so the two never
/// disagree.
///
/// Generic over the position and Foundation-only: the same type as Just
/// Hashi 1.3's, kept identical so it can move into PuzzleKit.
nonisolated struct TrialSession<Board: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    /// The position when the trial began.
    let base: Board
    /// The undo stack's depth when the trial began.
    let undoDepth: Int

    /// Whether an undo stack of this depth may pop: only entries made inside
    /// the trial can be undone while it is open.
    func canUndo(stackDepth: Int) -> Bool {
        stackDepth > undoDepth
    }
}

extension BoardState {
    /// Mats on this board that the `base` board does not have: the loose
    /// ones of a trial.
    nonisolated func mats(notIn base: BoardState) -> [PlacedRect] {
        placed.filter { !base.placed.contains($0) }
    }
}
