// Finds generated 5x5 boards for the "Reading the room" lessons (1.4).
// swiftc -O -o /tmp/strat Shikaku/Engine/*.swift "$(Tools/puzzlekit-sources.sh)"/*.swift Tools/StrategyBoards/main.swift
// /tmp/strat corners|big|shapes2|follow|try   (StrategyLessons.swift notes the seed and tier used)

import Foundation
// Finds 5x5 boards for the strategy lessons.
func cands(_ p: Puzzle, _ placed: [Int] = []) -> [[GridRect]] {
    var s = SolverState(puzzle: p)
    for i in placed { s.apply(placement: Placement(clueIndex: i, rect: p.solution[i])) }
    return s.candidates.enumerated().map { s.placed[$0.offset] != nil ? [] : $0.element }
}
func onEdge(_ c: Cell, _ n: Int) -> Bool { c.row == 0 || c.col == 0 || c.row == n-1 || c.col == n-1 }
func isCorner(_ c: Cell, _ n: Int) -> Bool { (c.row == 0 || c.row == n-1) && (c.col == 0 || c.col == n-1) }
func spec(_ p: Puzzle) -> String {
    p.solution.enumerated().map { i, r in "[\(r.minRow), \(r.minCol), \(r.maxRow), \(r.maxCol), \(p.clues[i].cell.row), \(p.clues[i].cell.col)]" }.joined(separator: ",\n")
}
func grid(_ p: Puzzle) -> String {
    var g = Array(repeating: Array(repeating: " .", count: p.size), count: p.size)
    for c in p.clues { g[c.cell.row][c.cell.col] = String(format: "%2d", c.value) }
    return g.map { $0.joined(separator: " ") }.joined(separator: "\n")
}
let mode = CommandLine.arguments.dropFirst().first ?? "corners"
var shown = 0
for seed in UInt64(1)...3000 where shown < 3 {
    for tier in (mode == "try" ? [Difficulty.deep, .severe] : mode == "shapes" ? [Difficulty.gentle, .steady, .sharp] : [Difficulty.gentle, .steady]) {
        let r = ShikakuGenerator.generate(size: .five, tier: tier, seed: seed)
        if r.isFallback { continue }
        let p = r.puzzle, n = p.size, c = cands(p)
        var why = ""
        switch mode {
        case "corners":
            // a corner clue with 1 fit, and an inner clue of the same value with >= 4
            for (i, ci) in p.clues.enumerated() where isCorner(ci.cell, n) && c[i].count == 1 && ci.value >= 3 {
                if let j = p.clues.indices.first(where: { p.clues[$0].value == ci.value && !onEdge(p.clues[$0].cell, n) && c[$0].count >= 4 }) {
                    why = "corner clue \(i) (\(ci.value)) 1 fit; inner clue \(j) \(c[j].count) fits"
                }
            }
        case "big":
            let big = p.clues.indices.max(by: { p.clues[$0].value < p.clues[$1].value })!
            let smallOK = p.clues.indices.filter { p.clues[$0].value <= 3 && p.clues[$0].value > 1 }.allSatisfy { c[$0].count >= 2 }
            if p.clues[big].value >= 6, c[big].count == 1, smallOK, p.clues.filter({ $0.value == 1 }).isEmpty {
                why = "big clue \(big) (\(p.clues[big].value)) 1 fit; small ones all >=2"
            }
        case "shapes":
            for (i, ci) in p.clues.enumerated() where [4, 6, 8].contains(ci.value) && c[i].count == 1 && p.solution[i].width > 1 && p.solution[i].height > 1 {
                let free = Candidates.rects(forClue: i, in: Puzzle(size: n, clues: [ci], solution: [p.solution[i]])).count
                if free >= 4 { why = "clue \(i) (\(ci.value)) 1 fit of \(free) on an empty board" }
            }
        case "shapes2":
            var budget = 10_000
            let res = LogicalSolver.solve(puzzle: p, budget: &budget)
            var pre: [Int] = []
            for step in res.trace {
                if let pl = step.placement {
                    let r = p.solution[pl.clueIndex], v = p.clues[pl.clueIndex].value
                    if why.isEmpty, [4, 6, 8].contains(v), r.width > 1, r.height > 1, pre.count >= 1, pre.count <= 3,
                       step.technique == .onlyFit, cands(p, pre)[pl.clueIndex].count == 1 {
                        why = "preplace \(pre); then clue \(pl.clueIndex) (\(v)) as \(r.width)x\(r.height), only fit"
                    }
                    pre.append(pl.clueIndex)
                }
            }
        case "follow":
            for (i, _) in p.clues.enumerated() where c[i].count == 1 {
                let after = cands(p, [i])
                for (j, _) in p.clues.enumerated() where j != i && c[j].count >= 3 && after[j].count == 1 {
                    let a = p.solution[i], b = p.solution[j]
                    let touch = !(a.maxRow + 1 < b.minRow || b.maxRow + 1 < a.minRow || a.maxCol + 1 < b.minCol || b.maxCol + 1 < a.minCol)
                    if touch { why = "place \(i) (\(p.clues[i].value)); then \(j) (\(p.clues[j].value)) goes \(c[j].count)->1" }
                }
            }
        case "try":
            var budget = 10_000
            let res = LogicalSolver.solve(puzzle: p, budget: &budget)
            if let k = res.trace.firstIndex(where: { $0.technique == .strandedCell }), k <= 8 {
                let pre = res.trace[..<k].compactMap { $0.placement?.clueIndex }
                why = "stranded step \(k); preplace \(pre); step \(res.trace[k].explanation)"
            }
        default: break
        }
        if !why.isEmpty {
            shown += 1
            print("== seed \(seed) \(tier) grade \(r.grade): \(why)\n\(grid(p))\n\(spec(p))\n")
            break
        }
    }
}
