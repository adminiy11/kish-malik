import ChessCore

/// What a move did to the chance to win, best first.
public enum Judgment: Int, CaseIterable, Hashable, Sendable, Comparable {
  case best, good, inaccuracy, mistake, blunder

  public static func < (a: Judgment, b: Judgment) -> Bool { a.rawValue < b.rawValue }

  /// The limits are the ones Lichess uses.
  init(cost: Double) {
    switch cost {
    case Self.blunderCost...: self = .blunder
    case 0.10...: self = .mistake
    case 0.05...: self = .inaccuracy
    default: self = .good
    }
  }

  /// How much of the chance to win a move has to cost to be called a blunder.
  static let blunderCost = 0.15
}

/// The verdict on one move, and what the engine would have played.
public struct ReviewedMove: Hashable, Sendable {
  public let judgment: Judgment
  public let best: Move
  public let bestSan: String
}

extension ChessEngine {
  private static let reviewLimit = SearchLimit.depth(16, moveTime: .milliseconds(300))

  /// Judges the moves of `game` one by one. Stops early when the listener does.
  public nonisolated func review(_ game: Game) -> AsyncThrowingStream<ReviewedMove, any Error> {
    let (stream, continuation) = AsyncThrowingStream.makeStream(of: ReviewedMove.self)
    let task = Task {
      do {
        var before = try await look(game.position(at: 0))
        for (ply, played) in game.moves.enumerated() {
          let after = try await look(played.after)
          guard let best = before.move else { break }
          let bestSan = game.position(at: ply).san(best)
          let cost = before.score.winChance - after.score.flipped.winChance
          continuation.yield(
            ReviewedMove(
              judgment: bestSan == played.san ? .best : Judgment(cost: cost),
              best: best, bestSan: bestSan))
          before = after
        }
        continuation.finish()
      } catch {
        continuation.finish(throwing: error)
      }
    }
    continuation.onTermination = { _ in task.cancel() }
    return stream
  }

  private func look(_ position: Position) async throws -> (score: Score, move: Move?) {
    if !position.hasLegalMove || position.isInsufficientMaterial { return (.final(position), nil) }
    let result = try await search(position, Self.reviewLimit)
    guard let line = result.lines.first else { throw EngineError.noMove }
    return (line.score, line.move)
  }

  /// What went wrong with the last move of `game`: the reply to watch out for, or
  /// nil if the move wasn't a blunder.
  public func findBlunder(_ game: Game) async throws -> Move? {
    guard !game.isOver, let last = game.moves.last else { return nil }
    let before = try await look(game.position(at: game.ply - 1))
    let after = try await look(game.position)
    if before.move == last.move { return nil }
    let cost = before.score.winChance - after.score.flipped.winChance
    return cost >= Judgment.blunderCost ? after.move : nil
  }
}
