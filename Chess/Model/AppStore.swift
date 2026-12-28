import ChessCore
import Foundation
import Observation
import os

/// The player's settings and matches, kept on the device.
@Observable final class AppStore {
  /// Enough for years of play, and small enough to read at once.
  private static let historyLength = 300
  private static let log = Logger(subsystem: "Chess", category: "store")

  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored let sounds: any SoundPlayer

  /// The match in progress or the last one, or nil if none has been started.
  private(set) var match: Match?

  /// Finished matches, latest first.
  private(set) var history: [Match]

  /// The choices for the last match, to offer them again.
  private(set) var lastOpponent: Opponent
  private(set) var lastTime: TimeControl

  var boardStyle: BoardStyle { didSet { defaults.set(boardStyle.rawValue, forKey: "boardStyle") } }
  var boardShape: BoardShape { didSet { defaults.set(boardShape.rawValue, forKey: "boardShape") } }
  var board3DStyle: Board3DStyle {
    didSet { defaults.set(board3DStyle.rawValue, forKey: "board3DStyle") }
  }
  var showsLegalMoves: Bool { didSet { defaults.set(showsLegalMoves, forKey: "showLegalMoves") } }
  var showsCoordinates: Bool {
    didSet { defaults.set(showsCoordinates, forKey: "showCoordinates") }
  }

  /// Whether the board turns to the player to move, when two people share it.
  var turnsBoard: Bool { didSet { defaults.set(turnsBoard, forKey: "autoFlip") } }

  /// Whether to warn about a blunder before the computer replies to it.
  var warnsAboutBlunders: Bool {
    didSet { defaults.set(warnsAboutBlunders, forKey: "warnMistakes") }
  }

  /// The name of the player, or nil until one is chosen.
  private(set) var playerName: String?
  static let nameLength = 24

  var playsSounds: Bool { didSet { defaults.set(playsSounds, forKey: "sounds") } }

  init(defaults: UserDefaults = .standard, sounds: any SoundPlayer = SilentPlayer()) {
    self.defaults = defaults
    self.sounds = sounds
    defaults.register(defaults: [
      "showLegalMoves": true, "showCoordinates": true, "warnMistakes": false, "sounds": true,
    ])
    func choice<T: RawRepresentable<String>>(_ key: String, _ fallback: T) -> T {
      defaults.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
    }
    match = defaults.string(forKey: "game").flatMap(Self.read)
    history = (defaults.stringArray(forKey: "history") ?? []).compactMap(Self.read)
    lastOpponent = choice("opponent", .salem)
    lastTime = choice("time", .none)
    boardStyle = choice("boardStyle", .brown)
    boardShape = choice("boardShape", .flat)
    board3DStyle = choice("board3DStyle", .walnut)
    showsLegalMoves = defaults.bool(forKey: "showLegalMoves")
    showsCoordinates = defaults.bool(forKey: "showCoordinates")
    turnsBoard = defaults.bool(forKey: "autoFlip")
    warnsAboutBlunders = defaults.bool(forKey: "warnMistakes")
    playsSounds = defaults.bool(forKey: "sounds")
    playerName = defaults.string(forKey: "playerName").flatMap(Self.cleanName)
  }

  /// Takes a new name. A name without anything to see removes the old one.
  func rename(_ name: String) {
    playerName = Self.cleanName(name)
    defaults.set(playerName, forKey: "playerName")
  }

  /// The name on one line and not too long, or nil if nothing is left of it.
  static func cleanName(_ name: String) -> String? {
    let words = name.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
    let short = words.joined(separator: " ").prefix(nameLength)
      .trimmingCharacters(in: .whitespaces)
    let invisible = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
    return short.unicodeScalars.allSatisfy(invisible.contains) ? nil : short
  }

  /// The match to go on with, if there is one.
  var matchInProgress: Match? {
    guard let match, match.game.ply > 0, !match.game.isOver else { return nil }
    return match
  }

  /// The side at the bottom of the board, before the player turns it.
  func orientation(of match: Match) -> Side {
    if match.setup.opponent != nil { return match.setup.playerSide }
    return turnsBoard ? match.game.position.turn : .white
  }

  func startMatch(_ setup: MatchSetup) {
    if let opponent = setup.opponent {
      lastOpponent = opponent
      defaults.set(opponent.rawValue, forKey: "opponent")
    }
    lastTime = setup.time
    defaults.set(setup.time.rawValue, forKey: "time")
    save(Match(setup))
    play(.start)
  }

  /// Call after every change to a match, so that closing the app loses nothing.
  func save(_ match: Match) {
    self.match = match
    defaults.set(Self.write(match), forKey: "game")
    if match.game.isOver, !history.contains(where: { $0.id == match.id }) {
      history = Array(([match] + history).prefix(Self.historyLength))
      defaults.set(history.map(Self.write), forKey: "history")
    }
  }

  private static func write(_ match: Match) -> String {
    // Encoding numbers and strings can't fail.
    String(decoding: try! JSONEncoder().encode(match), as: UTF8.self)
  }

  private static func read(_ text: String) -> Match? {
    do {
      return try JSONDecoder().decode(Match.self, from: Data(text.utf8))
    } catch {
      log.error("Ignoring a saved game that cannot be read: \(error)")
      return nil
    }
  }
}
