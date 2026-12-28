import Foundation
import Observation
import os

/// The puzzles of the app and the player's progress, kept on the device apart from
/// the games.
@Observable final class PuzzleStore {
  private static let key = "puzzleProgress"
  private static let log = Logger(subsystem: "Chess", category: "puzzles")

  /// The next puzzle is one of so many, so that two players of the same strength
  /// don't get the same ones.
  private static let choices = 20

  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let today: () -> PuzzleDay
  @ObservationIgnored private var loading: Task<Void, Never>?

  /// The day that the screens show. Reading it makes them follow `checkDay`.
  private var shownDay: PuzzleDay
  @ObservationIgnored private var daily: (day: PuzzleDay, puzzle: Puzzle?)?

  /// Nil until `load` is done.
  private(set) var library: PuzzleLibrary?
  private(set) var loadingFailed = false
  private(set) var progress: PuzzleProgress

  init(
    defaults: UserDefaults = .standard, library: PuzzleLibrary? = nil,
    today: @escaping () -> PuzzleDay = { PuzzleDay() }
  ) {
    self.defaults = defaults
    self.library = library
    self.today = today
    shownDay = today()
    progress = Self.read(defaults) ?? PuzzleProgress()
  }

  /// Reads the puzzles, once. It can be called again after a failure.
  func load(from url: URL? = Bundle.main.url(forResource: "puzzles", withExtension: "csv")) async {
    if library != nil { return }
    if loading == nil {
      loadingFailed = false
      loading = Task {
        do {
          guard let url else { throw CocoaError(.fileNoSuchFile) }
          library = try await PuzzleLibrary.load(from: url)
        } catch {
          Self.log.error("The puzzles cannot be read: \(error)")
          loadingFailed = true
        }
        loading = nil
      }
    }
    await loading?.value
  }

  // MARK: The player

  var rating: Int { progress.rating }
  var solvedCount: Int { progress.solved.count }

  /// Whether there is something to play.
  var hasPuzzles: Bool { library?.puzzles.isEmpty == false }

  /// Whether there is something to tell in the statistics.
  var hasProgress: Bool { !progress.attempted.isEmpty }

  /// Days in a row with a solved puzzle, up to today or yesterday.
  var streak: Int {
    _ = shownDay
    return progress.streak(on: today())
  }

  /// Call when it may be another day than before.
  func checkDay() {
    if shownDay != today() { shownDay = today() }
  }

  func isSolved(_ puzzle: Puzzle) -> Bool { progress.solved.contains(puzzle.id) }

  /// Notes the end of an attempt. Returns the change of the rating, or nil if it
  /// doesn't count for it.
  @discardableResult
  func record(_ puzzle: Puzzle, isSolved: Bool, isRated: Bool) -> Int? {
    let change = progress.record(puzzle, isSolved: isSolved, isRated: isRated, on: today())
    // Encoding numbers and strings can't fail.
    let data = try! JSONEncoder().encode(progress)
    defaults.set(String(decoding: data, as: UTF8.self), forKey: Self.key)
    return change
  }

  private static func read(_ defaults: UserDefaults) -> PuzzleProgress? {
    guard let text = defaults.string(forKey: key) else { return nil }
    do {
      return try JSONDecoder().decode(PuzzleProgress.self, from: Data(text.utf8))
    } catch {
      log.error("Ignoring progress that cannot be read: \(error)")
      return nil
    }
  }

  // MARK: Choosing puzzles

  /// Today's puzzle, the same for everyone.
  var dailyPuzzle: Puzzle? {
    _ = shownDay
    guard let library else { return nil }
    let day = today()
    // The search looks at every puzzle.
    if let daily, daily.day == day { return daily.puzzle }
    let puzzle = library.daily(on: day)
    daily = (day, puzzle)
    return puzzle
  }

  /// A puzzle close to the player's rating, about `theme` if there is one. New
  /// puzzles come first, then those that were tried in vain. Nil if all are solved.
  func nextPuzzle(about theme: PuzzleTheme? = nil) -> Puzzle? {
    guard let library else { return nil }
    func choose(without done: Set<String>) -> Puzzle? {
      library.nearest(to: rating, about: theme, count: Self.choices) { !done.contains($0.id) }
        .randomElement()
    }
    return choose(without: progress.attempted) ?? choose(without: progress.solved)
  }

  /// How many puzzles about `theme` are solved, and how many there are.
  func count(about theme: PuzzleTheme) -> (solved: Int, total: Int) {
    library?.count(about: theme, where: isSolved) ?? (0, 0)
  }
}
