import ChessCore
import ChessEngine
import Foundation
import Observation
import os

/// The match on the screen: what the player and the computer do in it.
@Observable final class GameModel {
  /// Something that happened, to be felt by the player.
  struct Event: Equatable {
    enum Kind { case move, capture, warning, end }
    let kind: Kind
    let id = UUID()
  }

  private static let log = Logger(subsystem: "Chess", category: "game")

  @ObservationIgnored private let store: AppStore
  @ObservationIgnored private let engine: ChessEngine

  private(set) var match: Match

  /// The number of moves played on the board shown, which can be an earlier
  /// position than that of the game.
  private(set) var ply: Int
  private(set) var orientation: Side
  private(set) var hint: Move?
  private(set) var isLookingForHint = false

  /// The reply that makes the last move a blunder. The computer waits while the
  /// player decides whether to take the move back.
  private(set) var blunderReply: Move?
  private(set) var engineFailed = false
  private(set) var lastEvent: Event?

  /// When the last move is heard, for the sounds that come after it.
  @ObservationIgnored private var landsAt = ContinuousClock.now
  /// The sides that have heard that their time is short.
  @ObservationIgnored private var warnedAboutTime: Set<Side> = []

  /// Whether the player's last move has yet to be checked for a blunder.
  @ObservationIgnored private var needsCheck = false
  @ObservationIgnored private var isActive = false
  @ObservationIgnored private var computer: Task<Void, Never>?
  @ObservationIgnored private var hintSearch: Task<Void, Never>?
  @ObservationIgnored private var timeout: Task<Void, Never>?

  init(match: Match, store: AppStore, engine: ChessEngine) {
    self.match = match
    self.store = store
    self.engine = engine
    ply = match.game.ply
    orientation = store.orientation(of: match)
  }

  var game: Game { match.game }
  var isLive: Bool { ply == game.ply }
  var isAgainstComputer: Bool { match.setup.opponent != nil }
  var canMove: Bool { isLive && !game.isOver && !match.isComputerTurn }
  var canUndo: Bool { match.undoCount > 0 }
  var canAskForHint: Bool { canMove && hint == nil && !isLookingForHint }

  // MARK: Coming and going

  /// Call when the game comes to the screen, and when the app comes back.
  func resume() {
    if isActive { return }
    isActive = true
    runClock()
    letComputerPlay()
  }

  /// Call when the game leaves the screen or the app goes to the background.
  func pause() {
    if !isActive { return }
    isActive = false
    cancelSearches()
    timeout?.cancel()
    match.clock?.run(nil)
    if !game.isOver { store.save(match) }
  }

  // MARK: What the player does

  /// Plays a move of a person. Returns false if it isn't allowed now.
  @discardableResult
  func move(_ move: Move, _ arrival: Arrival = .slides) -> Bool {
    guard canMove, play(move, arrival) else { return false }
    needsCheck = isAgainstComputer
    letComputerPlay()
    return true
  }

  /// Shows the position after `ply` moves.
  func show(_ ply: Int) {
    let next = min(max(ply, 0), game.ply)
    store.playStep(in: game, from: self.ply, to: next)
    self.ply = next
  }

  func showLatest() { show(game.ply) }
  func flip() { orientation = orientation.opposite }

  func undo() {
    let count = match.undoCount
    engineFailed = false
    needsCheck = false
    change { match in
      for _ in 0..<count { match.game.undo() }
    }
  }

  func resign() {
    let side = isAgainstComputer ? match.setup.playerSide : game.position.turn
    change { $0.game.resign(side) }
  }

  func agreeDraw() { change { $0.game.agreeDraw() } }
  func claimDraw() { change { $0.game.claimDraw() } }

  func keepMove() {
    blunderReply = nil
    runClock()
    letComputerPlay()
  }

  func retryEngine() {
    engineFailed = false
    runClock()
    letComputerPlay()
  }

  func showHint() {
    if !canAskForHint { return }
    isLookingForHint = true
    hintSearch = Task {
      do {
        let result = try await engine.search(game.position, .time(.milliseconds(600)))
        try Task.checkCancellation()
        hint = result.move
      } catch is CancellationError {
        return
      } catch {
        Self.log.error("The engine failed: \(error)")
      }
      isLookingForHint = false
    }
  }

  // MARK: Changes to the game

  private func cancelSearches() {
    computer?.cancel()
    hintSearch?.cancel()
    isLookingForHint = false
  }

  private func change(_ arrival: Arrival = .slides, _ body: (inout Match) -> Void) {
    let before = game
    cancelSearches()
    hint = nil
    blunderReply = nil
    body(&match)
    runClock()
    store.save(match)
    if !isAgainstComputer, store.turnsBoard, !game.isOver { orientation = game.position.turn }
    ply = game.ply
    if game.isOver { lastEvent = Event(kind: .end) }
    playSounds(since: before, arrival)
  }

  private func playSounds(since before: Game, _ arrival: Arrival) {
    if game.ply != before.ply, let move = (game.ply > before.ply ? game : before).moves.last {
      let landing = store.boardShape.landing(of: move.move, arrival)
      landsAt = .now + landing
      if game.ply < before.ply {
        store.play(.move, volume: 0.4, after: landing)
      } else {
        store.play(game.isOver ? .knock(of: move) : Sound(move), after: landing)
      }
    }
    if let end = Sound.end(of: match) { playAfterMove(end) }
  }

  /// Leaves the last move time to be heard, if it was just made.
  private func playAfterMove(_ sound: Sound) {
    store.play(sound, after: max(.zero, landsAt + .milliseconds(200) - .now))
  }

  private func play(_ move: Move, _ arrival: Arrival = .slides) -> Bool {
    let side = game.position.turn
    guard !game.isOver, game.position.isLegal(move) else { return false }
    change(arrival) { match in
      match.game.play(move)
      match.clock?.run(nil)
      match.clock?.addIncrement(side)
    }
    if !game.isOver {
      lastEvent = Event(kind: game.moves.last?.captured == nil ? .move : .capture)
    }
    return true
  }

  /// The clock starts with the first move.
  private func runClock() {
    timeout?.cancel()
    guard match.clock != nil else { return }
    let runs = isActive && !game.isOver && game.ply > 0 && blunderReply == nil && !engineFailed
    let side = game.position.turn
    match.clock?.run(runs ? side : nil)
    guard runs, let left = match.clock?.left(side) else { return }
    let isPerson = !isAgainstComputer || side == match.setup.playerSide
    let untilShort = left - .seconds(match.setup.time == .one ? 10 : 20)
    timeout = Task {
      if isPerson, untilShort > .zero, !warnedAboutTime.contains(side) {
        try? await Task.sleep(for: untilShort, tolerance: .milliseconds(20))
        if Task.isCancelled { return }
        warnedAboutTime.insert(side)
        store.play(.lowtime)
      }
      let left = match.clock?.left(side) ?? .zero
      try? await Task.sleep(for: left, tolerance: .milliseconds(20))
      if !Task.isCancelled { change { $0.game.runOutOfTime(side) } }
    }
  }

  /// Lets the computer answer if it is its turn, after checking whether the
  /// player's last move was a blunder.
  private func letComputerPlay() {
    guard isActive, let opponent = match.setup.opponent, match.isComputerTurn, blunderReply == nil,
      !engineFailed
    else { return }
    computer = Task {
      do {
        if needsCheck, store.warnsAboutBlunders {
          let reply = try await engine.findBlunder(game)
          try Task.checkCancellation()
          needsCheck = false
          if let reply {
            blunderReply = reply
            runClock()
            lastEvent = Event(kind: .warning)
            playAfterMove(.warning)
            return
          }
        }
        // An answer in no time at all is hard to follow.
        async let pause: Void = Task.sleep(for: .milliseconds(500))
        let move = try await opponent.chooseMove(engine, game.position)
        try await pause
        try Task.checkCancellation()
        _ = play(move)
      } catch is CancellationError {
        return
      } catch {
        Self.log.error("The engine failed: \(error)")
        if Task.isCancelled { return }
        engineFailed = true
        runClock()
      }
    }
  }
}
