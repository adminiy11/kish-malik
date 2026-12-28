import ChessCore
import FakeEngine
import Foundation
import Testing

@testable import ChessEngine

private func fake(_ scores: [String: Int] = [:]) -> ChessEngine {
  ChessEngine { FakeEngine(scores: scores) }
}

private func played(_ moves: String) -> Game {
  var game = Game()
  for uci in moves.split(separator: " ") { game.play(Move(uci: uci)!) }
  #expect(game.ply == moves.split(separator: " ").count)
  return game
}

/// The same numbers each time.
private struct Numbers: RandomNumberGenerator {
  var state: UInt64
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}

@Suite struct EngineTests {
  @Test func readsTheLinesAndTheBestMove() async throws {
    let engine = fake(["e2e4": 40, "d2d4": 30])
    let result = try await engine.search(.initial, .depth(1, lines: 2))
    #expect(result.move.uci == "e2e4")
    #expect(result.lines.map(\.move.uci) == ["e2e4", "d2d4"])
    #expect(result.lines.map(\.score) == [.centipawns(40), .centipawns(30)])
  }

  @Test func readsMatesAndSkipsBounds() {
    func parse(_ line: String) -> (rank: Int, line: EngineLine)? {
      ChessEngine.parseInfo(line.split(separator: " "))
    }
    let mate = parse("info depth 9 multipv 3 score mate -2 nodes 1 pv e7e8q a1a2")
    #expect(mate?.rank == 3)
    #expect(mate?.line == EngineLine(move: Move(uci: "e7e8q")!, score: .mate(-2)))
    #expect(parse("info depth 9 score cp 20 lowerbound pv e2e4") == nil)
    #expect(parse("info string hello") == nil)
  }

  @Test func answersOneQuestionAtATime() async throws {
    let process = FakeEngine()
    let engine = ChessEngine { process }
    let results = try await withThrowingTaskGroup(of: Move.self) { group in
      for _ in 0..<5 {
        group.addTask { try await engine.search(.initial, .depth(1)).move }
      }
      return try await group.reduce(into: []) { $0.append($1) }
    }
    #expect(results.count == 5)
    #expect(process.commands.filter { $0.hasPrefix("go") }.count == 5)
  }

  @Test func aCancelledQuestionIsStoppedAndTheNextOneAnswered() async throws {
    let process = FakeEngine(responds: false)
    let engine = ChessEngine { process }
    let first = Task { try await engine.search(.initial, .depth(1)) }
    while !process.commands.contains("go depth 1") { try await Task.sleep(for: .milliseconds(1)) }
    let skipped = Task { try await engine.search(.initial, .depth(2)) }
    let last = Task { try await engine.search(.initial, .depth(3)) }
    skipped.cancel()
    first.cancel()
    await #expect(throws: CancellationError.self) { try await first.value }
    await #expect(throws: CancellationError.self) { try await skipped.value }
    while !process.commands.contains("go depth 3") { try await Task.sleep(for: .milliseconds(1)) }
    process.send("stop")
    #expect(try await !last.value.lines.isEmpty)
    #expect(!process.commands.contains("go depth 2"))
  }

  @Test func startsAgainAfterAFailure() async throws {
    let attempts = Attempts()
    let engine = ChessEngine {
      if await attempts.next() == 1 { throw EngineError.cannotStart("no memory") }
      return FakeEngine()
    }
    await #expect(throws: EngineError.self) { try await engine.search(.initial, .depth(1)) }
    _ = try await engine.search(.initial, .depth(1))
  }

  @Test func startsAgainWhenTheEngineHangs() async throws {
    let attempts = Attempts()
    let engine = ChessEngine(patience: .milliseconds(20)) {
      FakeEngine(responds: await attempts.next() > 1)
    }
    let limit = SearchLimit.time(.milliseconds(1))
    await #expect(throws: EngineError.timedOut) { try await engine.search(.initial, limit) }
    _ = try await engine.search(.initial, limit)
  }

  @Test func aScoreTurnsAroundForTheOtherSide() {
    #expect(Score.centipawns(0).winChance == 0.5)
    let sum = Score.centipawns(200).winChance + Score.centipawns(200).flipped.winChance
    #expect(abs(sum - 1) < 1e-9)
    #expect(Score.mate(1).value > Score.mate(5).value)
    #expect(Score.mate(0).value < Score.mate(-5).value)
  }

  @Test func strongerOpponentsPlayFewerBadMoves() async throws {
    let engine = fake(["e2e4": 300])
    var random = Numbers(state: 1)
    var hits: [Opponent: Int] = [:]
    for opponent in Opponent.allCases {
      for _ in 0..<100 {
        let move = try await opponent.chooseMove(engine, .initial, using: &random)
        #expect(Position.initial.isLegal(move))
        if move.uci == "e2e4" { hits[opponent, default: 0] += 1 }
      }
    }
    #expect(hits[.salem]! < hits[.noura]!)
    #expect(hits[.master] == 100)
  }

  @Test func theReviewFindsTheBlunder() async throws {
    // White hangs the queen, and Black takes it.
    let game = played("e2e4 e7e5 d1h5 g8f6 h5h7 h8h7")
    let reviewed = try await fake().review(game).reduce(into: []) { $0.append($1) }
    #expect(reviewed.count == 6)
    #expect(reviewed[4].judgment == .blunder)
    #expect(reviewed[4].bestSan != "Qxh7")
    #expect(reviewed[5].judgment <= .good)
  }

  @Test func theReviewEndsWithCheckmate() async throws {
    let game = played("f2f3 e7e5 g2g4 d8h4")
    let reviewed = try await fake().review(game).reduce(into: []) { $0.append($1) }
    #expect(reviewed.last?.judgment == .best)
  }

  @Test func warnsAboutABlunderOnly() async throws {
    let blunder = try await fake().findBlunder(played("e2e4 e7e5 d1h5 g8f6 h5h7"))
    #expect(blunder?.to == Square("h7"))
    #expect(try await fake().findBlunder(played("e2e4")) == nil)
  }
}

private actor Attempts {
  private var count = 0
  func next() -> Int {
    count += 1
    return count
  }
}

/// With the real engine, which allows only one at a time.
@Suite(.serialized) struct StockfishTests {
  @Test func findsMateAndCanStartAgain() async throws {
    for _ in 0..<2 {
      let process = try await StockfishProcess.start()
      let engine = ChessEngine { process }
      let game = played("e2e4 e7e5 f1c4 b8c6 d1h5 g8f6")
      let result = try await engine.search(game.position, .depth(10))
      #expect(result.move.uci == "h5f7")
      #expect(result.lines.first?.score == .mate(1))

      let blunder = try await engine.findBlunder(played("e2e4 e7e5 d1h5 b8c6 h5e5"))
      #expect(blunder?.uci == "c6e5")

      // An answer in time shows that the engine is optimized.
      let start = ContinuousClock.now
      _ = try await engine.search(.initial, .depth(14))
      #expect(ContinuousClock.now - start < .seconds(3))

      let task = Task { try await engine.search(.initial, .time(.seconds(60))) }
      try await Task.sleep(for: .milliseconds(100))
      task.cancel()
      await #expect(throws: CancellationError.self) { try await task.value }
      await process.close()
    }
  }

  @Test func everyOpponentPlaysAGame() async throws {
    let process = try await StockfishProcess.start()
    let engine = ChessEngine { process }
    for opponent in Opponent.allCases {
      var game = Game()
      while !game.isOver, game.ply < 12 {
        let move = try await opponent.chooseMove(
          engine, game.position, thinkTime: .milliseconds(20))
        let isLegal = game.play(move)
        #expect(isLegal)
      }
    }
    await process.close()
  }
}
