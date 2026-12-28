import ChessCore
import Foundation
import Testing

@testable import Chess

/// Small positions, each before the last move of the opponent.
private nonisolated enum Row {
  static let backRank = "rook,6k1/pp3ppp/8/3n4/8/8/r4PPP/3R2K1 b - - 0 1,d5c3 d1d8,900,mateIn1 endgame"
  /// Either rook gives mate.
  static let twoMates =
    "twoMates,6k1/pp3ppp/8/3n4/8/8/r4PPP/3RR1K1 b - - 0 1,d5c3 d1d8,1000,mateIn1"
  static let mateIn2 =
    "mateIn2,1r4k1/p4ppp/8/8/8/8/3Q1PPP/3R2K1 b - - 0 1,b8a8 d2d8 a8d8 d1d8,1200,mateIn2 sacrifice"
  static let promotion = "promotion,6k1/p3Pppp/8/8/8/8/5PPP/6K1 b - - 0 1,a7a6 e7e8q,1100,mateIn1 promotion"
  static let castling = "castling,4k3/8/8/8/8/8/8/4K2R b K - 0 1,e8f8 e1g1,1400,castling"
  static let black =
    "black,rnbqkbnr/pppp1ppp/8/4p3/8/5P2/PPPPP1PP/RNBQKBNR w KQkq - 0 2,g2g4 d8h4,600,mateIn1"
  static let all = [backRank, twoMates, mateIn2, promotion, castling, black]
}

private func move(_ uci: String) -> Move { Move(uci: uci)! }
private func library(_ rows: [String]) -> PuzzleLibrary {
  PuzzleLibrary(csv: (["id,fen,moves,rating,themes"] + rows).joined(separator: "\n"))
}

/// Puzzles that differ only in name and rating.
private func many(_ ratings: some Sequence<Int>) -> [String] {
  ratings.enumerated().map { index, rating in
    Row.backRank.replacing("rook,", with: "p\(index),").replacing(",900,", with: ",\(rating),")
  }
}

@MainActor @Suite struct PuzzleParsingTests {
  @Test func readsARow() throws {
    let puzzle = try #require(Puzzle(row: Row.backRank))
    #expect(puzzle.id == "rook")
    #expect(puzzle.rating == 900)
    #expect(puzzle.themes.map(\.rawValue) == ["mateIn1", "endgame"])
    #expect(puzzle.moves.map(\.uci) == ["d5c3", "d1d8"])
    #expect(puzzle.playerSide == .white)
    #expect(puzzle.position.fen.hasPrefix("6k1/pp3ppp/8/8/8/2n5/r4PPP/3R2K1 w"))
    #expect(puzzle.position.playing(move("d1d8")).isCheckmate)
  }

  @Test func theOtherSideCanBeThePlayer() throws {
    let puzzle = try #require(Puzzle(row: Row.black))
    #expect(puzzle.playerSide == .black)
    #expect(puzzle.position.turn == .black)
  }

  @Test(arguments: Row.all) func allPositionsAreSound(row: String) {
    #expect(Puzzle(row: row) != nil)
  }

  nonisolated static let damaged = [
    "", ",", ",,,,", "hello", "a,b,c,d,e",
    // Missing and additional fields.
    "x,6k1/pp3ppp/8/3n4/8/8/r4PPP/3R2K1 b - - 0 1,d5c3 d1d8,900",
    Row.backRank + ",more",
    // No name, and no real rating.
    String(Row.backRank.dropFirst(4)),
    Row.backRank.replacing("900", with: "high"), Row.backRank.replacing("900", with: "-5"),
    Row.backRank.replacing("900", with: "99999999999999999999999"),
    // Positions.
    Row.backRank.replacing("6k1", with: "7k1"), Row.backRank.replacing("6k1", with: "8"),
    Row.backRank.replacing(" b ", with: " w "), Row.backRank.replacing(" b - - 0 1", with: ""),
    Row.backRank.replacing("0 1", with: "\(Int.max) \(Int.max)"),
    // Moves: none, one, a third, an illegal one, nonsense, a promotion to nothing.
    Row.backRank.replacing("d5c3 d1d8", with: ""), Row.backRank.replacing(" d1d8", with: ""),
    Row.backRank.replacing("d1d8", with: "d1d8 g8f8"),
    Row.backRank.replacing("d1d8", with: "d1e8"), Row.backRank.replacing("d1d8", with: "z9د٤"),
    Row.promotion.replacing("e7e8q", with: "e7e8"), Row.promotion.replacing("e7e8q", with: "e7e8k"),
  ]

  @Test(arguments: damaged) func damagedRowsAreRefused(row: String) {
    #expect(Puzzle(row: row) == nil)
  }

  @Test func aFileWithDamagedRowsKeepsTheOthers() {
    let rows = Self.damaged + Row.all + [Row.backRank]
    let library = library(rows)
    #expect(library.puzzles.map(\.id) == ["black", "rook", "twoMates", "promotion", "mateIn2", "castling"])
    // An empty line is no damage. The last row is there twice.
    #expect(library.skipped == Self.damaged.count - 1 + 1)
  }

  @Test func readsLineEndsOfWindows() {
    let library = PuzzleLibrary(
      csv: "\u{FEFF}id,fen,moves,rating,themes\r\n\(Row.black)\r\n\(Row.castling)\r\n")
    #expect(library.puzzles.map(\.themes.last?.rawValue) == ["mateIn1", "castling"])
    #expect(library.skipped == 0)
    #expect(PuzzleLibrary(csv: "").puzzles.isEmpty)
  }

  @Test func loadsAFile() async throws {
    let url = URL.temporaryDirectory.appending(path: "\(UUID()).csv")
    try Row.all.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: url) }
    let store = PuzzleStore(defaults: emptyDefaults())
    #expect(store.nextPuzzle() == nil)
    #expect(store.dailyPuzzle == nil)
    await store.load(from: nil)
    #expect(store.loadingFailed)
    async let first: Void = store.load(from: url)
    async let second: Void = store.load(from: url)
    _ = await (first, second)
    #expect(!store.loadingFailed)
    #expect(store.library?.puzzles.count == 6)
  }
}

@MainActor @Suite struct PuzzleModelTests {
  private let store = PuzzleStore(defaults: emptyDefaults(), library: library(Row.all))

  /// A puzzle where the opponent has made the first move.
  private func begin(_ row: String, isRated: Bool = true) async throws -> PuzzleModel {
    let model = PuzzleModel(
      try #require(Puzzle(row: row)), store: store, isRated: isRated, pause: .zero)
    #expect(model.phase == .waiting)
    #expect(model.move(model.puzzle.moves[0]) == nil)
    model.start()
    model.start()
    await model.reply?.value
    #expect(model.phase == .playing)
    #expect(model.position == model.puzzle.position)
    #expect(model.lastMove == model.puzzle.moves[0])
    return model
  }

  @Test func solvesALongerPuzzle() async throws {
    let model = try await begin(Row.mateIn2)
    #expect(model.move(move("d2d8")) == .right)
    #expect(model.phase == .waiting)
    #expect(model.move(move("d1d8")) == nil)
    await model.reply?.value
    #expect(model.lastMove == move("a8d8"))
    #expect(store.solvedCount == 0)
    #expect(model.move(move("d1d8")) == .solved)
    #expect(model.phase == .solved)
    #expect(model.position.isCheckmate)
    #expect(model.move(move("d8d7")) == nil)
    #expect(store.solvedCount == 1)
    #expect(store.streak == 1)
    #expect(model.ratingChange == store.rating - 1000)
    #expect(store.rating > 1000)
  }

  @Test func aWrongMoveCanBeTakenBack() async throws {
    let model = try await begin(Row.mateIn2)
    #expect(model.move(move("d2h8")) == nil)
    #expect(model.isUnaided)
    #expect(model.move(move("d2d7")) == .wrong)
    #expect(model.phase == .wrong)
    #expect(model.lastMove == move("d2d7"))
    #expect(model.position.piece(at: Square("d7")!)?.role == .queen)
    #expect(model.move(move("a8a7")) == nil)
    let rating = store.rating
    #expect(rating < 1000)
    #expect(model.ratingChange == rating - 1000)

    model.retry()
    #expect(model.position == model.puzzle.position)
    #expect(model.lastMove == model.puzzle.moves[0])
    #expect(model.move(move("d2d6")) == .wrong)
    model.retry()
    #expect(model.move(move("d2d8")) == .right)
    await model.reply?.value
    #expect(model.move(move("d1d8")) == .solved)
    // It went wrong before, and that has been counted once.
    #expect(store.rating == rating)
    #expect(store.solvedCount == 0)
    #expect(store.streak == 0)
  }

  @Test func anotherMateIsAsGood() async throws {
    let model = try await begin(Row.twoMates)
    #expect(model.move(move("e1e8")) == .solved)
    #expect(model.lastMove == move("e1e8"))
    #expect(store.solvedCount == 1)
  }

  @Test(arguments: [("e7e8q", PuzzleModel.Verdict.solved), ("e7e8r", .solved), ("e7e8n", .wrong)])
  func promotes(uci: String, verdict: PuzzleModel.Verdict) async throws {
    let model = try await begin(Row.promotion)
    #expect(model.move(move("e7e8")) == nil)
    #expect(model.move(move(uci)) == verdict)
    #expect(model.position.piece(at: Square("e8")!)?.role == move(uci).promotion)
  }

  /// As the king two squares away, or on its rook.
  @Test(arguments: ["e1g1", "e1h1"], ["e1g1", "e1h1"])
  func castles(uci: String, inFile: String) async throws {
    let model = try await begin(Row.castling.replacing("e1g1", with: inFile))
    #expect(model.move(move(uci)) == .solved)
    #expect(model.lastMove == move("e1g1"))
    #expect(model.position.piece(at: Square("f1")!)?.role == .rook)
  }

  @Test func theBoardTurnsToThePlayer() async throws {
    let model = try await begin(Row.black)
    #expect(model.orientation == .black)
    #expect(model.move(move("d8h4")) == .solved)
  }

  @Test func hintsShowThePieceAndThenTheMove() async throws {
    let model = try await begin(Row.mateIn2)
    model.showHint()
    #expect(model.hint == .piece(Square("d2")!))
    let rating = store.rating
    #expect(rating < 1000)
    model.showHint()
    #expect(model.hint == .move(move("d2d8")))
    model.showHint()
    #expect(model.hint == .move(move("d2d8")))
    #expect(model.move(move("d2d8")) == .right)
    #expect(model.hint == nil)
    model.showHint()
    #expect(model.hint == nil)
    await model.reply?.value
    model.showHint()
    #expect(model.hint == .piece(Square("d1")!))
    #expect(model.move(move("d1d8")) == .solved)
    #expect(store.rating == rating)
    #expect(store.solvedCount == 0)
  }

  @Test(arguments: ["start", "first", "wrong", "reply"])
  func showsTheSolution(from stage: String) async throws {
    let puzzle = try #require(Puzzle(row: Row.mateIn2))
    let model = PuzzleModel(puzzle, store: store, isRated: true, pause: .milliseconds(5))
    model.start()
    if stage != "start" { await model.reply?.value }
    if stage == "wrong" { model.move(move("d2d7")) }
    if stage == "reply" { model.move(move("d2d8")) }
    model.showSolution()
    #expect(model.phase == .showingSolution)
    model.retry()
    model.showHint()
    #expect(model.hint == nil)
    #expect(model.move(move("d2d8")) == nil)
    await model.reply?.value
    #expect(model.phase == .solutionShown)
    #expect(model.position.isCheckmate)
    #expect(model.lastMove == move("d1d8"))
    #expect(store.solvedCount == 0)
    #expect(store.progress.ratedCount == 1)
  }

  @Test func practiceLeavesTheRatingAlone() async throws {
    let solved = try await begin(Row.backRank, isRated: false)
    solved.move(move("d1d8"))
    let failed = try await begin(Row.mateIn2, isRated: false)
    failed.move(move("d2d7"))
    #expect(solved.ratingChange == nil)
    #expect(failed.ratingChange == nil)
    #expect(store.rating == 1000)
    #expect(store.solvedCount == 1)
    #expect(store.streak == 1)
  }

  @Test func onlyTheFirstAttemptIsRated() async throws {
    try await begin(Row.backRank).showHint()
    let rating = store.rating
    let again = try await begin(Row.backRank)
    #expect(again.move(move("d1d8")) == .solved)
    #expect(again.ratingChange == nil)
    #expect(store.rating == rating)
    #expect(store.solvedCount == 1)
  }
}

@MainActor @Suite struct PuzzleProgressTests {
  private let puzzle = Puzzle(row: Row.backRank)!

  private func date(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }

  @Test func aDayChangesAtLocalMidnight() throws {
    let riyadh = try #require(TimeZone(identifier: "Asia/Riyadh"))
    let before = PuzzleDay(try date("2026-12-27T20:59:59Z"), in: riyadh)
    let after = PuzzleDay(try date("2026-12-27T21:00:00Z"), in: riyadh)
    #expect(after.number == before.number + 1)
    #expect(before == PuzzleDay(try date("2026-12-27T12:00:00Z"), in: .gmt))
    #expect(PuzzleDay(Date(timeIntervalSince1970: -1), in: .gmt).number == -1)
  }

  /// A day of 23 hours and one of 25.
  @Test(arguments: ["2026-03-08", "2026-11-01"])
  func aDayWithAnotherLengthIsOneDay(day: String) throws {
    let zone = try #require(TimeZone(identifier: "America/New_York"))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let start = calendar.startOfDay(for: try date("\(day)T12:00:00Z"))
    let end = try #require(calendar.date(byAdding: .day, value: 1, to: start))
    #expect(PuzzleDay(end - 1, in: zone) == PuzzleDay(start, in: zone))
    #expect(PuzzleDay(end, in: zone).number == PuzzleDay(start, in: zone).number + 1)
    #expect(PuzzleDay(start - 1, in: zone).number == PuzzleDay(start, in: zone).number - 1)
  }

  /// Days with a solved puzzle, and then the streak on a day.
  @Test(
    arguments: [
      ([], 100, 0), ([100], 100, 1), ([100], 101, 1), ([100], 102, 0), ([100, 100], 100, 1),
      ([100, 101, 102], 102, 3), ([100, 101, 103], 103, 1), ([100, 101, 103, 104], 105, 2),
      // To the west over the date line, and home again.
      ([100, 101, 100], 100, 2), ([100, 101, 100, 101, 102], 102, 3),
      // The date was wrong for a while.
      ([100, 5000], 101, 0), ([100, 5000, 101, 102], 102, 2),
    ] as [([Int], Int, Int)])
  func countsDaysInARow(solved: [Int], today: Int, expected: Int) {
    var progress = PuzzleProgress()
    for day in solved {
      _ = progress.record(puzzle, isSolved: true, isRated: false, on: PuzzleDay(number: day))
    }
    #expect(progress.streak(on: PuzzleDay(number: today)) == expected)
  }

  @Test func solvingAroundMidnightMakesTwoDays() throws {
    let zone = try #require(TimeZone(identifier: "Asia/Riyadh"))
    var now = try date("2026-12-27T20:59:00Z")
    let store = PuzzleStore(defaults: emptyDefaults(), today: { PuzzleDay(now, in: zone) })
    store.record(puzzle, isSolved: true, isRated: true)
    #expect(store.streak == 1)
    now += 120
    #expect(store.streak == 1)
    store.record(puzzle, isSolved: false, isRated: true)
    #expect(store.streak == 1)
    store.record(puzzle, isSolved: true, isRated: true)
    #expect(store.streak == 2)
    now += 2 * 86_400
    #expect(store.streak == 0)
  }

  @Test func theRatingFollowsElo() {
    func next(_ rating: Int, _ isSolved: Bool, _ puzzle: Int, _ count: Int) -> Int {
      PuzzleProgress.rating(rating, after: isSolved, puzzle: puzzle, ratedCount: count)
    }
    #expect(next(1000, true, 1000, 0) == 1020)
    #expect(next(1000, false, 1000, 0) == 980)
    #expect(next(1000, true, 1000, 20) == 1010)
    // Ten to one.
    #expect(next(1000, true, 1400, 0) == 1036)
    #expect(next(1000, false, 1400, 0) == 996)
    #expect(next(400, false, 400, 0) == 400)
    #expect(next(3200, true, 3200, 0) == 3200)
  }

  @Test func progressIsKeptApartFromTheGames() {
    let defaults = emptyDefaults()
    let games = AppStore(defaults: defaults)
    games.startMatch(MatchSetup(opponent: .salem, playerSide: .white))
    let saved = defaults.string(forKey: "game")
    let store = PuzzleStore(defaults: defaults)
    store.record(puzzle, isSolved: true, isRated: true)
    let again = PuzzleStore(defaults: defaults)
    #expect(again.progress == store.progress)
    #expect(again.rating == store.rating)
    #expect(again.isSolved(puzzle))
    #expect(again.streak == 1)
    #expect(defaults.string(forKey: "game") == saved)
  }

  @Test func damagedProgressIsSafe() {
    func store(_ text: String) -> PuzzleStore {
      let defaults = emptyDefaults()
      defaults.set(text, forKey: "puzzleProgress")
      return PuzzleStore(defaults: defaults, today: { PuzzleDay(number: 100) })
    }
    for text in ["", "no", "[]", "{}", #"{"rating":"high","solved":5,"lastDay":true}"#] {
      #expect(store(text).progress == PuzzleProgress())
    }
    let part = store(#"{"rating":1234,"solved":["a","b"],"attempted":null}"#)
    #expect(part.rating == 1234)
    #expect(part.solvedCount == 2)
    #expect(part.progress.attempted == ["a", "b"])
    let absurd = store(
      #"{"rating":-7,"ratedCount":-1,"streak":9223372036854775807,"lastDay":9223372036854775807}"#)
    #expect(absurd.rating == 400)
    #expect(absurd.streak == 0)
    absurd.record(puzzle, isSolved: true, isRated: true)
    #expect(absurd.streak == 1)
    let long = store(#"{"streak":9223372036854775807,"lastDay":99}"#)
    long.record(puzzle, isSolved: true, isRated: true)
    #expect(long.streak == 101)
  }
}

@MainActor @Suite struct PuzzleChoiceTests {
  @Test func theDailyPuzzleIsTheSameForEveryone() throws {
    let rows = many(stride(from: 600, to: 2600, by: 2))
    let one = library(rows)
    let other = library(rows.shuffled())
    let days = (20_000..<20_365).map(PuzzleDay.init(number:))
    let puzzles = try days.map { try #require(one.daily(on: $0)) }
    #expect(puzzles == days.map { other.daily(on: $0) })
    #expect(puzzles.allSatisfy { (1000...1500).contains($0.rating) })
    #expect(Set(puzzles.map(\.id)).count > 150)
    // Fixed, so that a change to the choice does not go unnoticed.
    #expect(puzzles.prefix(3).map(\.id) == ["p300", "p440", "p372"])
    // Fewer puzzles change only the days of those that are gone.
    let gone = try #require(puzzles.first?.id)
    let fewer = library(rows.filter { !$0.hasPrefix("\(gone),") })
    for (day, puzzle) in zip(days, puzzles) where puzzle.id != gone {
      #expect(fewer.daily(on: day) == puzzle)
    }
  }

  @Test func theDailyPuzzleNeedsNoModerateOnes() {
    #expect(library([Row.black]).daily(on: PuzzleDay(number: 1))?.id == "black")
    #expect(library([]).daily(on: PuzzleDay(number: 1)) == nil)
  }

  @Test func theNextPuzzleIsNearAndNew() throws {
    let store = PuzzleStore(
      defaults: emptyDefaults(), library: library(many(stride(from: 500, to: 2500, by: 5))))
    var seen: Set<String> = []
    for round in 0..<60 {
      let puzzle = try #require(store.nextPuzzle())
      #expect(abs(puzzle.rating - store.rating) <= 200)
      #expect(seen.insert(puzzle.id).inserted)
      store.record(puzzle, isSolved: round.isMultiple(of: 2), isRated: true)
    }
  }

  @Test func findsTheNearest() {
    let library = library(many([500, 900, 990, 1010, 1100, 2000]))
    func ratings(_ rating: Int, _ count: Int) -> [Int] {
      library.nearest(to: rating, count: count) { _ in true }.map(\.rating)
    }
    #expect(ratings(1000, 4) == [1010, 990, 1100, 900])
    #expect(ratings(100, 2) == [500, 900])
    #expect(ratings(3000, 2) == [2000, 1100])
    #expect(ratings(1000, 99).count == 6)
  }

  @Test func triedOnesComeBackAndSolvedOnesDoNot() throws {
    let store = PuzzleStore(defaults: emptyDefaults(), library: library([Row.black, Row.backRank]))
    let puzzles = try #require(store.library).puzzles
    store.record(puzzles[0], isSolved: false, isRated: true)
    #expect(store.nextPuzzle() == puzzles[1])
    store.record(puzzles[1], isSolved: true, isRated: true)
    #expect(store.nextPuzzle() == puzzles[0])
    store.record(puzzles[0], isSolved: true, isRated: true)
    #expect(store.nextPuzzle() == nil)
  }

  @Test func practicesATheme() throws {
    let store = PuzzleStore(defaults: emptyDefaults(), library: library(Row.all))
    let mate = PuzzleTheme(rawValue: "mateIn1")
    #expect(store.count(about: mate) == (0, 4))
    for solved in 1...4 {
      let puzzle = try #require(store.nextPuzzle(about: mate))
      #expect(puzzle.themes.contains(mate))
      store.record(puzzle, isSolved: true, isRated: false)
      #expect(store.count(about: mate) == (solved, 4))
    }
    #expect(store.nextPuzzle(about: mate) == nil)
    #expect(store.nextPuzzle() != nil)
    let unknown = PuzzleTheme(rawValue: "unknown")
    #expect(store.nextPuzzle(about: unknown) == nil)
    #expect(store.count(about: unknown) == (0, 0))
    #expect(store.rating == 1000)
  }
}
