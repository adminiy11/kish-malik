import ChessCore
import Foundation

/// How each of the computer's players chooses a move.
///
/// Stockfish can't be set to play as weakly as a beginner. The first four
/// therefore compare moves with a short search, and then choose one like a person
/// would: usually a good one, sometimes not.
extension Opponent {
  private enum Style {
    /// - depth: how many moves ahead to look.
    /// - spread: how many hundredths of a pawn a move may be worse and still tempt them.
    /// - slip: how often they play without looking at all.
    /// - attack: what a check or a capture is worth to them on top of the engine's
    ///   view. Negative for those who prefer quiet moves.
    case human(depth: Int, spread: Double, slip: Double, attack: Double = 0)
    case engine(elo: Int?)
  }

  private var style: Style {
    switch self {
    case .salem: .human(depth: 1, spread: 160, slip: 0.30)
    case .layla: .human(depth: 2, spread: 90, slip: 0.12)
    case .noura: .human(depth: 3, spread: 60, slip: 0.07, attack: 35)
    case .fahd: .human(depth: 5, spread: 32, slip: 0.02, attack: -25)
    case .rashid: .engine(elo: 2500)
    case .master: .engine(elo: nil)
    }
  }

  public func chooseMove(
    _ engine: ChessEngine, _ position: Position, thinkTime: Duration = .milliseconds(900)
  ) async throws -> Move {
    var random = SystemRandomNumberGenerator()
    return try await chooseMove(engine, position, thinkTime: thinkTime, using: &random)
  }

  func chooseMove(
    _ engine: ChessEngine, _ position: Position, thinkTime: Duration = .milliseconds(900),
    using random: inout some RandomNumberGenerator
  ) async throws -> Move {
    switch style {
    case .engine(let elo):
      return try await engine.search(position, .time(thinkTime, elo: elo)).move
    case .human(let depth, let spread, let slip, let attack):
      // Enough lines for every legal move at depths this small.
      let result = try await engine.search(position, .depth(depth, lines: 80))
      let lines = result.lines
      if lines.count < 2 { return result.move }
      if Double.random(in: 0..<1, using: &random) < slip {
        return lines.randomElement(using: &random)!.move
      }
      let values = lines.map {
        Double($0.score.value) + attack * Self.forcing(position, $0.move)
      }
      let best = values.max()!
      let weights = values.map { exp(($0 - best) / spread) }
      var pick = Double.random(in: 0..<1, using: &random) * weights.reduce(0, +)
      for (line, weight) in zip(lines, weights) {
        pick -= weight
        if pick <= 0 { return line.move }
      }
      return lines[0].move
    }
  }

  private static func forcing(_ position: Position, _ move: Move) -> Double {
    (position.piece(at: move.to) != nil ? 1 : 0) + (position.playing(move).isCheck ? 1 : 0)
  }
}
