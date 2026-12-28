import ChessCore
import ChessEngine
import FakeEngine
import Foundation
import Testing

@testable import Chess

/// Settings of their own for each test.
func emptyDefaults() -> UserDefaults {
  let name = "test.\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: name)!
  defaults.removePersistentDomain(forName: name)
  return defaults
}

private actor Attempts {
  private var count = 0
  func next() -> Int {
    count += 1
    return count
  }
}

/// Waits for something that another task does.
private func wait(
  _ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until isDone: () -> Bool
) async throws {
  for _ in 0..<500 {
    if isDone() { return }
    try await Task.sleep(for: .milliseconds(10))
  }
  Issue.record(what, sourceLocation: sourceLocation)
}

@MainActor private func start(
  _ setup: MatchSetup, _ store: AppStore, engine: ChessEngine = ChessEngine { FakeEngine() }
) -> GameModel {
  store.startMatch(setup)
  let model = GameModel(match: store.match!, store: store, engine: engine)
  model.resume()
  return model
}

@MainActor private func play(_ moves: String, _ model: GameModel) {
  for uci in moves.split(separator: " ") { #expect(model.move(Move(uci: String(uci))!)) }
}

@MainActor @Suite struct GameModelTests {
  private let defaults = emptyDefaults()
  private let store: AppStore

  init() { store = AppStore(defaults: defaults) }

  // MARK: Two people

  @Test func everyMoveIsSaved() {
    play("e2e4 e7e5 g1f3", start(MatchSetup(), store))
    let again = AppStore(defaults: defaults)
    #expect(again.matchInProgress?.game.moves.map(\.san) == ["e4", "e5", "Nf3"])
  }

  @Test func undoTakesBackOneMoveOfTwoPeople() {
    let model = start(MatchSetup(), store)
    #expect(!model.canUndo)
    play("e2e4 e7e5", model)
    model.undo()
    #expect(model.game.ply == 1)
    #expect(model.ply == 1)
  }

  @Test func theOneToMoveResigns() {
    let model = start(MatchSetup(), store)
    play("e2e4", model)
    model.resign()
    #expect(model.game.result == GameResult(.resignation, winner: .white))
    #expect(!model.canMove)
    #expect(store.matchInProgress == nil)
    #expect(AppStore(defaults: defaults).history.count == 1)
  }

  @Test func aDrawIsKeptOnce() {
    let model = start(MatchSetup(), store)
    play("e2e4", model)
    model.agreeDraw()
    model.pause()
    #expect(model.game.result?.winner == nil)
    #expect(store.history.count == 1)
  }

  @Test func nothingMovesWhileLookingBack() {
    let model = start(MatchSetup(), store)
    play("e2e4 e7e5", model)
    model.show(1)
    #expect(!model.move(Move(uci: "g1f3")!))
    model.show(99)
    #expect(model.isLive)
  }

  @Test func theBoardTurnsOnlyWhenAskedTo() {
    let model = start(MatchSetup(), store)
    play("e2e4", model)
    #expect(model.orientation == .white)
    store.turnsBoard = true
    play("e7e5 g1f3", model)
    #expect(model.orientation == .black)
  }

  // MARK: The clock

  @Test func theClockStopsInTheBackground() async throws {
    let model = start(MatchSetup(time: .five), store)
    #expect(model.match.clock?.running == nil)
    play("e2e4", model)
    #expect(model.match.clock?.running == .black)
    model.pause()
    let left = model.match.clock!.left(.black)
    try await Task.sleep(for: .milliseconds(60))
    #expect(model.match.clock!.left(.black) == left)
    model.resume()
    #expect(model.match.clock?.running == .black)
  }

  @Test func runningOutOfTimeLoses() async throws {
    let json = #"{"moves":["e2e4"],"side":"white","time":"five","clock":{"white":9000,"black":50}}"#
    let match = try JSONDecoder().decode(Match.self, from: Data(json.utf8))
    let model = GameModel(match: match, store: store, engine: ChessEngine { FakeEngine() })
    model.resume()
    try await wait("The time never ran out") { model.game.isOver }
    #expect(model.game.result?.winner == .white)
    #expect(store.history.count == 1)
  }

  // MARK: The computer

  @Test func theComputerAnswersAndUndoTakesBackBoth() async throws {
    let model = start(MatchSetup(opponent: .master), store)
    play("e2e4", model)
    #expect(!model.canMove)
    try await wait("No answer") { model.game.ply == 2 }
    model.undo()
    #expect(model.game.ply == 0)
    #expect(model.canMove)
  }

  @Test func theComputerBeginsWithWhite() async throws {
    let model = start(MatchSetup(opponent: .master, playerSide: .black), store)
    #expect(model.orientation == .black)
    try await wait("No first move") { model.game.ply == 1 }
    #expect(!model.canUndo)
  }

  /// White's queen can be taken on h7, but isn't there yet.
  private func beforeBlunder() async throws -> GameModel {
    let engine = ChessEngine { FakeEngine(scores: ["e7e5": -50, "g8f6": -50]) }
    let model = start(MatchSetup(opponent: .master, time: .five), store, engine: engine)
    play("e2e4", model)
    try await wait("No first answer") { model.game.ply == 2 }
    play("d1h5", model)
    try await wait("No second answer") { model.game.ply == 4 }
    return model
  }

  private func blunder() async throws -> GameModel {
    store.warnsAboutBlunders = true
    let model = try await beforeBlunder()
    play("h5h7", model)
    try await wait("No warning") { model.blunderReply != nil }
    return model
  }

  @Test func aBlunderCanBeTakenBack() async throws {
    let model = try await blunder()
    #expect(model.match.clock?.running == nil)
    #expect(model.blunderReply?.to == Move(uci: "h8h7")!.to)
    model.undo()
    #expect(model.game.ply == 4)
    #expect(model.blunderReply == nil)
    #expect(model.canMove)
  }

  @Test func aBlunderCanBeKept() async throws {
    let model = try await blunder()
    model.keepMove()
    try await wait("No answer") { model.game.ply == 6 }
    #expect(model.blunderReply == nil)
  }

  @Test func theWarningIsOffUntilTurnedOn() async throws {
    #expect(!store.warnsAboutBlunders)
    let model = try await beforeBlunder()
    play("h5h7", model)
    try await wait("No answer") { model.game.ply == 6 }
    #expect(model.blunderReply == nil)
    store.warnsAboutBlunders = true
    #expect(AppStore(defaults: defaults).warnsAboutBlunders)
  }

  @Test func theWarningCanBeTurnedOnAndOffDuringAMatch() async throws {
    let model = try await beforeBlunder()
    store.warnsAboutBlunders = true
    play("h5h7", model)
    try await wait("No warning") { model.blunderReply != nil }
    model.undo()
    store.warnsAboutBlunders = false
    #expect(!AppStore(defaults: defaults).warnsAboutBlunders)
    play("h5h7", model)
    try await wait("No answer") { model.game.ply == 6 }
    #expect(model.blunderReply == nil)
  }

  @Test func aHintIsShownUntilTheNextMove() async throws {
    let engine = ChessEngine { FakeEngine(scores: ["d2d4": 90]) }
    let model = start(MatchSetup(opponent: .master), store, engine: engine)
    model.showHint()
    #expect(!model.canAskForHint)
    try await wait("No hint") { model.hint != nil }
    #expect(model.hint?.uci == "d2d4")
    play("e2e4", model)
    #expect(model.hint == nil)
  }

  @Test func theGameGoesOnAfterTheEngineFails() async throws {
    let attempts = Attempts()
    let engine = ChessEngine {
      if await attempts.next() == 1 { throw EngineError.cannotStart("a test") }
      return FakeEngine()
    }
    let model = start(MatchSetup(opponent: .master, time: .five), store, engine: engine)
    play("e2e4", model)
    try await wait("No failure") { model.engineFailed }
    #expect(model.match.clock?.running == nil)
    model.retryEngine()
    try await wait("No answer") { model.game.ply == 2 }
  }

  @Test func theComputerDoesNotPlayInTheBackground() async throws {
    let model = start(MatchSetup(opponent: .master), store)
    play("e2e4", model)
    model.pause()
    try await Task.sleep(for: .milliseconds(700))
    #expect(model.game.ply == 1)
    model.resume()
    try await wait("No answer") { model.game.ply == 2 }
  }

  // MARK: What is kept

  @Test func choicesAndSettingsAreKept() {
    store.startMatch(MatchSetup(opponent: .noura, time: .five))
    store.showsCoordinates = false
    let again = AppStore(defaults: defaults)
    #expect(again.lastOpponent == .noura)
    #expect(again.lastTime == .five)
    #expect(!again.showsCoordinates)
    #expect(again.showsLegalMoves)
    #expect(again.matchInProgress == nil)
  }

  @Test func aDamagedGameIsIgnored() {
    defaults.set("{", forKey: "game")
    defaults.set(["{}", #"{"moves":["e2e5"]}"#], forKey: "history")
    let again = AppStore(defaults: defaults)
    #expect(again.match == nil)
    #expect(again.history.allSatisfy { $0.game.ply == 0 })
  }
}
