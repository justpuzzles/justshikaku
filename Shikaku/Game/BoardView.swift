//
//  BoardView.swift
//  Shikaku
//
//  The board: one absolutely-positioned layer stack against BoardGeometry —
//  lattice → mats → clue numerals → drag preview. Deliberately split into
//  small views with explicitly-typed intermediates: three sibling views hit
//  "unable to type-check this expression in reasonable time" and the fix is
//  documented in docs/ENGINEERING.md. Do not re-inline.
//

import SwiftUI

struct BoardView: View {
    let game: ShikakuGame
    /// How far beyond the lattice touches still count, in points. RoomBoard
    /// sets this to its timber band so a drag that starts on the wood clamps
    /// into the border row/column instead of dying — border cells are the
    /// category's sore spot, and the frame is forgiving, not dead.
    var touchOutset: CGFloat = 0
    /// False for a replay or a lesson that is talking: no focus stops, no
    /// cursor, no keys.
    var interactive = true

    #if os(tvOS)
    /// The remote has no pointer: one focus stop per cell, and focus is the
    /// cursor.
    @FocusState private var focused: Cell?
    #endif
    #if os(macOS) || os(iOS)
    /// The cell under the pointer (a light ring) and the keyboard's cursor.
    @State private var hovered: Cell?
    @State private var cursor: Cell?
    #endif

    private var live: Bool { interactive && !game.didWin }

    var body: some View {
        GeometryReader { proxy in
            let geo = BoardGeometry(size: game.puzzle.size, container: proxy.size)
            ZStack(alignment: .topLeading) {
                LatticeView(geo: geo)
                MatsLayer(game: game, geo: geo)
                CluesLayer(game: game, geo: geo)
                PreviewLayer(game: game, geo: geo)
                if let hint = game.activeHint {
                    ArgumentOverlay(hint: hint, geo: geo, puzzle: game.puzzle)
                }
            }
            #if os(tvOS)
            .overlay(alignment: .topLeading) { focusStops(geo: geo) }
            #else
            #if os(visionOS)
            // Before the gesture, so a pinch-drag across these still lays a mat.
            .overlay(alignment: .topLeading) { gazeStops(geo: geo) }
            #endif
            .contentShape(Rectangle().inset(by: -touchOutset))
            .gesture(dragGesture(geo: geo))
            #endif
            #if os(macOS) || os(iOS)
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hovered = geo.cell(at: point)
                case .ended: hovered = nil
                }
            }
            .overlay(alignment: .topLeading) { pointerRings(geo: geo) }
            .boardKeys(enabled: live) { key in handle(key) }
            #endif
        }
        .aspectRatio(1, contentMode: .fit)
        #if os(tvOS)
        .onAppear {
            // Land on a real cell: a board that opens with nothing focused
            // makes the first press seem to do nothing.
            if live, focused == nil { focused = Cell(row: 0, col: 0) }
        }
        // A lesson that stops talking hands the board back: put focus on it,
        // or the player has to find the board with an up press.
        .onChange(of: live) { _, isLive in
            if isLive, focused == nil { focused = Cell(row: 0, col: 0) }
        }
        .onChange(of: focused) { _, cell in
            if let cell { game.cornerCursor(at: cell) }
        }
        // Back drops a pending corner; with none, it leaves the screen as
        // usual (a nil action lets the press through).
        .onExitCommand(perform: game.pendingCorner == nil ? nil : { game.cancelCorner() })
        #endif
        // The drawing is many positioned views; VoiceOver, Switch Control
        // and Voice Control get a plain grid of cells instead, each able to
        // place, remove and finish rectangles without a drag
        // (BoardAccessibility.swift).
        .accessibilityElement(children: .contain)
        .accessibilityChildren { BoardCellsAccessibility(game: game) }
    }

    #if os(tvOS)
    /// One invisible focusable square per cell. Select is a corner (see
    /// `ShikakuGame.pressCorner`). The ring is drawn twice, bone outside and
    /// floor inside, so it shows on the bare floor and on a green mat.
    private func focusStops(geo: BoardGeometry) -> some View {
        let n = game.puzzle.size
        // A real grid of stops, so each stop's layout frame is its cell.
        // (Offset stops, as in Nurikabe, also reach the sidebar on device.)
        return VStack(spacing: 0) {
            ForEach(0..<n, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<n, id: \.self) { col in
                        focusStop(Cell(row: row, col: col), side: geo.cellSize)
                    }
                }
            }
        }
        .padding(.leading, geo.origin.x)
        .padding(.top, geo.origin.y)
    }

    private func focusStop(_ cell: Cell, side: CGFloat) -> some View {
        Color.clear
            .frame(width: side, height: side)
            .overlay {
                if focused == cell && live {
                    ZStack {
                        Rectangle().strokeBorder(Theme.ink, lineWidth: 6)
                        Rectangle().strokeBorder(Theme.floor, lineWidth: 2).padding(6)
                    }
                }
            }
            .contentShape(Rectangle())
            .focusable(live)
            .focused($focused, equals: cell)
            .onTapGesture { if live { game.pressCorner(cell) } }
            .accessibilityHidden(true)
    }
    #endif

    #if os(visionOS)
    /// One gaze target per cell, so the cell under the eyes highlights. No
    /// gesture of their own: the board's drag sees through them.
    @ViewBuilder
    private func gazeStops(geo: BoardGeometry) -> some View {
        if live {
            let n = game.puzzle.size
            ForEach(0..<n * n, id: \.self) { i in
                let frame = geo.rect(for: Cell(row: i / n, col: i % n))
                Color.clear
                    .frame(width: frame.width, height: frame.height)
                    .contentShape(.hoverEffect, Rectangle())
                    .hoverEffect(.highlight)
                    .offset(x: frame.minX, y: frame.minY)
                    .accessibilityHidden(true)
            }
        }
    }
    #endif

    #if os(macOS) || os(iOS)
    /// A light ring under the pointer, a firm one on the keyboard's cursor.
    @ViewBuilder
    private func pointerRings(geo: BoardGeometry) -> some View {
        if live {
            ZStack(alignment: .topLeading) {
                if let hovered, hovered != cursor {
                    let f = geo.rect(for: hovered)
                    Rectangle().strokeBorder(Theme.ink.opacity(0.35), lineWidth: 2)
                        .frame(width: f.width, height: f.height)
                        .offset(x: f.minX, y: f.minY)
                }
                if let cursor {
                    let f = geo.rect(for: cursor)
                    ZStack {
                        Rectangle().strokeBorder(Theme.ink, lineWidth: 4)
                        Rectangle().strokeBorder(Theme.floor, lineWidth: 1.5).padding(4)
                    }
                    .frame(width: f.width, height: f.height)
                    .offset(x: f.minX, y: f.minY)
                }
            }
            .allowsHitTesting(false)
        }
    }

    /// Arrows move the cursor (and stretch a pending rectangle), Space or
    /// Return set a corner, Delete lifts the mat under the cursor, Escape
    /// drops the corner.
    private func handle(_ key: BoardKey) -> Bool {
        guard live else { return false }
        let n = game.puzzle.size
        switch key {
        case .move(let dRow, let dCol):
            let next = BoardKey.moved(cursor ?? hovered, dRow: dRow, dCol: dCol, size: n)
            cursor = next
            game.cornerCursor(at: next)
        case .press:
            guard let cell = cursor ?? hovered else { cursor = Cell(row: 0, col: 0); return true }
            cursor = cell
            game.pressCorner(cell)
        case .remove:
            guard let cell = cursor ?? hovered else { return false }
            cursor = cell
            _ = game.assistiveRemove(at: cell)
        case .cancel:
            return game.cancelCorner() != .nothing
        // iPhone and iPad only; the Mac's menu bar has these.
        case .undo:
            guard game.canUndo else { return false }
            game.undo()
        case .hint:
            // The hint ladder lives in `HintButton`, which answers this.
            game.hintRequests += 1
        case .tryIdea:
            // The paywall check lives in GameView, which answers this.
            guard !game.isTrying else { return false }
            game.trialRequests += 1
        case .keepTrial:
            guard game.isTrying else { return false }
            game.keepTrial()
        case .discardTrial:
            guard game.isTrying else { return false }
            game.discardTrial()
        }
        return true
    }
    #endif

    #if !os(tvOS)
    private func dragGesture(geo: BoardGeometry) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                // Anchor from startLocation, not the first onChanged location:
                // a fast flick's first event can arrive already at the
                // endpoint, which would collapse the drag into a tap.
                game.dragChanged(
                    anchor: geo.clampedCell(at: value.startLocation),
                    current: geo.clampedCell(at: value.location))
            }
            .onEnded { _ in
                game.dragEnded()
            }
    }
    #endif
}

// MARK: - Lattice

/// Graph paper on straw: fine hairlines with dots at the intersections —
/// a plan awaiting a room. Committed mats visually replace it inside their
/// bounds.
private struct LatticeView: View {
    let geo: BoardGeometry

    var body: some View {
        let lines = LatticeShape(geo: geo)
        let dots = LatticeDots(geo: geo)
        ZStack(alignment: .topLeading) {
            lines.stroke(Theme.hairline, lineWidth: 1)
            dots.fill(Theme.hairline)
        }
    }
}

private nonisolated struct LatticeShape: Shape {
    let geo: BoardGeometry

    func path(in _: CGRect) -> Path {
        var path = Path()
        let n = geo.size
        for i in 0...n {
            let x = geo.origin.x + CGFloat(i) * geo.cellSize
            path.move(to: CGPoint(x: x, y: geo.origin.y))
            path.addLine(to: CGPoint(x: x, y: geo.origin.y + geo.boardLength))
            let y = geo.origin.y + CGFloat(i) * geo.cellSize
            path.move(to: CGPoint(x: geo.origin.x, y: y))
            path.addLine(to: CGPoint(x: geo.origin.x + geo.boardLength, y: y))
        }
        return path
    }
}

private nonisolated struct LatticeDots: Shape {
    let geo: BoardGeometry

    func path(in _: CGRect) -> Path {
        var path = Path()
        let r: CGFloat = 1.6
        for row in 0...geo.size {
            for col in 0...geo.size {
                let x = geo.origin.x + CGFloat(col) * geo.cellSize
                let y = geo.origin.y + CGFloat(row) * geo.cellSize
                path.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
        return path
    }
}

// MARK: - Mats

private struct MatsLayer: View {
    let game: ShikakuGame
    let geo: BoardGeometry

    var body: some View {
        // Inside a trial: where a mat from before it was lifted, a faint
        // outline of what Discard would put back.
        ForEach(game.liftedMats, id: \.self) { lifted in
            let frame: CGRect = geo.rect(for: lifted.rect)
            Rectangle()
                .strokeBorder(Theme.inkLine.opacity(0.45),
                              style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        ForEach(game.board.placed, id: \.self) { placed in
            MatView(placed: placed, game: game, geo: geo, loose: game.isLoose(placed))
        }
        ClaimsLayer(game: game, geo: geo)
    }
}

/// One committed mat: opaque igusa fill, heri edge band, a weave running
/// along the long axis (real tatami alternate weave direction — orientation
/// is encoded, not decorated; squares get no weave), and a have/need tag when
/// the area disagrees with the clue. A conflicting mat is hatched over, not
/// reddened: in this app red means the app is teaching, and nothing else.
private struct MatView: View {
    let placed: PlacedRect
    let game: ShikakuGame
    let geo: BoardGeometry
    /// Laid inside an open trial: drawn as a mat not yet pressed down, half
    /// its colour and a dashed snap-line for an edge, so the guess reads
    /// apart from the room without a new colour (1.3).
    var loose = false

    @State private var settled = false
    /// One beat of vermilion on the edge as the mat lands — the snap of the
    /// sumitsubo line. Decays to the heri band under Motion.stringSnap.
    @State private var snapping = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let frame: CGRect = geo.rect(for: placed.rect)
        // A rule-level conflict (wrong area) always shows; a solution-level
        // mistake shows only when the player asked to see mistakes — those
        // are the locally-legal wrong mats that let a player drift.
        let conflict: Bool = game.areaConflict(placed)
            || (progress.settings.errorFeedback && game.isWrong(placed))
        // Bottom-trailing, not top-trailing: the clue numeral sits in the
        // middle of its cell, and on a two-cell mat a top-corner tag lands on
        // top of it.
        ZStack(alignment: .bottomTrailing) {
            matBody(frame: frame, conflict: conflict)
            // The have/need tag belongs to area conflicts only — a
            // solution-level mistake has the right count, just the wrong home.
            if game.areaConflict(placed) {
                conflictBadge
                    .padding(4)
            }
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
        .scaleEffect(settled || reduceMotion ? 1.0 : 1.02)
        .shadow(color: .black.opacity(settled || reduceMotion ? 0 : 0.18), radius: 6, y: 2)
        .onAppear {
            withAnimation(reduceMotion ? nil : Motion.settle) { settled = true }
            withAnimation(reduceMotion ? nil : Motion.stringSnap) { snapping = false }
        }
    }

    @ViewBuilder
    private func matBody(frame: CGRect, conflict: Bool) -> some View {
        let weave = WeaveShape(horizontal: placed.rect.width >= placed.rect.height,
                               isSquare: placed.rect.width == placed.rect.height)
        Rectangle()
            .fill(Theme.mat.opacity(loose ? 0.42 : 1))
            .overlay(weave.stroke(Theme.heri.opacity(loose ? 0 : 0.22), lineWidth: 1))
            .overlay(matInnerShadow.opacity(loose ? 0 : 1))
            .overlay {
                if loose {
                    Rectangle()
                        .strokeBorder(Theme.inkLine, style: StrokeStyle(lineWidth: 1.75, dash: [5, 4]))
                } else {
                    Rectangle()
                        .strokeBorder(snapping && !reduceMotion ? Theme.shu : Theme.heri,
                                      lineWidth: 1.5)
                }
            }
            // A mat whose area does not match its clue is hatched over rather
            // than outlined in red: eliminations are drawn in this app. The
            // hatch goes dark here — bone-on-igusa reads as woven texture,
            // which is the one thing this mark must not look like.
            .overlay {
                if conflict {
                    Hatching(pitch: 6, lineWidth: 1.25, color: .black.opacity(0.5))
                }
            }
            // The grout gap. Insetting each mat leaves a seam of floor between
            // neighbours, so two adjacent rectangles read as two laid objects
            // instead of one green region — which is both the material point
            // and, on a crowded board, genuinely easier to parse.
            .padding(1.5)
    }

    /// Mats sit *in* the room rather than on it. A one-stop gradient at each
    /// edge is enough — a real inner shadow would need a mask per mat, and at
    /// these sizes it would not read.
    private var matInnerShadow: some View {
        LinearGradient(colors: [.black.opacity(0.22), .clear],
                       startPoint: .top, endPoint: .bottom)
            .blendMode(.multiply)
            .allowsHitTesting(false)
    }

    private var conflictBadge: some View {
        let need: Int = game.puzzle.clues[placed.clueIndex].value
        return NumeralFraction(have: placed.rect.area, need: need,
                               size: geo.badgeSize * 0.8)
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .background(Theme.floor.opacity(0.92), in: Rectangle())
    }
}

/// Weave stripes along the long axis, clipped by the mat that overlays this.
private nonisolated struct WeaveShape: Shape {
    let horizontal: Bool
    let isSquare: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard !isSquare else { return path }
        let pitch: CGFloat = 6
        if horizontal {
            var y = rect.minY + pitch
            while y < rect.maxY {
                path.move(to: CGPoint(x: rect.minX + 2, y: y))
                path.addLine(to: CGPoint(x: rect.maxX - 2, y: y))
                y += pitch
            }
        } else {
            var x = rect.minX + pitch
            while x < rect.maxX {
                path.move(to: CGPoint(x: x, y: rect.minY + 2))
                path.addLine(to: CGPoint(x: x, y: rect.maxY - 2))
                x += pitch
            }
        }
        return path
    }
}

/// Hint-applied claim marks: a small heri dot in the cell's corner saying
/// "this cell belongs to that clue" — how elimination-only hint steps
/// visibly apply.
private struct ClaimsLayer: View {
    let game: ShikakuGame
    let geo: BoardGeometry

    var body: some View {
        let claims: [(Cell, Int)] = game.board.claims.sorted { $0.key < $1.key }
        ForEach(claims, id: \.0) { cell, _ in
            let frame: CGRect = geo.rect(for: cell)
            Circle()
                .fill(Theme.heri)
                .frame(width: 5, height: 5)
                .position(x: frame.minX + 7, y: frame.minY + 7)
        }
    }
}

// MARK: - Clues

private struct CluesLayer: View {
    let game: ShikakuGame
    let geo: BoardGeometry

    var body: some View {
        let satisfied: [Bool] = game.isClueSatisfied
        ForEach(Array(game.puzzle.clues.enumerated()), id: \.offset) { index, clue in
            ClueNumeral(clue: clue, isSatisfied: satisfied[index], geo: geo)
        }
    }
}

/// A satisfied clue relaxes: lighter weight, still bone.
///
/// It used to switch to `Theme.heri`, which was legible on straw and is not
/// legible on an opaque igusa mat — the two greens sit about two stops apart.
/// The mat under the numeral already says "housed"; the weight change is the
/// only signal the colour needs to carry.
private struct ClueNumeral: View {
    let clue: Clue
    let isSatisfied: Bool
    let geo: BoardGeometry

    var body: some View {
        let center: CGPoint = geo.center(for: clue.cell)
        Numeral(value: clue.value, size: geo.clueSize, relaxed: isSatisfied)
            .position(center)
            .animation(Motion.chrome, value: isSatisfied)
    }
}

// MARK: - Drag preview

private struct PreviewLayer: View {
    let game: ShikakuGame
    let geo: BoardGeometry

    var body: some View {
        if let preview = game.preview {
            SnapLineView(preview: preview, game: game, geo: geo)
        }
        if let rejected = game.rejectedPreview {
            RejectedView(rect: rejected, geo: geo)
        }
        // The first corner chosen without dragging (VoiceOver, Switch
        // Control), waiting for the second.
        if let corner = game.pendingCorner {
            let frame: CGRect = geo.rect(for: GridRect(minRow: corner.row, minCol: corner.col,
                                                       maxRow: corner.row, maxCol: corner.col))
            Rectangle()
                .strokeBorder(Theme.inkLine, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// The sumitsubo line: a taut ink rectangle tracking the finger, with a live
/// area badge once exactly one clue is inside.
private struct SnapLineView: View {
    let preview: ShikakuGame.DragPreview
    let game: ShikakuGame
    let geo: BoardGeometry

    var body: some View {
        let frame: CGRect = geo.rect(for: preview.rect)
        ZStack(alignment: .topLeading) {
            conflictWash
            Rectangle()
                .fill(Theme.inkLine.opacity(0.05))
                .overlay(Rectangle().strokeBorder(Theme.inkLine, lineWidth: 2))
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
                .animation(Motion.snapLine, value: preview.rect)
            badge(frame: frame)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var conflictWash: some View {
        ForEach(preview.conflictCells, id: \.self) { cell in
            let f: CGRect = geo.rect(for: cell)
            Hatching(pitch: 5, lineWidth: 1)
                .frame(width: f.width, height: f.height)
                .position(x: f.midX, y: f.midY)
        }
    }

    @ViewBuilder
    private func badge(frame: CGRect) -> some View {
        if let clueIndex = preview.clueIndex {
            let need: Int = game.puzzle.clues[clueIndex].value
            let have: Int = preview.rect.area
            NumeralFraction(have: have, need: need, size: geo.badgeSize,
                            color: have == need ? Theme.heri : Theme.ink)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(Theme.floor.opacity(0.92), in: Rectangle())
                .position(x: frame.midX, y: frame.minY - geo.badgeSize)
        }
    }
}

/// A rejected drag shakes off and evaporates.
private struct RejectedView: View {
    let rect: GridRect
    let geo: BoardGeometry

    @State private var shake = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let frame: CGRect = geo.rect(for: rect)
        Rectangle()
            .strokeBorder(Theme.hatch, lineWidth: 2)
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .offset(x: shake || reduceMotion ? 0 : 5)
            .opacity(shake ? 0 : 0.9)
            .onAppear {
                withAnimation(reduceMotion ? Motion.chrome : Motion.matReject) { shake = true }
            }
            .allowsHitTesting(false)
    }
}
