/// Why a game ended.
public enum GameEnd: Hashable, Sendable {
  case checkmate, resignation, stalemate, insufficientMaterial
  case repetition, moveRule, agreement, timeout
}

/// The result of a finished game. `winner` is nil for a draw.
public struct GameResult: Hashable, Sendable {
  public let reason: GameEnd
  public let winner: Side?

  public init(_ reason: GameEnd, winner: Side?) {
    self.reason = reason
    self.winner = winner
  }
}

/// A move together with the position it led to.
public struct PlayedMove: Hashable, Sendable {
  public let move: Move
  public let san: String
  public let after: Position
  public let captured: Role?
}

extension Position {
  /// Plays a legal move, and tells what it did.
  public func play(_ move: Move) -> PlayedMove {
    let move = normalized(move)
    return PlayedMove(
      move: move, san: san(move), after: playing(move), captured: captured(by: move))
  }
}

public struct IllegalSavedMove: Error, Equatable {
  public let uci: String
}

/// A standard chess game: the moves so far and how it ended.
///
/// `Position` decides which moves are legal. This adds what needs the history of
/// the game: repetition, the 50 and 75 move rules, and resignation.
public struct Game: Hashable, Sendable {
  /// Endings that can't be derived from the moves. The names are used in saved games.
  enum Decision: String, Codable {
    case whiteResigned, blackResigned, drawAgreed, drawClaimed, whiteOutOfTime, blackOutOfTime
  }

  public private(set) var moves: [PlayedMove] = []
  private(set) var decision: Decision?

  // Kept up to date after each change, because screens ask for them often.
  public private(set) var result: GameResult?

  /// Whether a player may claim a draw: the position occurred three times, or
  /// 50 moves by each side went by without a capture or a pawn move.
  public private(set) var canClaimDraw = false

  public init() {}

  public var ply: Int { moves.count }
  public var position: Position { position(at: ply) }
  public var isOver: Bool { result != nil }

  public func position(at ply: Int) -> Position { ply == 0 ? .initial : moves[ply - 1].after }
  public func lastMove(at ply: Int) -> Move? { ply == 0 ? nil : moves[ply - 1].move }

  /// Plays `move` and returns true, or returns false if it isn't allowed.
  @discardableResult
  public mutating func play(_ move: Move) -> Bool {
    let before = position
    guard !isOver, before.isLegal(move) else { return false }
    moves.append(before.play(move))
    update()
    return true
  }

  /// Takes back the last move, or the resignation or draw that ended the game.
  public mutating func undo() {
    if decision != nil {
      decision = nil
    } else if !moves.isEmpty {
      moves.removeLast()
    }
    update()
  }

  public var canUndo: Bool { decision != nil || !moves.isEmpty }

  public mutating func resign(_ side: Side) {
    decide(side == .white ? .whiteResigned : .blackResigned)
  }

  /// Ends the game because the clock of `side` ran out.
  public mutating func runOutOfTime(_ side: Side) {
    decide(side == .white ? .whiteOutOfTime : .blackOutOfTime)
  }

  public mutating func agreeDraw() { decide(.drawAgreed) }

  public mutating func claimDraw() {
    if canClaimDraw { decide(.drawClaimed) }
  }

  mutating func decide(_ decision: Decision) {
    if isOver { return }
    self.decision = decision
    update()
  }

  private mutating func update() {
    let repetitions = repetitions
    result = findResult(repetitions)
    canClaimDraw = result == nil && (repetitions >= 3 || position.halfmoves >= 100)
  }

  private func findResult(_ repetitions: Int) -> GameResult? {
    let position = position
    if !position.hasLegalMove {
      return position.isCheck
        ? GameResult(.checkmate, winner: position.turn.opposite)
        : GameResult(.stalemate, winner: nil)
    }
    if position.isInsufficientMaterial { return GameResult(.insufficientMaterial, winner: nil) }
    // Unlike the claims above, these two end the game by themselves.
    if repetitions >= 5 { return GameResult(.repetition, winner: nil) }
    if position.halfmoves >= 150 { return GameResult(.moveRule, winner: nil) }
    switch decision {
    case nil: return nil
    case .whiteResigned: return GameResult(.resignation, winner: .black)
    case .blackResigned: return GameResult(.resignation, winner: .white)
    case .whiteOutOfTime: return timeout(.white)
    case .blackOutOfTime: return timeout(.black)
    case .drawAgreed: return GameResult(.agreement, winner: nil)
    case .drawClaimed:
      return GameResult(repetitions >= 3 ? .repetition : .moveRule, winner: nil)
    }
  }

  /// A player who could never checkmate can't win on time either.
  private func timeout(_ side: Side) -> GameResult {
    let winner = side.opposite
    return GameResult(
      .timeout, winner: position.hasInsufficientMaterial(winner) ? nil : winner)
  }

  /// How many times the current position has occurred, this time included.
  private var repetitions: Int {
    let current = position
    // A capture or a pawn move can't be undone, so nothing before it can repeat.
    let first = max(0, ply - current.halfmoves)
    return stride(from: ply, through: first, by: -2).count { position(at: $0).repeats(current) }
  }

  /// Pieces that `side` has captured up to `ply`, most valuable first.
  public func captured(by side: Side, at ply: Int) -> [Role] {
    let own = moves.prefix(ply).enumerated().filter { ($0.offset % 2 == 0) == (side == .white) }
    return own.compactMap(\.element.captured).sorted { $0.value > $1.value }
  }

  /// How many points `side` is ahead by on the board at `ply`. Negative if behind.
  public func materialLead(of side: Side, at ply: Int) -> Int {
    position(at: ply).pieces.reduce(0) { lead, item in
      lead + (item.piece.side == side ? item.piece.role.value : -item.piece.role.value)
    }
  }
}

extension Game {
  init(uciMoves: [String], decision: Decision?) throws {
    self.init()
    for uci in uciMoves {
      guard let move = Move(uci: uci), play(move) else { throw IllegalSavedMove(uci: uci) }
    }
    self.decision = decision
    update()
  }
}
