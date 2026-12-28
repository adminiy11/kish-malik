import Foundation
import os

/// All puzzles that come with the app, ready to be searched.
nonisolated struct PuzzleLibrary: Sendable {
  private static let log = Logger(subsystem: "Chess", category: "puzzles")
  private static let dailyRatings = 1000...1500

  /// From the easiest to the hardest.
  let puzzles: [Puzzle]

  /// How many lines could not be read.
  let skipped: Int

  /// Places in `puzzles`, so in the same order.
  private let byTheme: [PuzzleTheme: [Int]]
  private let daily: [(index: Int, hash: UInt64)]

  /// Reads the text of `puzzles.csv`. Lines that are damaged are left out, and so
  /// is a puzzle that comes a second time.
  init(csv: String) {
    var found: [Puzzle] = []
    var ids: Set<String> = []
    var skipped = 0
    // As bytes, because Swift takes "\r\n" for one character.
    for line in csv.utf8.split(whereSeparator: { $0 == 10 || $0 == 13 }) {
      let row = Substring(line)
      if row.hasPrefix("id,") || row.hasPrefix("\u{FEFF}id,") { continue }
      if let puzzle = Puzzle(row: row), ids.insert(puzzle.id).inserted {
        found.append(puzzle)
      } else {
        skipped += 1
      }
    }
    found.sort { ($0.rating, $0.id) < ($1.rating, $1.id) }

    var byTheme: [PuzzleTheme: [Int]] = [:]
    for (index, puzzle) in found.enumerated() {
      for theme in Set(puzzle.themes) { byTheme[theme, default: []].append(index) }
    }
    let moderate = found.indices.filter { Self.dailyRatings.contains(found[$0].rating) }
    daily = (moderate.isEmpty ? Array(found.indices) : moderate).map { ($0, Self.hash(found[$0].id)) }
    puzzles = found
    self.skipped = skipped
    self.byTheme = byTheme
  }

  /// Reads the file away from the main thread.
  @concurrent static func load(from url: URL) async throws -> PuzzleLibrary {
    let clock = ContinuousClock()
    let start = clock.now
    let library = PuzzleLibrary(csv: String(decoding: try Data(contentsOf: url), as: UTF8.self))
    if library.skipped > 0 { log.error("Skipped \(library.skipped) damaged puzzles") }
    log.notice("Read \(library.puzzles.count) puzzles in \(clock.now - start)")
    return library
  }

  func puzzles(about theme: PuzzleTheme) -> [Puzzle] {
    byTheme[theme, default: []].map { puzzles[$0] }
  }

  /// How many puzzles about `theme` pass a test, and how many there are.
  func count(about theme: PuzzleTheme, where passes: (Puzzle) -> Bool) -> (Int, Int) {
    let places = byTheme[theme, default: []]
    return (places.count { passes(puzzles[$0]) }, places.count)
  }

  /// The puzzle of a day, the same on every device. Most days keep theirs even
  /// if a later version of the app has other puzzles.
  func daily(on day: PuzzleDay) -> Puzzle? {
    let seed = Self.mix(UInt64(bitPattern: Int64(day.number)))
    return daily.min { Self.mix($0.hash ^ seed) < Self.mix($1.hash ^ seed) }
      .map { puzzles[$0.index] }
  }

  /// Up to `count` puzzles with a rating close to `rating`, closest first.
  func nearest(
    to rating: Int, about theme: PuzzleTheme? = nil, count: Int, where isWanted: (Puzzle) -> Bool
  ) -> [Puzzle] {
    let places = theme.map { byTheme[$0, default: []] } ?? Array(puzzles.indices)
    // The first place that is not easier.
    var up = 0
    var end = places.count
    while up < end {
      let middle = (up + end) / 2
      if puzzles[places[middle]].rating < rating { up = middle + 1 } else { end = middle }
    }
    var down = up - 1
    var found: [Puzzle] = []
    while found.count < count, down >= 0 || up < places.count {
      let easier = down >= 0 ? rating - puzzles[places[down]].rating : .max
      let harder = up < places.count ? puzzles[places[up]].rating - rating : .max
      let puzzle: Puzzle
      if easier < harder {
        puzzle = puzzles[places[down]]
        down -= 1
      } else {
        puzzle = puzzles[places[up]]
        up += 1
      }
      if isWanted(puzzle) { found.append(puzzle) }
    }
    return found
  }

  // Swift's own hashes change with each start of the app.

  /// FNV-1a.
  private static func hash(_ text: String) -> UInt64 {
    text.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
  }

  /// The end of SplitMix64, which spreads small differences over all bits.
  private static func mix(_ value: UInt64) -> UInt64 {
    var value = value &+ 0x9e37_79b9_7f4a_7c15
    value = (value ^ (value >> 30)) &* 0xbf58_476d_1ce4_e5b9
    value = (value ^ (value >> 27)) &* 0x94d0_49bb_1331_11eb
    return value ^ (value >> 31)
  }
}
