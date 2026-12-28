import ChessCore
import SwiftUI
import simd

/// The board of a game, in the shape that the player has chosen.
struct GameBoard: View {
  let content: BoardContent
  @Environment(AppStore.self) private var store
  @State private var hasFailed = false

  init(_ content: BoardContent) { self.content = content }

  var body: some View {
    if store.boardShape == .solid, !hasFailed {
      Board3DView(content, style: store.board3DStyle) { hasFailed = true }
        .id(store.board3DStyle)
    } else {
      BoardView(content, style: store.boardStyle)
    }
  }
}

/// A chess board with a camera around it. It is played like the flat one.
struct Board3DView: View {
  private let content: BoardContent
  private let style: Board3DStyle
  /// Called if the board can't be shown on this device.
  private let onFailure: () -> Void

  @State private var play: BoardPlay
  @State private var view: BoardSceneView?
  /// Where the camera last came to rest.
  @State private var camera: BoardCamera

  init(_ content: BoardContent, style: Board3DStyle, onFailure: @escaping () -> Void) {
    self.content = content
    self.style = style
    self.onFailure = onFailure
    _play = State(initialValue: BoardPlay(content.position))
    _camera = State(initialValue: .home(content.orientation, style))
  }

  private var canPlay: Bool { content.onMove != nil }

  var body: some View {
    GeometryReader { proxy in
      let size = min(proxy.size.width, proxy.size.height)
      let targets = play.targets(content)
      ZStack {
        if let view {
          BoardSceneSurface(
            view: view, state: state(targets), side: content.orientation,
            movable: { point in
              guard canPlay, play.promotion == nil else { return nil }
              return square(view, point, targets).flatMap { content.isOwn($0) ? $0 : nil }
            },
            tapped: { point in canPlay ? square(view, point, targets) : nil },
            onTouch: { handle($0, view) },
            onCamera: { camera = $0 }
          )
          .transition(.opacity)
        } else {
          ProgressView().accessibilityHidden(true)
        }
        BoardAccessibility(
          frame: { frame(of: $0, size) }, orientation: content.orientation,
          position: content.position, selected: play.selected, targets: targets,
          activate: canPlay ? { play.activate($0, content) } : nil
        )
        .accessibilityHidden(play.promotion != nil)
        if let promotion = play.promotion { picker(promotion, size) }
      }
      .frame(width: size, height: size)
    }
    .aspectRatio(1, contentMode: .fit)
    // Out to the gold frame, for the shadow of the board.
    .padding(.horizontal, 11 - GameLayoutSize.margin)
    .modifier(BoardPlayUpdates(play: play, content: content))
    .task {
      do {
        let models = try await BoardModels.load(style)
        try Task.checkCancellation()
        let new = try await BoardSceneView(models, side: content.orientation)
        withAnimation(.easeOut(duration: 0.25)) { view = new }
      } catch {
        if !Task.isCancelled { onFailure() }
      }
    }
  }

  private func square(_ view: BoardSceneView, _ point: CGPoint, _ targets: SquareSet) -> Square? {
    view.camera.square(at: point, position: content.position, targets: targets)
  }

  private func frame(of square: Square, _ size: CGFloat) -> CGRect {
    camera.frame(of: square).applying(CGAffineTransform(scaleX: size, y: size))
  }

  private func picker(_ promotion: BoardPlay.Promotion, _ size: CGFloat) -> some View {
    let frame = frame(of: promotion.to, size)
    let step = size / 8.4
    let opensDown = frame.midY < size / 2
    return PromotionPicker(
      side: content.position.turn,
      // Whole on the screen, wherever the camera is.
      center: CGPoint(
        x: min(max(frame.midX, step / 2), size - step / 2),
        y: min(
          max(frame.midY, step * (opensDown ? 0.5 : 3.5)), size - step * (opensDown ? 3.5 : 0.5))),
      step: step, opensDown: opensDown, dims: false
    ) { play.finishPromotion($0, content) }
    .transition(.opacity)
  }

  // MARK: The scene

  private func state(_ targets: SquareSet) -> BoardSceneState {
    let position = content.position
    var marks = Set<BoardMark3D>()
    if let move = content.lastMove { marks.formUnion([.last(move.from), .last(move.to)]) }
    if let highlight = content.highlight {
      marks.remove(.last(highlight.square))
      marks.insert(.highlight(highlight))
    }
    if let selected = play.selected { marks.insert(.selected(selected)) }
    if position.isCheck { marks.insert(.check(position.king(of: position.turn))) }
    if content.showsLegalMoves {
      for square in targets {
        marks.insert(.target(square, isCapture: position.piece(at: square) != nil))
      }
    }
    if let arrow = content.arrow { marks.insert(.arrow(arrow)) }
    var held: BoardSceneState.Held?
    if let drag = play.drag, drag.isMoving, let ground = ground(drag.point) {
      held = .init(square: drag.from, point: ground)
      if let square = Board3DSize.square(at: ground), targets.contains(square) {
        marks.insert(.hovered(square))
      }
    }
    return BoardSceneState(
      items: play.layout.items, marks: marks, held: held, promotion: play.promotion,
      coordinates: content.showsCoordinates ? content.orientation : nil)
  }

  /// The point of the board below a finger.
  private func ground(_ point: CGPoint) -> SIMD2<Float>? {
    guard let view, view.bounds.width > 0 else { return nil }
    let limit = SIMD2(repeating: BoardCamera.home(.white, style).half)
    return view.camera.ground(
      CGPoint(x: point.x / view.bounds.width, y: point.y / view.bounds.height)
    ).map { simd_clamp($0, -limit, limit) }
  }

  private func handle(_ touch: BoardSceneView.Touch, _ view: BoardSceneView) {
    switch touch {
    case .pickUp(let square, let point): play.pickUp(square, at: point)
    case .drag(let point): play.drag(to: point)
    case .drop(let point):
      play.drop(on: ground(point).flatMap(Board3DSize.square(at:)), content)
    case .cancel: play.cancelDrag()
    case .tap(let square): play.activate(square, content)
    }
  }
}

private struct BoardSceneSurface: UIViewRepresentable {
  let view: BoardSceneView
  let state: BoardSceneState
  let side: Side
  let movable: (CGPoint) -> Square?
  let tapped: (CGPoint) -> Square?
  let onTouch: (BoardSceneView.Touch) -> Void
  let onCamera: (BoardCamera) -> Void

  func makeUIView(context: Context) -> BoardSceneView { view }

  func updateUIView(_ view: BoardSceneView, context: Context) {
    view.movable = movable
    view.tapped = tapped
    view.onTouch = onTouch
    view.onCamera = onCamera
    view.reducesMotion = context.environment.accessibilityReduceMotion
    view.show(state, side: side)
  }
}
