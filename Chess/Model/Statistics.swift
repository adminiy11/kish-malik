import ChessCore

/// How a number of matches against the computer ended.
struct Tally: Equatable {
  private(set) var won = 0
  private(set) var drawn = 0
  private(set) var lost = 0

  init(_ outcomes: [PlayerOutcome] = []) {
    for outcome in outcomes {
      switch outcome {
      case .won: won += 1
      case .drawn: drawn += 1
      case .lost: lost += 1
      }
    }
  }

  var total: Int { won + drawn + lost }

  subscript(outcome: PlayerOutcome) -> Int {
    switch outcome {
    case .won: won
    case .drawn: drawn
    case .lost: lost
    }
  }

  /// How many of 100 matches were won. It is 0 or 100 only if none or all were.
  var winPercentage: Int {
    if won == 0 { return 0 }
    if won == total { return 100 }
    return min(max(Int((Double(won) / Double(total) * 100).rounded()), 1), 99)
  }
}

/// The player's results against the computer.
struct Statistics {
  struct Entry: Identifiable, Equatable {
    let opponent: Opponent
    let tally: Tally
    var id: Opponent { opponent }
  }

  let overall: Tally

  /// Only those who were played, from the weakest to the strongest.
  let opponents: [Entry]

  init(_ matches: [Match]) {
    overall = Tally(matches.compactMap(\.outcome))
    opponents = Opponent.allCases.compactMap { opponent in
      let tally = Tally(matches.filter { $0.setup.opponent == opponent }.compactMap(\.outcome))
      return tally.total == 0 ? nil : Entry(opponent: opponent, tally: tally)
    }
  }
}
