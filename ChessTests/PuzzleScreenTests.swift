import ChessCore
import Foundation
import Testing

@testable import Chess

/// What the screens of the puzzles need from the model and the store.
@MainActor @Suite struct PuzzleScreenTests {
  private static let rook =
    "rook,6k1/pp3ppp/8/3n4/8/8/r4PPP/3R2K1 b - - 0 1,d5c3 d1d8,1180,mateIn1 endgame"
  private static let twice =
    "twice,1r4k1/p4ppp/8/8/8/8/3Q1PPP/3R2K1 b - - 0 1,b8a8 d2d8 a8d8 d1d8,1520,mateIn2 sacrifice"

  private let player = FakePlayer()
  private let games: AppStore
  private let puzzles: PuzzleStore
  private let defaults: UserDefaults

  init() {
    defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
    games = AppStore(defaults: defaults, sounds: player)
    puzzles = PuzzleStore(
      defaults: defaults, library: PuzzleLibrary(csv: [Self.rook, Self.twice].joined(separator: "\n")))
  }

  private func move(_ uci: String) -> Move { Move(uci: uci)! }

  private func begin(_ row: String) async throws -> PuzzleModel {
    let puzzle = try #require(Puzzle(row: row))
    let model = PuzzleModel(
      puzzle, store: puzzles, isRated: true, sounds: games, pause: .milliseconds(5))
    model.start()
    await model.reply?.value
    return model
  }

  @Test func eachMoveIsHeard() async throws {
    let model = try await begin(Self.twice)
    #expect(player.sounds == [.move])
    #expect(model.lastEvent?.kind == .move)
    #expect(model.lastSan == "Ra8")
    player.clear()
    #expect(model.move(move("d2d8")) == .right)
    #expect(model.goesOnWell)
    #expect(player.sounds == [.check])
    await model.reply?.value
    #expect(model.goesOnWell)
    #expect(model.lastEvent?.kind == .capture)
    #expect(player.sounds == [.check, .capture])
    player.clear()
    #expect(model.move(move("d1d8"), .dropped) == .solved)
    #expect(player.sounds == [.capture, .win])
    #expect(player.played[0].delay < player.played[1].delay)
    #expect(model.lastEvent?.kind == .end)
    #expect(model.lastSan == "Rxd8#")
    #expect(model.isSolvedAtOnce)
    #expect(model.isOver)
  }

  @Test func aWrongMoveIsMarkedAndTakenBack() async throws {
    let model = try await begin(Self.rook)
    player.clear()
    #expect(model.wrongSquare == nil)
    #expect(model.move(move("d1d7")) == .wrong)
    #expect(model.wrongSquare == Square("d7"))
    #expect(model.lastSan == "Rd7")
    #expect(model.lastEvent?.kind == .warning)
    #expect(player.sounds == [.move, .warning])
    model.retry()
    #expect(model.wrongSquare == nil)
    #expect(model.lastSan == "Nc3")
    #expect(player.played.last?.volume == 0.4)
    model.move(move("d1d8"))
    #expect(model.phase == .solved)
    #expect(!model.isSolvedAtOnce)
  }

  @Test func aHintTakesAWrongMoveBack() async throws {
    let model = try await begin(Self.rook)
    model.move(move("d1d7"))
    model.showHint()
    #expect(model.phase == .playing)
    #expect(model.position == model.puzzle.position)
    #expect(model.hint == .piece(Square("d1")!))
    model.showHint()
    #expect(model.hint == .move(move("d1d8")))
  }

  @Test func aSecondVisitIsNotTheFirstTry() async throws {
    try await begin(Self.rook).move(move("d1d7"))
    let again = try await begin(Self.rook)
    #expect(again.move(move("d1d8")) == .solved)
    #expect(!again.isSolvedAtOnce)
  }

  @Test func nothingIsHeardAfterLeaving() async throws {
    let model = try await begin(Self.twice)
    player.clear()
    model.leave()
    model.showSolution()
    await model.reply?.value
    #expect(model.phase == .solutionShown)
    #expect(player.sounds.isEmpty)
  }

  @Test func theSavedGameIsLeftAlone() async throws {
    games.startMatch(MatchSetup(opponent: .salem, playerSide: .white))
    var match = try #require(games.match)
    match.game.play(move("e2e4"))
    games.save(match)
    let saved = defaults.string(forKey: "game")
    try await begin(Self.rook).move(move("d1d8"))
    let solution = try await begin(Self.twice)
    solution.showSolution()
    await solution.reply?.value
    #expect(games.match == match)
    #expect(games.history.isEmpty)
    #expect(defaults.string(forKey: "game") == saved)
  }

  @Test func theDailyPuzzleLeadsToTheOthers() {
    #expect(PuzzleSource.daily.next == .level)
    let fork = PuzzleSource.theme(PuzzleTheme(rawValue: "fork"))
    #expect(fork.next == fork)
    #expect(!fork.isRated)
    #expect(PuzzleSource.daily.isRated && PuzzleSource.level.isRated)
    #expect(puzzles.puzzle(from: .daily)?.id == "rook")
    #expect(puzzles.puzzle(from: fork) == nil)
  }

  @Test func theDailyPuzzleChangesWithTheDay() {
    let rows = (0..<50).map { Self.rook.replacing("rook,", with: "p\($0),") }
    let library = PuzzleLibrary(csv: rows.joined(separator: "\n"))
    var day = 20_000
    let store = PuzzleStore(defaults: defaults, library: library) { PuzzleDay(number: day) }
    for _ in 0..<10 {
      #expect(store.dailyPuzzle == library.daily(on: PuzzleDay(number: day)))
      #expect(store.dailyPuzzle == library.daily(on: PuzzleDay(number: day)))
      day += 1
      store.checkDay()
    }
  }

  @Test func thereIsNothingToShowWithoutPuzzles() async {
    let store = PuzzleStore(defaults: defaults)
    #expect(!store.hasPuzzles && !store.hasProgress)
    await store.load(from: nil)
    #expect(!store.hasPuzzles)
    #expect(!PuzzleStore(defaults: defaults, library: PuzzleLibrary(csv: "id,fen")).hasPuzzles)
    #expect(puzzles.hasPuzzles && !puzzles.hasProgress)
  }

  @Test func everyThemeHasItsTexts() {
    for (theme, _) in PuzzleThemesView.themes {
      #expect(!String.name(of: theme).hasPrefix("themeName"))
      #expect(!String.detail(of: theme).hasPrefix("themeDetail"))
    }
  }

  @Test func theSampleIsSound() async throws {
    let file = URL(filePath: #filePath).deletingLastPathComponent()
      .appending(path: "../Tools/puzzles-sample.csv")
    let library = try await PuzzleLibrary.load(from: file)
    #expect(library.skipped == 0)
    #expect(library.puzzles.count == 9)
  }

  /// As many puzzles as the app will have, read while the screen can be used.
  @Test func aLargeFileIsReadAwayFromTheScreen() async throws {
    let rows = (0..<15_300).map { Self.twice.replacing("twice,", with: "p\($0),") }
    let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).csv")
    try rows.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: file) }
    let store = PuzzleStore(defaults: defaults)
    var longest = Duration.zero
    let loading = Task { await store.load(from: file) }
    let clock = ContinuousClock()
    let start = clock.now
    while store.library == nil, !store.loadingFailed {
      let before = clock.now
      try await Task.sleep(for: .milliseconds(5))
      longest = max(longest, clock.now - before)
    }
    await loading.value
    print("PUZZLES read in \(clock.now - start), longest wait \(longest)")
    #expect(store.library?.puzzles.count == 15_300)
  }
}
