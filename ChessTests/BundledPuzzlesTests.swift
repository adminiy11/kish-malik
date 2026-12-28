import ChessCore
import Foundation
import Testing

@testable import Chess

/// The puzzles that come with the app, every one of them.
@MainActor @Suite struct BundledPuzzlesTests {
  /// Read once for all tests.
  private static let loading = Task {
    let file = try #require(Bundle.main.url(forResource: "puzzles", withExtension: "csv"))
    return try await PuzzleLibrary.load(from: file)
  }

  @Test func allAreRead() async throws {
    let library = try await Self.loading.value
    #expect(library.puzzles.count == 15_287)
    #expect(library.skipped == 0)
    #expect(library.puzzles.allSatisfy { (400..<2500).contains($0.rating) })
  }

  @Test func theSampleIsNotInTheApp() {
    #expect(Bundle.main.url(forResource: "puzzles-sample", withExtension: "csv") == nil)
  }

  /// Follows the rules by itself, apart from the reading of the file.
  @Test func allMovesAreLegalAndMatesAreMates() async throws {
    let puzzles = try await Self.loading.value.puzzles
    let wrong = await withTaskGroup(of: [String].self) { group in
      for start in stride(from: 0, to: puzzles.count, by: 500) {
        let part = puzzles[start..<min(start + 500, puzzles.count)]
        group.addTask { @concurrent in part.filter { !Self.isSound($0) }.map(\.id) }
      }
      var wrong: [String] = []
      for await part in group { wrong += part }
      return wrong
    }
    #expect(wrong.isEmpty)
  }

  private nonisolated static func isSound(_ puzzle: Puzzle) -> Bool {
    var position = puzzle.start
    for move in puzzle.moves {
      guard position.isLegal(move) else { return false }
      position = position.playing(move)
    }
    for (theme, count) in [("mateIn1", 2), ("mateIn2", 4), ("mateIn3", 6)]
    where puzzle.themes.contains(PuzzleTheme(rawValue: theme)) {
      guard puzzle.moves.count == count, position.isCheckmate else { return false }
    }
    return true
  }

  /// As a player does it, with the opponent's answers.
  @Test func allCanBeSolved() async throws {
    let puzzles = try await Self.loading.value.puzzles
    var unsolved: [String] = []
    for start in stride(from: 0, to: puzzles.count, by: 200) {
      // A new store now and then, since it saves all progress after each puzzle.
      let store = PuzzleStore(defaults: emptyDefaults())
      for puzzle in puzzles[start..<min(start + 200, puzzles.count)] {
        let model = PuzzleModel(puzzle, store: store, isRated: true, pause: .zero)
        model.start()
        await model.reply?.value
        for index in stride(from: 1, to: puzzle.moves.count, by: 2) {
          model.move(puzzle.moves[index])
          if !model.isOver { await model.reply?.value }
        }
        if !model.isSolvedAtOnce || !store.isSolved(puzzle) { unsolved.append(puzzle.id) }
      }
    }
    #expect(unsolved.isEmpty)
  }

  @Test func everyTopicHasPlenty() async throws {
    let library = try await Self.loading.value
    #expect(PuzzleThemesView.themes.count == 8)
    for (theme, _) in PuzzleThemesView.themes {
      let total = library.count(about: theme) { _ in false }.1
      #expect(total >= 1000, "\(theme.rawValue)")
    }
  }

  @Test func everyDayHasItsPuzzle() async throws {
    let library = try await Self.loading.value
    let today = PuzzleDay().number
    let puzzles = (today..<today + 400).compactMap { library.daily(on: PuzzleDay(number: $0)) }
    #expect(puzzles.count == 400)
    #expect(puzzles.allSatisfy { (1000...1500).contains($0.rating) })
    #expect(Set(puzzles.map(\.id)).count > 380)
  }
}
