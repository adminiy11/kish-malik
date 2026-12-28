public enum FENError: Error, Equatable {
  case wrongFormat
  case impossiblePosition
}

/// Reading and writing positions as one line of text.
extension Position {
  public init(fen: String) throws {
    self.init()
    let fields = fen.split(separator: " ")
    guard fields.count >= 4 else { throw FENError.wrongFormat }

    let ranks = fields[0].split(separator: "/", omittingEmptySubsequences: false)
    guard ranks.count == 8 else { throw FENError.wrongFormat }
    for (row, text) in ranks.enumerated() {
      var file = 0
      for letter in text {
        if let empty = letter.wholeNumberValue, (1...8).contains(empty) {
          file += empty
        } else if let role = Role(letter: letter), file < 8 {
          let side: Side = letter.isUppercase ? .white : .black
          put(Piece(side, role), at: Square(file: file, rank: 7 - row))
          file += 1
        } else {
          throw FENError.wrongFormat
        }
      }
      guard file == 8 else { throw FENError.wrongFormat }
    }

    switch fields[1] {
    case "w": turn = .white
    case "b": turn = .black
    default: throw FENError.wrongFormat
    }

    let hasKings = Side.allCases.allSatisfy { (squares(of: .king) & squares(of: $0)).count == 1 }
    guard hasKings, !squares(of: .pawn).intersects(.backRanks),
      !isAttacked(king(of: turn.opposite), by: turn)
    else { throw FENError.impossiblePosition }

    if fields[2] != "-" {
      for letter in fields[2] {
        let side: Side = letter.isUppercase ? .white : .black
        let rank = side == .white ? 0 : 7
        let file: Int
        switch letter.lowercased() {
        case "k": file = 7
        case "q": file = 0
        default: throw FENError.wrongFormat
        }
        let rook = Square(file: file, rank: rank)
        guard king(of: side) == Square(file: 4, rank: rank), piece(at: rook) == Piece(side, .rook)
        else { throw FENError.impossiblePosition }
        castlingRooks.insert(rook)
      }
    }

    if fields[3] != "-" {
      guard let square = Square(fields[3]) else { throw FENError.wrongFormat }
      let pawn = square.index + (turn == .white ? -8 : 8)
      guard square.rank == (turn == .white ? 5 : 2), !occupied.contains(square),
        piece(at: Square(pawn)) == Piece(turn.opposite, .pawn)
      else { throw FENError.impossiblePosition }
      enPassant = square
    }

    if fields.count >= 6 {
      guard let half = Int(fields[4]), let full = Int(fields[5]), half >= 0, full >= 1 else {
        throw FENError.wrongFormat
      }
      halfmoves = half
      fullmoves = full
    }
  }

  public var fen: String {
    let board = (0..<8).reversed().map { rank in
      var text = ""
      var empty = 0
      for file in 0..<8 {
        guard let piece = piece(at: Square(file: file, rank: rank)) else {
          empty += 1
          continue
        }
        if empty > 0 { text += "\(empty)" }
        empty = 0
        text += piece.side == .white ? String(piece.role.letter) : piece.role.letter.lowercased()
      }
      return empty > 0 ? text + "\(empty)" : text
    }
    let castling = [("K", 7), ("Q", 0), ("k", 63), ("q", 56)]
      .filter { castlingRooks.contains(Square($0.1)) }
      .map(\.0).joined()
    return [
      board.joined(separator: "/"),
      turn == .white ? "w" : "b",
      castling.isEmpty ? "-" : castling,
      legalEnPassant?.name ?? "-",
      "\(halfmoves)",
      "\(fullmoves)",
    ].joined(separator: " ")
  }
}
