import Foundation

/// What the player has done with puzzles, as it is saved.
struct PuzzleProgress: Codable, Equatable {
  static let ratings = 400...3200

  private(set) var rating = 1000

  /// How many puzzles have changed the rating.
  private(set) var ratedCount = 0

  /// Puzzles solved without help, and all that were tried.
  private(set) var solved: Set<String> = []
  private(set) var attempted: Set<String> = []

  /// Days in a row up to `lastDay` with a solved puzzle.
  private var streak = 0
  private var lastDay: Int?

  init() {}

  /// Notes the end of an attempt. Returns the change of the rating, or nil if it
  /// doesn't count for it: only the first attempt at a puzzle does.
  mutating func record(
    _ puzzle: Puzzle, isSolved: Bool, isRated: Bool, on day: PuzzleDay
  ) -> Int? {
    let isFirst = attempted.insert(puzzle.id).inserted
    if isSolved {
      solved.insert(puzzle.id)
      extendStreak(day.number)
    }
    guard isFirst, isRated else { return nil }
    let old = rating
    rating = Self.rating(old, after: isSolved, puzzle: puzzle.rating, ratedCount: ratedCount)
    ratedCount += 1
    return rating - old
  }

  /// Elo. The first puzzles count twice, to find the player's level sooner.
  static func rating(_ rating: Int, after isSolved: Bool, puzzle: Int, ratedCount: Int) -> Int {
    let expected = 1 / (1 + pow(10, Double(puzzle - rating) / 400))
    let weight = ratedCount < 20 ? 40.0 : 20.0
    let next = Double(rating) + weight * ((isSolved ? 1 : 0) - expected)
    return min(max(Int(next.rounded()), ratings.lowerBound), ratings.upperBound)
  }

  private mutating func extendStreak(_ day: Int) {
    switch lastDay.map({ day - $0 }) {
    // Yesterday again, after a flight to the west.
    case 0, -1: return
    case 1: streak += 1
    // Also if the date was once set far ahead by mistake.
    default: streak = 1
    }
    lastDay = day
  }

  /// The days in a row. They still stand while today's puzzle is open.
  func streak(on day: PuzzleDay) -> Int {
    guard let lastDay, (-1...1).contains(day.number - lastDay) else { return 0 }
    return streak
  }

  // MARK: Saving

  private enum CodingKeys: String, CodingKey {
    case rating, ratedCount, solved, attempted, streak, lastDay
  }

  /// Takes what can be read, and the value of a new player for the rest.
  init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
      (try? values.decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
    rating = min(max(read(.rating, rating), Self.ratings.lowerBound), Self.ratings.upperBound)
    solved = read(.solved, solved)
    attempted = read(.attempted, attempted).union(solved)
    ratedCount = min(max(read(.ratedCount, 0), 0), attempted.count)
    // Far from any real date, sums could overflow.
    if let day = read(.lastDay, Int?.none), (0...1_000_000).contains(day) {
      lastDay = day
      streak = min(max(read(.streak, 1), 1), day + 1)
    }
  }
}
