import ChessCore

/// What a puzzle is about, by its name on Lichess, such as "mateIn2" or "fork".
nonisolated struct PuzzleTheme: RawRepresentable, Hashable, Sendable {
  let rawValue: String
  init(rawValue: String) { self.rawValue = rawValue }
}

/// A position where one line of moves wins.
nonisolated struct Puzzle: Identifiable, Hashable, Sendable {
  let id: String

  /// The position before the last move of the opponent.
  let start: Position

  /// That move, and then the player and the opponent in turn. The player has the
  /// last one. All of them are legal.
  let moves: [Move]
  let rating: Int
  let themes: [PuzzleTheme]

  /// The player's side, at the bottom of the board.
  var playerSide: Side { start.turn.opposite }

  /// Where the player has to find a move.
  var position: Position { start.playing(moves[0]) }

  /// Reads a line of `puzzles.csv`: `id,fen,moves,rating,themes`. Returns nil if
  /// anything in it is wrong.
  init?(row: some StringProtocol) {
    let fields = row.split(separator: ",", omittingEmptySubsequences: false)
    guard fields.count == 5, !fields[0].isEmpty, let rating = Int(fields[3]),
      (1...4000).contains(rating), let start = try? Position(fen: String(fields[1])),
      // Counting on from an absurd number would overflow.
      start.halfmoves < 10_000, start.fullmoves < 10_000
    else { return nil }

    var moves: [Move] = []
    var position = start
    for uci in fields[2].split(separator: " ") {
      guard let move = Move(uci: uci), position.isLegal(move) else { return nil }
      moves.append(position.normalized(move))
      position = position.playing(move)
    }
    guard !moves.isEmpty, moves.count.isMultiple(of: 2) else { return nil }

    id = String(fields[0])
    self.start = start
    self.moves = moves
    self.rating = rating
    themes = fields[4].split(separator: " ").map { PuzzleTheme(rawValue: String($0)) }
  }
}
