import ChessCore
import Foundation
import Testing
import simd

@testable import Chess

@MainActor @Suite struct BoardCameraTests {
  private let cameras: [BoardCamera] = [
    .home(.white, .walnut), .home(.black, .damascus),
    BoardCamera(yaw: 0.8, pitch: 40 * .pi / 180, half: Board3DSize.half(.walnut)),
    BoardCamera(yaw: -2, pitch: 85 * .pi / 180, zoom: 2, focus: [0.05, -0.04], half: 0.26),
  ]

  @Test func aSquareIsFoundWhereItIsSeen() {
    for camera in cameras {
      for square in Square.all {
        let center = Board3DSize.center(square)
        let seen = camera.project([center.x, 0, center.y])
        #expect(camera.ground(seen).flatMap(Board3DSize.square(at:)) == square)
      }
    }
  }

  @Test func theWholeBoardFillsTheViewFromEverySide() {
    for style in Board3DStyle.allCases {
      for yaw in stride(from: Float(0), to: 6.3, by: 0.4) {
        for pitch: Float in [35, 56, 85] {
          let camera = BoardCamera(
            yaw: yaw, pitch: pitch * .pi / 180, half: Board3DSize.half(style))
          let corners = [(-1, -1), (1, -1), (-1, 1), (1, 1)].map { (x: Float, z: Float) in
            camera.project([x * camera.half, 0, z * camera.half])
          }
          #expect(corners.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
          #expect(corners.map(\.x).max()! - corners.map(\.x).min()! > 0.85)
        }
      }
    }
  }

  @Test func eachPlayerSitsBehindTheirPieces() {
    let a1 = Square("a1")!
    let white = BoardCamera.home(.white, .walnut).frame(of: a1)
    let black = BoardCamera.home(.black, .walnut).frame(of: a1)
    #expect(white.midX < 0.5 && white.midY > 0.5)
    #expect(black.midX > 0.5 && black.midY < 0.5)
  }

  @Test func aTallPieceIsTouchedAboveItsSquare() {
    let camera = BoardCamera.home(.white, .walnut)
    let e1 = Square("e1")!
    let center = Board3DSize.center(e1)
    let head = camera.project([center.x, 0.055, center.y])
    #expect(camera.ground(head).flatMap(Board3DSize.square(at:)) != e1)
    #expect(camera.square(at: head, position: .initial, targets: .empty) == e1)
  }

  @Test func theMiddleOfATargetWinsOverAPieceInFrontOfIt() throws {
    var game = Game()
    for move in ["e2e4", "a7a6", "e4e5", "d7d5"] { game.play(Move(uci: move)!) }
    let camera = BoardCamera.home(.white, .walnut)
    let d6 = Square("d6")!
    let targets = game.position.legalTargets(from: Square("e5")!)
    let center = Board3DSize.center(d6)
    let point = camera.project([center.x, 0, center.y])
    #expect(camera.square(at: point, position: game.position, targets: targets) == d6)
  }

  @Test func theCameraStaysAboveTheBoard() {
    var camera = BoardCamera.home(.white, .walnut)
    camera.orbit(by: CGSize(width: 0, height: 5))
    #expect(camera.pitch == BoardCamera.pitches.upperBound)
    camera.orbit(by: CGSize(width: 0, height: -9))
    #expect(camera.pitch == BoardCamera.pitches.lowerBound)
  }

  @Test func zoomingKeepsWhatIsBetweenTheFingers() {
    var camera = BoardCamera.home(.white, .walnut)
    let point = CGPoint(x: 0.4, y: 0.6)
    let before = camera.ground(point)!
    camera.zoom(by: 1.6, from: point, to: point)
    #expect(distance(camera.ground(point)!, before) < 0.002)
    camera.zoom(by: 0.1, from: point, to: point)
    #expect(camera.zoom == 1)
    #expect(camera.focus == .zero)
  }

  @Test func theBoardTurnsTheShortWayRound() {
    let from = BoardCamera(yaw: 3, half: 0.24)
    let half = from.moved(to: BoardCamera(yaw: -3, half: 0.24), 0.5)
    #expect(abs(remainder(half.yaw - .pi, 2 * .pi)) < 0.01)
  }
}

@MainActor @Suite struct BoardPlayTests {
  /// The moves played, in a class so that the board can add to them.
  private final class Played {
    var moves: [String] = []
    var arrivals: [Arrival] = []
  }

  private func content(_ moves: String = "", _ played: Played) -> BoardContent {
    var game = Game()
    for uci in moves.split(separator: " ") { game.play(Move(uci: String(uci))!) }
    return BoardContent(position: game.position) {
      played.moves.append($0.uci)
      played.arrivals.append($1)
      return true
    }
  }

  @Test func twoTapsMove() {
    let played = Played()
    let content = content("", played)
    let play = BoardPlay(content.position)
    play.activate(Square("e2")!, content)
    #expect(play.targets(content).count == 2)
    play.activate(Square("e4")!, content)
    #expect(played.moves == ["e2e4"])
    #expect(played.arrivals == [.slides])
    #expect(play.selected == nil)
    #expect(play.layout.item(at: Square("e4")!) != nil)
  }

  @Test func aPieceIsDraggedOrPutBack() {
    let played = Played()
    let content = content("", played)
    let play = BoardPlay(content.position)
    play.pickUp(Square("g1")!, at: .zero)
    play.drag(to: CGPoint(x: 40, y: 0))
    play.drop(on: Square("g5")!, content)
    #expect(played.moves.isEmpty && play.drag == nil && play.selected == nil)
    play.pickUp(Square("g1")!, at: .zero)
    play.drag(to: CGPoint(x: 40, y: 0))
    play.drop(on: Square("f3")!, content)
    #expect(played.moves == ["g1f3"])
    #expect(played.arrivals == [.dropped])
  }

  @Test func aTouchThatIsTakenAwaySelectsNothing() {
    let content = content("", Played())
    let play = BoardPlay(content.position)
    play.pickUp(Square("g1")!, at: .zero)
    play.cancelDrag()
    #expect(play.selected == nil && play.drag == nil)
  }

  @Test func aPawnWaitsForTheChoice() {
    let played = Played()
    let content = content("a2a4 b7b5 a4b5 a7a6 b5a6 c8b7 a6b7 b8c6", played)
    let play = BoardPlay(content.position)
    play.activate(Square("b7")!, content)
    play.activate(Square("a8")!, content)
    #expect(play.promotion != nil && played.moves.isEmpty)
    play.finishPromotion(nil, content)
    #expect(play.promotion == nil && played.moves.isEmpty)
    play.activate(Square("b7")!, content)
    play.activate(Square("a8")!, content)
    play.finishPromotion(.knight, content)
    #expect(played.moves == ["b7a8n"])
    #expect(played.arrivals == [.placed])
  }
}

@MainActor @Suite struct Board3DTests {
  @Test(arguments: Board3DStyle.allCases) func theModelsHaveEveryPiece(_ style: Board3DStyle)
    async throws
  {
    let models = try await BoardModels.load(style)
    #expect(models.pieces.count == 12)
    for (piece, model) in models.pieces {
      let bounds = model.visualBounds(relativeTo: nil)
      #expect(abs(bounds.min.y) < 0.002, "\(piece) stands on the board")
      #expect(abs(bounds.max.y - Board3DSize.height(piece.role)) < 0.008, "\(piece) is as high")
    }
    let board = models.board.visualBounds(relativeTo: nil)
    #expect(abs(board.max.x - Board3DSize.half(style)) < 0.002)
    #expect(abs(board.min.y - Board3DSize.bottom) < 0.002)
  }

  @Test func aNewPlayerStartsWithTheFlatBoard() {
    let name = "test.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let store = AppStore(defaults: defaults)
    #expect(store.boardShape == .flat && store.board3DStyle == .walnut)
    store.boardShape = .solid
    store.board3DStyle = .damascus
    let again = AppStore(defaults: defaults)
    #expect(again.boardShape == .solid && again.board3DStyle == .damascus)
  }
}
