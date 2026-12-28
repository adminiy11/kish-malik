import ChessCore
import Foundation
import Testing

@testable import Chess

@Suite struct CapturedPiecesTests {
  private static let all: [Role] =
    [.queen] + [.rook, .rook, .bishop, .bishop, .knight, .knight]
    + Array(repeating: .pawn, count: 8)

  @Test func eachKindTogether() {
    let mixed: [Role] = [.pawn, .knight, .bishop, .queen, .knight, .pawn, .queen, .bishop]
    #expect(
      CapturedPiecesLayout.grouped(mixed)
        == [.queen, .queen, .bishop, .bishop, .knight, .knight, .pawn, .pawn])
    #expect(CapturedPiecesLayout.grouped([]).isEmpty)
  }

  @Test func usualWidths() {
    #expect(CapturedPiecesLayout(roles: []).width(in: nil) == 0)
    #expect(CapturedPiecesLayout(roles: [.pawn]).width(in: nil) == 33)
    let oneOfEach: [Role] = [.queen, .rook, .bishop, .knight, .pawn]
    #expect(CapturedPiecesLayout(roles: oneOfEach).width(in: nil) == 109)
    #expect(CapturedPiecesLayout(roles: Self.all).width(in: nil) == 165)
    #expect(CapturedPiecesLayout(roles: Self.all).width(in: 400) == 165)
  }

  /// Nothing is left out, and nothing sticks out, however little room there is.
  @Test(arguments: [0, 60, 90, 120, 165, 300] as [CGFloat])
  func movesCloserTogether(room: CGFloat) throws {
    for roles in [Self.all, Array(repeating: .queen, count: 9) + Self.all.dropFirst().prefix(6)] {
      let layout = CapturedPiecesLayout(roles: roles)
      let width = layout.width(in: room)
      let starts = layout.starts(in: width)
      #expect(starts.count == roles.count)
      #expect(zip(starts, starts.dropFirst()).allSatisfy { $0 < $1 })
      let end = try #require(starts.last) + CapturedPiecesLayout.pieceSize
      #expect(abs(end + CapturedPiecesLayout.padding - width) < 0.001)
    }
  }
}
