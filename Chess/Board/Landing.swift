import ChessCore
import UIKit

/// How a piece gets to its new square.
enum Arrival {
  /// By itself, after a tap or a move of the computer.
  case slides
  /// From the finger that held it.
  case dropped
  /// It waited there already, for the choice of a promotion.
  case placed
}

/// How long the pieces of the 3D board are on their way, in seconds.
enum Travel3D {
  static let dropped = 0.18
  static let reduced = 0.2
  static func sliding(squares: Double) -> Double { min(0.3 + 0.035 * squares, 0.52) }
}

extension BoardShape {
  /// When the piece of a move touches its square, to be heard at that moment. It
  /// comes to rest a little later.
  func landing(
    of move: Move, _ arrival: Arrival = .slides,
    reducesMotion: Bool = UIAccessibility.isReduceMotionEnabled
  ) -> Duration {
    let squares = hypot(
      Double(move.to.file - move.from.file), Double(move.to.rank - move.from.rank))
    let seconds: Double =
      switch (self, arrival) {
      case (_, .placed): 0
      // Without movement, the piece is there at once or appears halfway.
      case (.flat, _) where reducesMotion: 0
      case (.solid, _) where reducesMotion: Travel3D.reduced / 2
      // The spring of the flat board gets there the first time after 0.24 s.
      case (.flat, .slides): 0.24
      case (.flat, .dropped): 0.15
      case (.solid, .slides): Travel3D.sliding(squares: squares) * 0.85
      case (.solid, .dropped): Travel3D.dropped * 0.85
      }
    return .seconds(seconds)
  }
}
