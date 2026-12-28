import Foundation
import Testing

@testable import ChessCore

func played(_ moves: String, sourceLocation: SourceLocation = #_sourceLocation) -> Game {
  var game = Game()
  for uci in moves.split(separator: " ") {
    let isLegal = game.play(Move(uci: uci)!)
    #expect(isLegal, "\(uci) should be legal", sourceLocation: sourceLocation)
  }
  return game
}

private func refuse(
  _ uci: String, in game: Game, sourceLocation: SourceLocation = #_sourceLocation
) {
  var copy = game
  let isLegal = copy.play(Move(uci: uci)!)
  #expect(!isLegal, "\(uci) should be illegal", sourceLocation: sourceLocation)
  #expect(copy == game, sourceLocation: sourceLocation)
}

/// Knights out and back: returns to the same position after four moves.
private let shuffle = "g1f3 g8f6 f3g1 f6g8"

@Suite struct GameTests {
  @Test func rejectsAnIllegalMove() {
    let game = Game()
    refuse("e2e5", in: game)
    refuse("e7e5", in: game)
    refuse("e2e4q", in: game)
    #expect(game.ply == 0)
  }

  @Test func foolsMate() {
    let game = played("f2f3 e7e5 g2g4 d8h4")
    #expect(game.result == GameResult(.checkmate, winner: .black))
    #expect(game.moves.last?.san == "Qh4#")
    refuse("a2a3", in: game)
  }

  @Test func stalemateIsADraw() {
    // The shortest known stalemate, by Sam Loyd.
    let game = played(
      "e2e3 a7a5 d1h5 a8a6 h5a5 h7h5 h2h4 a6h6 a5c7 f7f6 "
        + "c7d7 e8f7 d7b7 d8d3 b7b8 d3h7 b8c8 f7g6 c8e6")
    #expect(game.result == GameResult(.stalemate, winner: nil))
  }

  /// Castling can be given as the king's target, or as the rook.
  @Test(arguments: ["e1g1", "e1h1"])
  func castling(uci: String) {
    let game = played("e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 \(uci)")
    #expect(game.moves.last?.san == "O-O")
    #expect(game.position.role(at: Square("g1")!) == .king)
    #expect(game.position.role(at: Square("f1")!) == .rook)
    #expect(game.captured(by: .white, at: game.ply).isEmpty)
  }

  @Test func enPassantCapturesAPawn() {
    let game = played("e2e4 a7a6 e4e5 d7d5 e5d6")
    #expect(game.moves.last?.san == "exd6")
    #expect(game.position.piece(at: Square("d5")!) == nil)
    #expect(game.captured(by: .white, at: game.ply) == [.pawn])
    #expect(game.captured(by: .black, at: game.ply).isEmpty)
    #expect(game.materialLead(of: .white, at: game.ply) == 1)
    #expect(game.materialLead(of: .black, at: game.ply) == -1)
  }

  @Test func aPawnMustChooseAPiece() {
    let game = played("a2a4 b7b5 a4b5 a7a6 b5a6 b8c6 a6a7 c6b4")
    refuse("a7b8", in: game)
    refuse("a7a8", in: game)
    refuse("a7a8q", in: game)
    var open = played("a2a4 b7b5 a4b5 a7a6 b5a6 c8b7 a6b7 b8c6")
    refuse("b7a8", in: open)
    open.play(Move(uci: "b7a8n")!)
    #expect(open.moves.last?.san == "bxa8=N")
  }

  @Test func repetition() {
    #expect(!played(shuffle).canClaimDraw)

    var three = played("\(shuffle) \(shuffle)")
    #expect(!three.isOver)
    #expect(three.canClaimDraw)
    three.claimDraw()
    #expect(three.result == GameResult(.repetition, winner: nil))

    let five = played(Array(repeating: shuffle, count: 4).joined(separator: " "))
    #expect(five.result == GameResult(.repetition, winner: nil))
  }

  @Test func otherCastlingRightsAreNotARepetition() {
    // The rook's first trip gives up castling, so the start never comes back.
    let rookTrip = "g1f3 g8f6 h1g1 h8g8 g1h1 g8h8 f3g1 f6g8"
    #expect(!played("\(rookTrip) \(shuffle)").canClaimDraw)
    #expect(played("\(rookTrip) \(shuffle) \(shuffle)").canClaimDraw)
  }

  @Test func moveRules() {
    var game = Game()
    var seen: [String: Int] = [:]
    func key(_ position: Position) -> String {
      position.fen.split(separator: " ").prefix(4).joined(separator: " ")
    }
    /// Plays without captures and pawn moves, going to the position seen least,
    /// so that none is repeated often.
    func playQuietMove() {
      let position = game.position
      let next = position.legalMoves
        .filter { position.role(at: $0.from) != .pawn && position.captured(by: $0) == nil }
        .filter { !position.playing($0).isCheck }
        .map { (move: $0, count: seen[key(position.playing($0)), default: 0]) }
        .min { $0.count < $1.count }!
      game.play(next.move)
      seen[key(game.position), default: 0] += 1
    }

    while game.ply < 100 {
      #expect(!game.canClaimDraw)
      playQuietMove()
    }
    #expect(game.canClaimDraw)
    var claimed = game
    claimed.claimDraw()
    #expect(claimed.result == GameResult(.moveRule, winner: nil))

    while !game.isOver { playQuietMove() }
    #expect(game.ply == 150)
    #expect(game.result == GameResult(.moveRule, winner: nil))
  }

  @Test func resignationAndTakingItBack() {
    var game = played("e2e4")
    game.resign(.black)
    #expect(game.result == GameResult(.resignation, winner: .white))
    game.undo()
    #expect(!game.isOver)
    #expect(game.ply == 1)
    game.undo()
    #expect(game.ply == 0)
    #expect(!game.canUndo)
  }

  @Test func aDecisionCannotChangeAFinishedGame() {
    var game = played("f2f3 e7e5 g2g4 d8h4")
    game.resign(.black)
    game.agreeDraw()
    #expect(game.result?.reason == .checkmate)
    game.undo()
    #expect(game.ply == 3)
  }
}

@Suite struct PieceLayoutTests {
  /// Checks that `layout` shows `position`.
  func expect(_ layout: PieceLayout, shows position: Position) {
    #expect(layout.items.count == position.pieces.count)
    for (square, piece) in position.pieces { #expect(layout.item(at: square)?.piece == piece) }
    #expect(Set(layout.items.map(\.id)).count == layout.items.count)
  }

  @Test func piecesKeepTheirIdentity() {
    let game = played("e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 e1g1")
    var layout = PieceLayout(.initial)
    let king = layout.item(at: Square("e1")!)!.id
    let rook = layout.item(at: Square("h1")!)!.id
    for ply in 1...game.ply {
      layout.update(to: game.position(at: ply))
      expect(layout, shows: game.position(at: ply))
    }
    #expect(layout.item(at: Square("g1")!)?.id == king)
    #expect(layout.item(at: Square("f1")!)?.id == rook)
    layout.update(to: .initial)
    expect(layout, shows: .initial)
    #expect(layout.item(at: Square("e1")!)?.id == king)
  }

  @Test func aPromotedPawnStaysTheSamePiece() {
    let game = played("a2a4 b7b5 a4b5 a7a6 b5a6 c8b7 a6b7 b8c6 b7a8q")
    var layout = PieceLayout(game.position(at: 8))
    let pawn = layout.item(at: Square("b7")!)!.id
    layout.update(to: game.position)
    #expect(layout.item(at: Square("a8")!)?.id == pawn)
    expect(layout, shows: game.position)
    layout.update(to: game.position(at: 8))
    #expect(layout.item(at: Square("b7")!)?.id == pawn)
    expect(layout, shows: game.position(at: 8))
  }
}
