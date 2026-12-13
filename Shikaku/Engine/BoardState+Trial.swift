import Foundation

// Trial mode (1.3) runs on PuzzleKit's `TrialSession` since 1.4 (the same
// type, moved into the kit with Hashi's and Nurikabe's copies; its saved
// shape, `base` and `undoDepth`, is unchanged, so 1.3 saves decode).

extension BoardState {
    /// Mats on this board that the `base` board does not have: the loose
    /// ones of a trial.
    nonisolated func mats(notIn base: BoardState) -> [PlacedRect] {
        placed.filter { !base.placed.contains($0) }
    }
}
