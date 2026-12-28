import ChessCore
import Foundation

/// How good a position is for the side to move.
public enum Score: Hashable, Sendable {
  /// In hundredths of a pawn.
  case centipawns(Int)

  /// The number of moves until mate, negative when getting mated. Zero is how the
  /// engine says that the side to move is mated.
  case mate(Int)

  /// The score for the other side.
  public var flipped: Score {
    switch self {
    case .centipawns(let value): .centipawns(-value)
    case .mate(let moves): .mate(-moves)
    }
  }

  /// A single number to compare scores by. Mates are worth about 100 pawns.
  public var value: Int {
    switch self {
    case .centipawns(let value): min(max(value, -9000), 9000)
    case .mate(let moves): moves > 0 ? 10000 - moves : -10000 - moves
    }
  }

  /// The chance to win from 0 to 1. The formula is the one Lichess uses, fitted to
  /// games between people.
  public var winChance: Double {
    1 / (1 + exp(-0.00368208 * Double(min(max(value, -1000), 1000))))
  }

  /// The score of a finished game for the side to move.
  static func final(_ position: Position) -> Score {
    position.isCheckmate ? .mate(0) : .centipawns(0)
  }
}
