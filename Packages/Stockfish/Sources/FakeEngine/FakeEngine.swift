import ChessCore
import ChessEngine
import Foundation

/// Answers like a UCI engine, without one. Rates positions by `scores`, and by the
/// material on the board otherwise, one move ahead.
public final class FakeEngine: EngineProcess, @unchecked Sendable {
  public let output: AsyncStream<String>
  private let lines: AsyncStream<String>.Continuation

  /// The value for White after a move, by the move in UCI.
  private let scores: [String: Int]

  /// False to finish a search only when told to stop.
  private let responds: Bool

  private let lock = NSLock()
  private var received: [String] = []
  private var position = Position.initial
  private var lineCount = 1

  public init(scores: [String: Int] = [:], responds: Bool = true) {
    self.scores = scores
    self.responds = responds
    (output, lines) = AsyncStream.makeStream()
  }

  public var commands: [String] { lock.withLock { received } }

  public func send(_ command: String) {
    lock.withLock {
      received.append(command)
      if let count = command.after("setoption name MultiPV value ") {
        lineCount = Int(count)!
      } else if let fen = command.after("position fen ") {
        position = try! Position(fen: fen)
      } else if responds ? command.hasPrefix("go") : command == "stop" {
        answer()
      }
    }
  }

  public func close() async { lines.finish() }

  private func answer() {
    let sign = position.turn == .white ? 1 : -1
    let moves = position.legalMoves
      .map { ($0, sign * (scores[$0.uci] ?? Self.value(position.playing($0)))) }
      .sorted { $0.1 > $1.1 }
    for (i, (move, value)) in moves.prefix(lineCount).enumerated() {
      lines.yield("info depth 1 multipv \(i + 1) score cp \(value) nodes 1 pv \(move.uci)")
    }
    lines.yield("bestmove \(moves[0].0.uci)")
  }

  private static func value(_ position: Position) -> Int {
    if position.isCheckmate { return position.turn == .white ? -5000 : 5000 }
    return position.pieces.reduce(0) { sum, item in
      sum + (item.piece.side == .white ? 100 : -100) * item.piece.role.value
    }
  }
}

extension String {
  fileprivate func after(_ prefix: String) -> String? {
    hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
  }
}
