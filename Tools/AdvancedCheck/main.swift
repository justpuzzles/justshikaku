// Measures candidate advanced techniques (Shikaku 1.4 research, 2026-12-13).
// swiftc -O -o /tmp/advcheck Shikaku/Engine/*.swift "$(Tools/puzzlekit-sources.sh)"/*.swift Tools/AdvancedCheck/main.swift && /tmp/advcheck
// Result 2026-12-13: crowded out 0% (subsumed); two claimants beyond No Orphans on
// 18%/39% of 7x7 deep/severe and 30%/45% of 10x10 deep/severe boards.

import Foundation
// Measures two candidate advanced techniques on Deep/Severe boards, at the
// states where the core solver's next step is one of its three hardest.

/// Crowded out: a candidate of B that overlaps every live candidate of some A.
func crowdedOut(_ p: Puzzle, _ s: SolverState) -> Int {
    var hits = 0
    for b in p.clues.indices where s.placed[b] == nil {
        for rb in s.candidates[b] {
            for a in p.clues.indices where a != b && s.placed[a] == nil && !s.candidates[a].isEmpty {
                if s.candidates[a].allSatisfy({ $0.overlaps(rb) }) { hits += 1; break }
            }
        }
    }
    return hits
}

/// No Orphans (T6) would already kill `rect` for `clue`: committing it
/// leaves some uncovered cell that no surviving candidate reaches.
func strands(_ p: Puzzle, _ s: SolverState, _ clue: Int, _ rect: GridRect) -> Bool {
    let n = p.size
    for r in 0..<n { for c in 0..<n {
        let cell = Cell(row: r, col: c)
        if s.isCovered(cell) || rect.contains(cell) { continue }
        var reached = false
        for k in p.clues.indices where k != clue && s.placed[k] == nil {
            if s.candidates[k].contains(where: { $0.contains(cell) && !$0.overlaps(rect) }) { reached = true; break }
        }
        if !reached { return true }
    }}
    return false
}

/// Two claimants: cells reachable only by A or B (and by at least one) must
/// be covered by A ∪ B. A candidate of A with no disjoint candidate of B
/// completing that cover is impossible.
func twoClaimants(_ p: Puzzle, _ s: SolverState) -> Int {
    let n = p.size
    let masks = s.reachMask(size: n)
    var hits = 0
    let open = p.clues.indices.filter { s.placed[$0] == nil }
    for ai in 0..<open.count {
        for bi in (ai + 1)..<open.count {
            let a = open[ai], b = open[bi]
            var cells: [Cell] = []
            for r in 0..<n { for c in 0..<n {
                let cell = Cell(row: r, col: c)
                if s.isCovered(cell) { continue }
                let m = masks[r * n + c]
                if m.isEmpty { continue }
                var onlyAB = true
                for k in open where m.contains(k) && k != a && k != b { onlyAB = false; break }
                if onlyAB && m.contains(a) && m.contains(b) && m.count == 2 { cells.append(cell) }
            }}
            // Only interesting when both reach some of these cells.
            guard cells.contains(where: { masks[$0.row * n + $0.col].contains(a) && masks[$0.row * n + $0.col].contains(b) }) else { continue }
            func covers(_ x: GridRect, _ y: GridRect) -> Bool { cells.allSatisfy { x.contains($0) || y.contains($0) } }
            for ra in s.candidates[a] where !s.candidates[b].contains(where: { !$0.overlaps(ra) && covers(ra, $0) }) && !strands(p, s, a, ra) { hits += 1 }
            for rb in s.candidates[b] where !s.candidates[a].contains(where: { !$0.overlaps(rb) && covers($0, rb) }) && !strands(p, s, b, rb) { hits += 1 }
        }
    }
    return hits
}

let hard: Set<Technique> = [.soleOwner, .strandedCell, .corridorCount]
for size in [BoardSize.seven, .ten] {
    for tier in [Difficulty.deep, .severe] {
        var boards = 0, boardsWithHard = 0, hardSteps = 0
        var coBoards = 0, coSteps = 0, tcBoards = 0, tcSteps = 0
        var seed: UInt64 = 1
        while boards < (size == .seven ? 150 : 60) {
            let r = ShikakuGenerator.generate(size: size, tier: tier, seed: seed); seed += 1
            if r.isFallback { continue }
            boards += 1
            var s = SolverState(puzzle: r.puzzle)
            var co = false, tc = false, anyHard = false
            for step in r.trace {
                if hard.contains(step.technique) {
                    anyHard = true; hardSteps += 1
                    if crowdedOut(r.puzzle, s) > 0 { coSteps += 1; co = true }
                    if twoClaimants(r.puzzle, s) > 0 { tcSteps += 1; tc = true }
                }
                s.apply(step: step)
            }
            if anyHard { boardsWithHard += 1 }
            if co { coBoards += 1 }
            if tc { tcBoards += 1 }
        }
        func pct(_ a: Int, _ b: Int) -> String { b == 0 ? "-" : String(format: "%.0f%%", 100.0 * Double(a) / Double(b)) }
        print("\(size.rawValue)x\(size.rawValue) \(tier): boards \(boards), with a hard step \(boardsWithHard), hard steps \(hardSteps) | crowded out: boards \(pct(coBoards, boards)), hard steps \(pct(coSteps, hardSteps)) | two claimants: boards \(pct(tcBoards, boards)), hard steps \(pct(tcSteps, hardSteps))")
    }
}
