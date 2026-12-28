import ChessCore
import ChessEngine
import FakeEngine
import Foundation
import Testing

@testable import Chess

@MainActor @Suite struct ReviewModelTests {
  /// White loses the queen on the fifth move.
  private func review(_ setup: MatchSetup) async -> ReviewModel {
    var match = Match(setup)
    for uci in ["e2e4", "e7e5", "d1h5", "g8f6", "h5h7", "h8h7"] {
      match.game.play(Move(uci: uci)!)
    }
    match.game.resign(.white)
    let model = ReviewModel(match: match, engine: ChessEngine { FakeEngine() })
    await model.run()
    return model
  }

  @Test func countsTheErrorsOfThePlayer() async {
    let model = await review(MatchSetup(opponent: .salem))
    #expect(model.isDone)
    #expect(model.count(.blunder) == 1)
    model.showNextError()
    #expect(model.ply == 5)
    #expect(model.shown?.judgment == .blunder)
  }

  @Test func leavesOutTheErrorsOfTheComputer() async {
    let model = await review(MatchSetup(opponent: .salem, playerSide: .black))
    #expect(model.count(.blunder) == 0)
    #expect(model.judgment(at: 4) == nil)
    // It can still be looked at.
    model.show(5)
    #expect(model.shown?.judgment == .blunder)
  }

  @Test func countsTheErrorsOfBothPeople() async {
    let model = await review(MatchSetup())
    #expect(model.count(.blunder) == 1)
    #expect(model.judgment(at: 5) != nil)
  }
}
