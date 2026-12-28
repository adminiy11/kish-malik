import Foundation

/// Where puzzles come from, one after the other.
enum PuzzleSource: Hashable {
  /// Today's puzzle, and then those of the player's level.
  case daily
  case level
  case theme(PuzzleTheme)

  /// Practice is easier when the theme is known, so it doesn't count.
  var isRated: Bool {
    if case .theme = self { false } else { true }
  }

  var next: PuzzleSource { self == .daily ? .level : self }
}

extension PuzzleStore {
  /// The puzzle to begin with, or nil if all are solved.
  func puzzle(from source: PuzzleSource) -> Puzzle? {
    switch source {
    case .daily: dailyPuzzle
    case .level: nextPuzzle()
    case .theme(let theme): nextPuzzle(about: theme)
    }
  }
}
