import ChessCore
import SwiftUI

/// A flat chess board. Pieces move by a tap on each square or by dragging.
struct BoardView: View {
  private let content: BoardContent
  private let style: BoardStyle
  @State private var play: BoardPlay

  init(_ content: BoardContent, style: BoardStyle) {
    self.content = content
    self.style = style
    _play = State(initialValue: BoardPlay(content.position))
  }

  private var canPlay: Bool { content.onMove != nil }

  var body: some View {
    GeometryReader { proxy in
      let geometry = BoardGeometry(
        size: min(proxy.size.width, proxy.size.height), orientation: content.orientation)
      let targets = play.targets(content)
      ZStack {
        Image(style.picture).resizable().interpolation(.high).accessibilityHidden(true)
        BoardMarks(
          geometry: geometry, style: style, lastMove: content.lastMove,
          highlight: content.highlight, selected: play.selected, targets: content.showsLegalMoves ? targets : .empty, position: content.position,
          hovered: hovered(geometry), showsCoordinates: content.showsCoordinates)
        // A stack of its own, so that no piece covers the arrow or the picker.
        ZStack { pieces(geometry) }
        if let arrow = content.arrow {
          ArrowShape(
            from: geometry.center(arrow.move.from), to: geometry.center(arrow.move.to),
            step: geometry.step
          )
          .fill(arrow.color)
          .transition(.opacity)
        }
        TouchSurface(isEnabled: canPlay && play.promotion == nil) { phase, point in
          handle(phase, point, geometry)
        }
        BoardAccessibility(
          frame: geometry.frame(of:), orientation: content.orientation,
          position: content.position, selected: play.selected, targets: targets,
          activate: canPlay ? { play.activate($0, content) } : nil
        )
        .accessibilityHidden(play.promotion != nil)
        if let promotion = play.promotion {
          PromotionPicker(
            side: content.position.turn, center: geometry.center(promotion.to),
            step: geometry.step, opensDown: geometry.row(promotion.to) == 0
          ) { play.finishPromotion($0, content) }
          .transition(.opacity)
        }
      }
      .frame(width: geometry.size, height: geometry.size)
      .animation(BoardPlay.fade, value: content.arrow)
      .animation(play.movement, value: content.orientation)
    }
    .aspectRatio(1, contentMode: .fit)
    .allowsHitTesting(canPlay)
    .background {
      RoundedRectangle(cornerRadius: 6)
        .shadow(color: .black.opacity(0.28), radius: 12, y: 8)
        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
    }
    .modifier(BoardPlayUpdates(play: play, content: content))
  }

  private func pieces(_ geometry: BoardGeometry) -> some View {
    ForEach(play.layout.items) { item in
      let held = play.drag.flatMap { $0.isMoving && $0.from == item.square ? $0 : nil }
      let promotion = play.promotion.flatMap { $0.from == item.square ? $0 : nil }
      Image(item.piece.picture)
        .resizable()
        .interpolation(.high)
        .frame(width: geometry.step, height: geometry.step)
        .scaleEffect(held == nil ? 1 : 1.55, anchor: .bottom)
        .shadow(color: .black.opacity(held == nil ? 0 : 0.35), radius: 8, y: 8)
        // Above the finger, which would otherwise hide it.
        .offset(y: held == nil ? 0 : -geometry.step * 0.25)
        .position(held?.point ?? geometry.center(promotion?.to ?? item.square))
        // A moving piece passes over the others.
        .zIndex(held != nil ? 2 : item.square == content.lastMove?.to || promotion != nil ? 1 : 0)
        .transition(.opacity.animation(BoardPlay.fade))
    }
    .accessibilityHidden(true)
  }

  /// The square below a piece that is being dragged, if it can go there.
  private func hovered(_ geometry: BoardGeometry) -> Square? {
    guard let drag = play.drag, drag.isMoving, let square = geometry.square(at: drag.point)
    else { return nil }
    return play.targets(content).contains(square) ? square : nil
  }

  private func handle(_ phase: TouchSurface.Phase, _ point: CGPoint, _ geometry: BoardGeometry) {
    switch phase {
    case .began:
      guard let square = geometry.square(at: point) else { return }
      if content.isOwn(square) {
        play.pickUp(square, at: point)
      } else {
        play.activate(square, content)
      }
    case .moved: play.drag(to: point)
    case .ended: play.drop(on: geometry.square(at: point), content)
    case .cancelled: play.cancelDrag()
    }
  }
}
