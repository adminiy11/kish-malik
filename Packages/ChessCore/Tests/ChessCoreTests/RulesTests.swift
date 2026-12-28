import Testing

@testable import ChessCore

/// Counts every line of play to a fixed depth.
private func perft(_ position: Position, _ depth: Int) -> Int {
  let moves = position.legalMoves
  if depth == 1 { return moves.count }
  return moves.reduce(0) { $0 + perft(position.playing($1), depth - 1) }
}

@Suite struct RulesTests {
  /// Compares with the numbers that chess programs agree on:
  /// https://www.chessprogramming.org/Perft_Results
  ///
  /// A mistake in castling, en passant, promotion, pins or checks changes a count.
  @Test(arguments: [
    // The initial position.
    ("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", [20, 400, 8902, 197281]),
    // Castling and captures (Kiwipete).
    ("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2039, 97862]),
    // En passant pins.
    ("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2812, 43238]),
    // Promotions while in check.
    ("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467]),
    // Promotion with capture.
    ("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", [44, 1486, 62379]),
  ])
  func perftCounts(fen: String, counts: [Int]) throws {
    let position = try Position(fen: fen)
    #expect(position.fen == fen)
    for (i, count) in counts.enumerated() {
      #expect(perft(position, i + 1) == count, "depth \(i + 1)")
    }
  }

  @Test func readsAndWritesFEN() throws {
    // The en passant square is written only if a pawn can capture there.
    var game = Game()
    game.play(Move(uci: "e2e4")!)
    #expect(game.position.fen == "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1")
    let open = "rnbqkbnr/ppp1pppp/8/8/3pP3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 3"
    #expect(try Position(fen: open).fen == open)
  }

  @Test(arguments: [
    "", "8/8/8/8/8/8/8/8 w - - 0 1", "k7/8/8/8/8/8/8/K6 w - - 0 1", "kk6/8/8/8/8/8/8/K7 w - - 0 1",
    // The side that has just moved is in check.
    "k6R/8/8/8/8/8/8/K7 w - - 0 1",
    "k7/8/8/8/8/8/8/K7 w K - 0 1", "k7/8/8/8/8/8/8/K7 w - e6 0 1",
  ])
  func refusesBadFEN(fen: String) {
    #expect(throws: FENError.self) { try Position(fen: fen) }
  }

  @Test func namesMovesThatNeedMoreThanTheTarget() throws {
    let rooks = try Position(fen: "7k/8/8/R7/8/8/7K/R4R2 w - - 0 1")
    #expect(rooks.san(Move(uci: "a1a3")!) == "R1a3")
    #expect(rooks.san(Move(uci: "a1d1")!) == "Rad1")
    let queens = try Position(fen: "8/k7/8/8/4Q2Q/8/8/K6Q w - - 0 1")
    #expect(queens.san(Move(uci: "h4e1")!) == "Qh4e1")
  }

  @Test(arguments: [
    ("k7/8/8/8/8/8/8/K7 w - - 0 1", true, true),
    ("k7/8/8/8/8/8/8/KN6 w - - 0 1", true, true),
    ("k7/8/8/8/8/8/8/KNN5 w - - 0 1", false, true),
    ("kb6/8/8/8/8/8/8/KB6 w - - 0 1", false, false),
    ("k1b5/8/8/8/8/8/8/KB6 w - - 0 1", true, true),
    ("k7/p7/8/8/8/8/8/KB6 w - - 0 1", false, false),
    ("k7/8/8/8/8/8/P7/K7 w - - 0 1", false, true),
  ])
  func insufficientMaterial(fen: String, white: Bool, black: Bool) throws {
    let position = try Position(fen: fen)
    #expect(position.hasInsufficientMaterial(.white) == white)
    #expect(position.hasInsufficientMaterial(.black) == black)
  }
}
