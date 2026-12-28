import Foundation
import Testing

@testable import ChessCore

@Suite struct MatchTests {
  private func copy(_ match: Match) throws -> Match {
    try JSONDecoder().decode(Match.self, from: JSONEncoder().encode(match))
  }

  @Test func theClockRunsForOneSide() {
    var now = ContinuousClock.now
    var clock = GameClock(.threePlusTwo)
    clock.run(.white, at: now)
    now += .seconds(10)
    clock.run(nil, at: now)
    clock.addIncrement(.white)
    clock.run(.black, at: now)
    now += .seconds(9 * 60)
    #expect(clock.left(.white, at: now) == .seconds(2 * 60 + 52))
    #expect(clock.left(.black, at: now) == .zero)
  }

  @Test func runningOutOfTimeLoses() {
    var game = Game()
    game.runOutOfTime(.white)
    #expect(game.result == GameResult(.timeout, winner: .black))
  }

  @Test func aMatchIsTheSameAfterSaving() throws {
    var match = Match(MatchSetup(opponent: .noura, playerSide: .black, time: .five))
    match.game = played("e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 e1g1")
    match.game.runOutOfTime(.white)
    let copy = try copy(match)
    #expect(copy == match)
    #expect(copy.setup.opponent == .noura)
    #expect(copy.outcome == .won)
    #expect(copy.clock?.left(.black) == .seconds(300))
  }

  /// The Flutter app saves games in the same form.
  @Test func opensAGameWithoutASetup() throws {
    let json = Data(#"{"moves": ["e2e4"], "decision": null}"#.utf8)
    let match = try JSONDecoder().decode(Match.self, from: json)
    #expect(match.setup.opponent == nil)
    #expect(match.game.ply == 1)
  }

  @Test func refusesToOpenIllegalMoves() {
    let json = Data(#"{"moves": ["e2e5"], "decision": null}"#.utf8)
    #expect(throws: IllegalSavedMove(uci: "e2e5")) {
      try JSONDecoder().decode(Match.self, from: json)
    }
  }

  @Test func undoGivesTheMoveBackToTheSamePerson() {
    var match = Match(MatchSetup(opponent: .salem, playerSide: .black))
    match.game.play(Move(uci: "e2e4")!)
    #expect(match.undoCount == 0, "only the computer has moved")
    match.game.play(Move(uci: "e7e5")!)
    #expect(match.undoCount == 1, "the computer is thinking")
    match.game.play(Move(uci: "g1f3")!)
    #expect(match.undoCount == 2)
  }
}
