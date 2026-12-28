import ChessCore
import SwiftUI

enum BoardShape: String, CaseIterable {
  case flat, solid

  var name: LocalizedStringResource { self == .flat ? .boardFlat : .board3D }
}

/// The 3D boards that the player can choose from. Each is a file of models.
enum Board3DStyle: String, CaseIterable {
  case walnut, damascus

  var name: LocalizedStringResource { self == .walnut ? .boardWalnut : .boardDamascus }

  /// A corner of the board, to choose it by.
  var picture: ImageResource { self == .walnut ? .walnut : .damascus }
}

/// Sizes in the models, in metres. The middle of the board is the origin, y is up
/// and White sits at positive z.
enum Board3DSize {
  static let square: Float = 0.05
  static let top: Float = 0
  static let bottom: Float = -0.031

  static func center(_ square: Square) -> SIMD2<Float> {
    SIMD2(Float(square.file) - 3.5, 3.5 - Float(square.rank)) * Self.square
  }

  static func square(at point: SIMD2<Float>) -> Square? {
    let file = Int((point.x / square + 4).rounded(.down))
    let rank = Int((4 - point.y / square).rounded(.down))
    guard (0..<8).contains(file), (0..<8).contains(rank) else { return nil }
    return Square(file: file, rank: rank)
  }

  /// From the middle of the board to its outer edge.
  static func half(_ style: Board3DStyle) -> Float {
    (style == .walnut ? 4.84 : 5.26) * square
  }

  static func height(_ role: Role) -> Float {
    let squares: Float =
      switch role {
      case .pawn: 0.90
      case .rook: 1.00
      case .knight: 1.14
      case .bishop: 1.24
      case .queen: 1.42
      case .king: 1.68
      }
    return squares * square
  }
}
