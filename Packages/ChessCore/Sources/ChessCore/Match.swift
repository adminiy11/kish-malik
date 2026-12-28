import Foundation

/// The computer's players, from weakest to strongest.
public enum Opponent: String, CaseIterable, Hashable, Sendable {
  case salem, layla, noura, fahd, rashid, master
}

/// Who plays, and with how much time.
public struct MatchSetup: Hashable, Sendable {
  /// The computer's player, or nil for two people on one device.
  public var opponent: Opponent?

  /// The side of the person who plays against `opponent`.
  public var playerSide: Side
  public var time: TimeControl

  public init(opponent: Opponent? = nil, playerSide: Side = .white, time: TimeControl = .none) {
    self.opponent = opponent
    self.playerSide = playerSide
    self.time = time
  }
}

/// How a match ended for the person who played the computer.
public enum PlayerOutcome: Hashable, Sendable {
  case won, drawn, lost
}

/// A game together with who plays it and its clock.
public struct Match: Hashable, Sendable, Identifiable {
  public let setup: MatchSetup
  public var game: Game
  public var clock: GameClock?

  /// In milliseconds since 1970. Also tells matches apart.
  public let id: Int

  public init(_ setup: MatchSetup, startedAt: Date = .now) {
    self.setup = setup
    game = Game()
    clock = setup.time == .none ? nil : GameClock(setup.time)
    id = Int(startedAt.timeIntervalSince1970 * 1000)
  }

  public var startedAt: Date { Date(timeIntervalSince1970: Double(id) / 1000) }

  public var isComputerTurn: Bool {
    setup.opponent != nil && !game.isOver && game.position.turn != setup.playerSide
  }

  /// Nil while the match goes on, and between two people.
  public var outcome: PlayerOutcome? {
    guard setup.opponent != nil, let result = game.result else { return nil }
    guard let winner = result.winner else { return .drawn }
    return winner == setup.playerSide ? .won : .lost
  }

  /// How many moves to take back so that the same person is to move again.
  public var undoCount: Int {
    if setup.opponent == nil { return game.ply == 0 ? 0 : 1 }
    let count = game.position.turn == setup.playerSide ? 2 : 1
    return game.ply < count ? 0 : count
  }
}

/// Saved as a list of moves, so that a damaged file can't hold an impossible game.
extension Match: Codable {
  private enum Key: String, CodingKey {
    case moves, decision, opponent, side, time, clock, started
  }

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: Key.self)
    func name(_ key: Key) throws -> String? { try values.decodeIfPresent(String.self, forKey: key) }
    let time = try name(.time).flatMap(TimeControl.init) ?? .none
    setup = MatchSetup(
      opponent: try name(.opponent).flatMap(Opponent.init),
      playerSide: try name(.side).flatMap(Side.init) ?? .white,
      time: time)
    game = try Game(
      uciMoves: try values.decode([String].self, forKey: .moves),
      decision: try values.decodeIfPresent(Game.Decision.self, forKey: .decision))
    id = try values.decodeIfPresent(Int.self, forKey: .started) ?? 0
    if let left = try values.decodeIfPresent([String: Int].self, forKey: .clock) {
      clock = GameClock(
        time, white: .milliseconds(left["white"] ?? 0), black: .milliseconds(left["black"] ?? 0))
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var values = encoder.container(keyedBy: Key.self)
    try values.encode(game.moves.map(\.move.uci), forKey: .moves)
    try values.encodeIfPresent(game.decision, forKey: .decision)
    try values.encodeIfPresent(setup.opponent?.rawValue, forKey: .opponent)
    try values.encode(setup.playerSide.rawValue, forKey: .side)
    try values.encode(setup.time.rawValue, forKey: .time)
    try values.encode(id, forKey: .started)
    if let clock {
      let left = Side.allCases.map { ($0.rawValue, clock.left($0).milliseconds) }
      try values.encode(Dictionary(uniqueKeysWithValues: left), forKey: .clock)
    }
  }
}

extension Duration {
  public var milliseconds: Int { Int(self / .milliseconds(1)) }
}
