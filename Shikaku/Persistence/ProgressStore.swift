import Foundation
import Observation

/// A paused game, whole. `nonisolated`: it is pure Codable data built from
/// engine types, and it must be decodable wherever it is needed (the engine
/// side of a resume, tests) without hopping to the main actor.
///
/// `sizeRaw`/`difficultyRaw` rather than the enums, so a future enum case
/// change degrades to "couldn't resume" instead of "couldn't decode anything
/// stored under this key".
nonisolated struct GameSnapshot: Codable, Sendable, Equatable {
    var puzzle: Puzzle
    var board: BoardState
    var elapsedSeconds: Int
    var sizeRaw: Int
    var difficultyRaw: Int
    var hintsUsed: Int
    // 1.3: optional so 1.1 and 1.2 saves still decode.
    /// The solve so far, for the replay after the win.
    var history: [ShikakuGame.SolveMove]? = nil
    /// The last undo steps (at most `ShikakuGame.savedUndoLimit`, or
    /// `dailySavedUndoLimit` for a daily).
    var undo: [ShikakuGame.Position]? = nil
    /// Clues already credited toward mastery (anti-farming across a resume).
    var creditedClues: [Int]? = nil
    /// An open trial (`TrialSession`).
    var trial: TrialSession<ShikakuGame.Position>? = nil
}

/// Today's room, left half-finished. Its own slot, keyed by the day: the
/// daily never shared the free-play slot (Continue is a free-play card), so
/// until 1.1 leaving the daily lost the board and reset its clock.
nonisolated struct DailySave: Codable, Sendable, Equatable {
    var day: DayKey
    var snapshot: GameSnapshot
}

/// Per-technique mastery counters. `unaided` only counts deductions made
/// without help — `creditedCells` survives undo, so place/undo/place is
/// indistinguishable from a fresh deduction (the anti-farming invariant).
nonisolated struct TechniqueMastery: Codable, Sendable, Equatable {
    var seen = 0
    var drilled = 0
    var unaided = 0
}

/// Mastery, keyed by `Technique.rawValue`. Tracking runs for free players too
/// — only the *display* is behind the unlock — so nothing is lost when they
/// buy.
nonisolated struct MasteryState: Codable, Sendable, Equatable {
    var perTechnique: [Int: TechniqueMastery] = [:]
}

/// All persisted progress: settings, best times, stats, mastery, the daily
/// streak, and the in-progress games (free play and the daily, apart).
/// UserDefaults + Codable, versioned keys.
@Observable @MainActor
final class ProgressStore {
    private let defaults: UserDefaults

    /// Every Codable domain gets its own key, deliberately: a schema break in
    /// one (say, `Stats` grows a field badly) throws away that one blob and
    /// leaves settings, best times, and the saved game standing. One combined
    /// blob would take them all down together.
    private enum Key {
        static let settings = "shikaku.settings.v1"
        static let saveGame = "shikaku.saveGame.v1"
        /// 1.1–1.2: one slot for whichever day was played last. Read once
        /// and moved into `dailySaves`.
        static let dailySave = "shikaku.dailySave.v1"
        /// 1.3: a slot per day.
        static let dailySaves = "shikaku.dailySaves.v2"
        static let stats = "shikaku.stats.v1"
        static let bestTimes = "shikaku.bestTimes.v1"
        static let mastery = "shikaku.mastery.v1"
        static let lastPlayed = "shikaku.lastPlayed.v1"
        static let daily = "shikaku.daily.v1"
        static let hintTrend = "shikaku.hintTrend.v1"
        static let lastSolve = "shikaku.lastSolve.v1"
        static let climb = "shikaku.climb.v1"
        static let weeks = "shikaku.weeks.v1"
        /// 1.4: finished "Reading the room" lessons, by raw value.
        static let strategy = "shikaku.strategy.v1"
    }

    /// The size/difficulty the player last started a game with, so the pickers
    /// come back where they left them and the cache can warm the right key.
    struct GameChoice: Codable, Hashable {
        let size: BoardSize
        let difficulty: Difficulty
    }

    /// The player's most recent finished room, with every mat's commit
    /// order and provenance — the raw material of "the proof" replay.
    struct LastSolve: Codable, Equatable {
        var puzzle: Puzzle
        var moves: [ShikakuGame.SolveMove]
        var sizeRaw: Int
        var difficultyRaw: Int
        var seconds: Int
    }

    struct Settings: Codable, Equatable {
        var hapticsEnabled = true
        /// Whether committed-but-wrong rectangles get feedback. Wrong-area
        /// rectangles are allowed to commit at all because the free hint tier
        /// needs errors to exist — see docs/MONETIZATION.md.
        var errorFeedback = true
        /// 1.4: progress through iCloud, opt-in. Optional so older settings
        /// still decode; nil means off.
        var iCloudSync: Bool? = nil
    }

    /// One (size, difficulty) slot. Raw values rather than the enums for the
    /// same schema-degradation reason as `GameSnapshot`.
    struct SolveKey: Hashable, Codable {
        let sizeRaw: Int
        let difficultyRaw: Int

        init(size: BoardSize, difficulty: Difficulty) {
            sizeRaw = size.rawValue
            difficultyRaw = difficulty.rawValue
        }
    }

    struct Stats: Codable, Equatable {
        var totalSolves = 0
        var totalHintsUsed = 0
        var solvesBySizeAndDifficulty: [SolveKey: Int] = [:]
        /// Hints taken in solved games, by `Difficulty.rawValue` — the
        /// hints-taken trend is the number that proves the app works.
        var hintsByDifficulty: [Int: Int] = [:]
    }

    /// Seconds, by (size, difficulty).
    private(set) var bestTimes: [SolveKey: Int] = [:]
    private(set) var stats = Stats()
    /// Mirrors the persisted save. Held as observable state rather than re-read
    /// on demand so the Continue card appears the moment a game is saved —
    /// reading UserDefaults inside a view body never invalidates it. This is
    /// the family invariant; do not turn it into a computed defaults read.
    private(set) var savedGame: GameSnapshot?
    /// Half-finished dailies, one per day, the most recently played last.
    private(set) var dailySaves: [DailySave] = []
    /// Days kept at once: the week strip and the archive rarely leave more
    /// than a few rooms open.
    static let dailySaveLimit = 8
    private(set) var lastPlayed: GameChoice?
    private(set) var mastery = MasteryState()
    /// PuzzleKit's record since 1.2, under the 1.1 key. 1.1 stored whole
    /// seconds; PuzzleKit stores `TimeInterval`, and JSON writes a whole
    /// number either way, so the record reads and writes in both versions.
    private(set) var daily = DailyRecord()
    /// Hints taken per solved room, most recent last, capped — the series
    /// behind Home's trend line. The one number that proves the app works:
    /// it should fall as the techniques land.
    private(set) var hintTrend: [Int] = []
    private(set) var lastSolve: LastSolve?
    /// Most rooms finished in one Climb run.
    private(set) var climbBest: Int = 0
    /// ISO-week keys ("2026-W35") for every calendar week whose seven
    /// dailies were all finished.
    private(set) var weeklySeals: [String] = []
    /// "Reading the room" lessons finished (1.4).
    private(set) var strategyLessonsDone: Set<Int> = []
    var settings = Settings() {
        didSet { save(settings, key: Key.settings) }
    }

    init(userDefaults: UserDefaults = .standard) {
        self.defaults = userDefaults
        bestTimes = load([SolveKey: Int].self, key: Key.bestTimes) ?? [:]
        stats = load(Stats.self, key: Key.stats) ?? Stats()
        settings = load(Settings.self, key: Key.settings) ?? Settings()
        savedGame = load(GameSnapshot.self, key: Key.saveGame)
        if let saves = load([DailySave].self, key: Key.dailySaves) {
            dailySaves = saves
        } else if let old = load(DailySave.self, key: Key.dailySave) {
            dailySaves = [old]
            save(dailySaves, key: Key.dailySaves)
            defaults.removeObject(forKey: Key.dailySave)
        }
        lastPlayed = load(GameChoice.self, key: Key.lastPlayed)
        mastery = load(MasteryState.self, key: Key.mastery) ?? MasteryState()
        daily = load(DailyRecord.self, key: Key.daily) ?? DailyRecord()
        hintTrend = load([Int].self, key: Key.hintTrend) ?? []
        lastSolve = load(LastSolve.self, key: Key.lastSolve)
        climbBest = load(Int.self, key: Key.climb) ?? 0
        weeklySeals = load([String].self, key: Key.weeks) ?? []
        strategyLessonsDone = load(Set<Int>.self, key: Key.strategy) ?? []
    }

    // MARK: - iCloud sync (1.4)

    /// What this device would send.
    var syncPayload: SyncPayload {
        SyncPayload(
            daily: daily,
            bestTimes: Dictionary(uniqueKeysWithValues: bestTimes.map {
                ("\($0.key.sizeRaw)-\($0.key.difficultyRaw)", $0.value)
            }),
            mastery: mastery,
            weeklySeals: weeklySeals.sorted(),
            climbBest: climbBest,
            strategyDone: strategyLessonsDone.sorted())
    }

    /// Merges what another device sent; saves and reports what changed here.
    @discardableResult
    func absorb(_ remote: SyncPayload) -> Bool {
        let local = syncPayload
        let merged = SyncPayload.merged(local, remote)
        guard merged != local else { return false }
        if merged.daily != daily { daily = merged.daily; save(daily, key: Key.daily) }
        var times: [SolveKey: Int] = [:]
        for (key, seconds) in merged.bestTimes {
            let parts = key.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 2, let size = BoardSize(rawValue: parts[0]),
                  let difficulty = Difficulty(rawValue: parts[1]) else { continue }
            times[SolveKey(size: size, difficulty: difficulty)] = seconds
        }
        if times != bestTimes { bestTimes = times; save(bestTimes, key: Key.bestTimes) }
        if merged.mastery != mastery { mastery = merged.mastery; save(mastery, key: Key.mastery) }
        if merged.weeklySeals != weeklySeals { weeklySeals = merged.weeklySeals; save(weeklySeals, key: Key.weeks) }
        if merged.climbBest != climbBest { climbBest = merged.climbBest; save(climbBest, key: Key.climb) }
        let done = Set(merged.strategyDone)
        if done != strategyLessonsDone { strategyLessonsDone = done; save(done, key: Key.strategy) }
        return true
    }

    func recordStrategyLesson(_ lesson: StrategyLesson) {
        guard strategyLessonsDone.insert(lesson.rawValue).inserted else { return }
        save(strategyLessonsDone, key: Key.strategy)
    }

    func recordClimb(rooms: Int) {
        guard rooms > climbBest else { return }
        climbBest = rooms
        save(rooms, key: Key.climb)
    }

    /// Awards the weekly seal when all seven days of `week` are complete.
    /// Called after each daily win; idempotent.
    func awardWeekIfComplete(containing day: DayKey) {
        let week = Self.weekDays(containing: day)
        guard week.allSatisfy({ hasCompletedDaily($0) }) else { return }
        let key = Self.weekKey(of: day)
        guard !weeklySeals.contains(key) else { return }
        weeklySeals.append(key)
        save(weeklySeals, key: Key.weeks)
    }

    /// Monday through Sunday of the week containing `day` (Zeller weekday).
    nonisolated static func weekDays(containing day: DayKey) -> [DayKey] {
        // Back to Monday (weekday 2), then six days forward, by pure date
        // arithmetic. 1.1 stepped with `Calendar.current`, which is the
        // phone's calendar and could land on a non-Gregorian day key.
        let monday = day.adding(days: -((DailySeed.weekday(of: day) + 5) % 7))
        return (0..<7).map { monday.adding(days: $0) }
    }

    nonisolated static func weekKey(of day: DayKey) -> String {
        let monday = weekDays(containing: day)[0]
        return monday.isoString
    }

    func recordLastSolve(_ solve: LastSolve) {
        lastSolve = solve
        save(solve, key: Key.lastSolve)
    }

    // MARK: - Daily streak (PuzzleKit's DailyRecord, under the 1.1 key)

    func hasCompletedDaily(_ day: DayKey) -> Bool {
        daily.hasCompleted(day)
    }

    func dailyTime(_ day: DayKey) -> Int? {
        daily.time(for: day).map { Int($0.rounded()) }
    }

    /// The streak to *show*: 0 when the chain is already broken (yesterday
    /// missed), even before today is played. Computed, never stored —
    /// storage would go stale at midnight.
    func displayStreak(today: DayKey) -> Int {
        daily.displayStreak(today: today)
    }

    /// Records a completed daily. Idempotent per day (a replay records
    /// nothing); a missed day of the week finished late keeps its time and
    /// leaves the streak alone.
    @discardableResult
    /// `today` from the app's `TodayClock`. Since PuzzleKit 0.2 a day older
    /// than yesterday keeps its time but never moves the streak (audit SK3:
    /// the week strip let a player build a seven-day streak in one sitting).
    func recordDailyCompleted(day: DayKey, seconds: Int,
                              today: DayKey = DayKey(date: Date())) -> DailyOutcome {
        let outcome = daily.record(day: day, time: TimeInterval(seconds), today: today)
        if !outcome.isReplay {
            save(daily, key: Key.daily)
        }
        return outcome
    }

    /// Records the *requested* size/difficulty for a new game.
    func recordLastPlayed(size: BoardSize, difficulty: Difficulty) {
        let choice = GameChoice(size: size, difficulty: difficulty)
        guard choice != lastPlayed else { return }
        lastPlayed = choice
        save(choice, key: Key.lastPlayed)
    }

    // MARK: - Best times / stats

    func bestTime(size: BoardSize, difficulty: Difficulty) -> Int? {
        bestTimes[SolveKey(size: size, difficulty: difficulty)]
    }

    /// Records a solve; returns true when it's a new best time.
    ///
    /// `isRecord` is computed BEFORE the table is updated. Re-deriving it
    /// after the update ("is my time the one in the table?") claims a record
    /// on an exact tie — equal times overwrite and then look like the best.
    @discardableResult
    func recordSolve(size: BoardSize, difficulty: Difficulty,
                     seconds: Int, hintsUsed: Int) -> Bool {
        let key = SolveKey(size: size, difficulty: difficulty)
        stats.totalSolves += 1
        stats.totalHintsUsed += hintsUsed
        stats.solvesBySizeAndDifficulty[key, default: 0] += 1
        stats.hintsByDifficulty[difficulty.rawValue, default: 0] += hintsUsed
        save(stats, key: Key.stats)

        hintTrend.append(hintsUsed)
        if hintTrend.count > 20 { hintTrend.removeFirst(hintTrend.count - 20) }
        save(hintTrend, key: Key.hintTrend)

        let isRecord = bestTimes[key].map { seconds < $0 } ?? true
        if isRecord {
            bestTimes[key] = seconds
            save(bestTimes, key: Key.bestTimes)
        }
        return isRecord
    }

    // MARK: - Save game

    /// Called on board change + scene backgrounding + disappear — never
    /// phase-change-only (the family invariant).
    func save(_ snapshot: GameSnapshot) {
        savedGame = snapshot
        save(snapshot, key: Key.saveGame)
    }

    func clearSavedGame() {
        savedGame = nil
        defaults.removeObject(forKey: Key.saveGame)
    }

    /// After a win outside the daily: the Continue slot goes only when it
    /// holds the room just won. A technique room (`featuring`) never writes
    /// the slot, and until 1.3 (13) its win cleared whatever was there, so a
    /// half-finished 10×10 vanished from Continue (audit SK1).
    func clearSavedGame(afterWinning puzzle: Puzzle, featuring: Technique?) {
        guard featuring == nil, savedGame?.puzzle == puzzle else { return }
        clearSavedGame()
    }

    // MARK: - Daily save

    /// `hasProgress: false` (a room opened and left without a mat) writes
    /// nothing unless that day already has a save (its clock moves on).
    /// Each day has its own slot since 1.3: until then one slot served every
    /// day, so a mat on Monday's room replaced today's half-finished board.
    ///
    /// A finished day writes nothing: its replay starts fresh and could never
    /// read the save back (`dailySnapshot(for:)`), yet the save took one of
    /// the `dailySaveLimit` slots and evicted a real half-finished day.
    func saveDaily(_ snapshot: GameSnapshot, day: DayKey, hasProgress: Bool = true) {
        guard !hasCompletedDaily(day) else {
            clearDailySave(for: day)
            return
        }
        let existing = dailySaves.firstIndex { $0.day == day }
        guard hasProgress || existing != nil else { return }
        if let existing { dailySaves.remove(at: existing) }
        dailySaves.append(DailySave(day: day, snapshot: snapshot))
        if dailySaves.count > Self.dailySaveLimit {
            dailySaves.removeFirst(dailySaves.count - Self.dailySaveLimit)
        }
        save(dailySaves, key: Key.dailySaves)
    }

    /// The half-finished board for `day`, or nil when there is none or the
    /// day is already finished (a finished day replays fresh).
    func dailySnapshot(for day: DayKey) -> GameSnapshot? {
        guard !hasCompletedDaily(day) else { return nil }
        return dailySaves.last { $0.day == day }?.snapshot
    }

    /// Drops one day's save (that day was just finished).
    func clearDailySave(for day: DayKey) {
        guard dailySaves.contains(where: { $0.day == day }) else { return }
        dailySaves.removeAll { $0.day == day }
        save(dailySaves, key: Key.dailySaves)
    }

    // MARK: - Mastery (used by MasteryTracker)

    /// Every mastery mutation goes through here so it cannot forget to
    /// persist, and `mastery` stays observable state with one writer.
    func updateMastery(_ mutate: (inout MasteryState) -> Void) {
        mutate(&mastery)
        save(mastery, key: Key.mastery)
    }

    // MARK: - Codable plumbing

    private func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func save(_ value: some Encodable, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}
