import ChessCore
import SwiftUI

/// The boards that the player can choose from.
enum BoardStyle: String, CaseIterable {
  case brown, black

  /// The squares with the frame around them.
  var picture: ImageResource { self == .brown ? .brown : .black }

  /// Behind pieces that are shown away from the board.
  var dark: Color {
    self == .brown
      ? Color(red: 0.604, green: 0.388, blue: 0.251) : Color(red: 0.384, green: 0.404, blue: 0.427)
  }

  /// The letters and numbers on the frame.
  var coordinate: Color {
    self == .brown
      ? Color(red: 0.941, green: 0.839, blue: 0.643) : Color(red: 0.886, green: 0.898, blue: 0.914)
  }

  var name: LocalizedStringResource { self == .brown ? .boardBrown : .boardBlack }
}

extension Piece {
  var picture: ImageResource {
    switch (side, role) {
    case (.white, .king): .wK
    case (.white, .queen): .wQ
    case (.white, .rook): .wR
    case (.white, .bishop): .wB
    case (.white, .knight): .wN
    case (.white, .pawn): .wP
    case (.black, .king): .bK
    case (.black, .queen): .bQ
    case (.black, .rook): .bR
    case (.black, .bishop): .bB
    case (.black, .knight): .bN
    case (.black, .pawn): .bP
    }
  }
}

/// Where things are on a board of a certain size on the screen.
struct BoardGeometry: Equatable {
  /// In the pictures, a square is 200 pixels wide and the frame 64.
  private static let units = 1728.0

  let size: CGFloat
  let orientation: Side

  var step: CGFloat { size * 200 / Self.units }
  var frame: CGFloat { size * 64 / Self.units }

  func square(column: Int, row: Int) -> Square {
    orientation == .white
      ? Square(file: column, rank: 7 - row) : Square(file: 7 - column, rank: row)
  }

  func column(_ square: Square) -> Int { orientation == .white ? square.file : 7 - square.file }
  func row(_ square: Square) -> Int { orientation == .white ? 7 - square.rank : square.rank }

  func center(_ square: Square) -> CGPoint {
    CGPoint(
      x: frame + step * (CGFloat(column(square)) + 0.5),
      y: frame + step * (CGFloat(row(square)) + 0.5))
  }

  func frame(of square: Square) -> CGRect {
    let center = center(square)
    return CGRect(x: center.x - step / 2, y: center.y - step / 2, width: step, height: step)
  }

  func square(at point: CGPoint) -> Square? {
    let column = Int(((point.x - frame) / step).rounded(.down))
    let row = Int(((point.y - frame) / step).rounded(.down))
    guard (0..<8).contains(column), (0..<8).contains(row) else { return nil }
    return square(column: column, row: row)
  }
}
