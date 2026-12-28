import ChessCore
import Foundation
import Testing

@testable import Chess

@MainActor @Suite struct BoardGeometryTests {
  private let boards = [Side.white, .black].map { BoardGeometry(size: 390, orientation: $0) }

  @Test func aSquareIsFoundAtItsCenter() {
    for board in boards {
      for square in Square.all { #expect(board.square(at: board.center(square)) == square) }
    }
  }

  @Test func theSquaresAndTheFrameFillTheBoard() {
    for board in boards {
      #expect(abs(8 * board.step + 2 * board.frame - board.size) < 0.001)
    }
  }

  @Test func theFrameIsNoSquare() {
    for board in boards {
      let middle = board.size / 2
      for edge in [board.frame / 2, board.size - board.frame / 2] {
        #expect(board.square(at: CGPoint(x: edge, y: middle)) == nil)
        #expect(board.square(at: CGPoint(x: middle, y: edge)) == nil)
        #expect(board.square(at: CGPoint(x: edge, y: edge)) == nil)
      }
    }
  }
}
