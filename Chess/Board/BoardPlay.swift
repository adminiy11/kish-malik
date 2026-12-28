import ChessCore
import SwiftUI

/// What a board shows, whether it is flat or not.
struct BoardContent {
  struct Arrow: Hashable {
    let move: Move
    let color: Color
  }

  /// A square to look at, in the colour that says why.
  struct Highlight: Hashable {
    let square: Square
    let color: Color
  }

  var position: Position
  var lastMove: Move?
  var orientation = Side.white
  var showsCoordinates = true
  var showsLegalMoves = true
  var arrow: Arrow?
  var highlight: Highlight?

  /// Returns whether the move was played. Without it, nothing can be moved.
  var onMove: ((Move, Arrival) -> Bool)?

  func isOwn(_ square: Square) -> Bool { position.piece(at: square)?.side == position.turn }
}

/// What a player is doing on a board: the piece selected or held, and the choice
/// for a pawn that promotes.
@Observable final class BoardPlay {
  /// A piece held by a finger.
  struct Drag: Equatable {
    let from: Square
    let start: CGPoint
    var point: CGPoint
    /// False while the touch may still become a tap.
    var isMoving = false
    /// Whether the piece was already selected, so that a tap puts it down.
    let wasSelected: Bool
  }

  struct Promotion: Equatable {
    let from: Square
    let to: Square
  }

  private(set) var layout: PieceLayout
  private(set) var selected: Square?
  private(set) var drag: Drag?
  private(set) var promotion: Promotion?
  @ObservationIgnored var reducesMotion = false

  init(_ position: Position) { layout = PieceLayout(position) }

  static let fade = Animation.easeOut(duration: 0.16)
  var movement: Animation? { reducesMotion ? nil : .spring(duration: 0.34, bounce: 0.18) }

  func targets(_ content: BoardContent) -> SquareSet {
    guard let selected, content.onMove != nil else { return .empty }
    return content.position.legalTargets(from: selected)
  }

  /// Follows a change of position that was not made here, or confirms one that was.
  func show(_ position: Position) {
    withAnimation(movement) {
      layout.update(to: position)
      drag = nil
    }
    selected = nil
    promotion = nil
  }

  func reset() {
    selected = nil
    drag = nil
    promotion = nil
  }

  // MARK: Touches

  /// Takes the piece of the player on `square`.
  func pickUp(_ square: Square, at point: CGPoint) {
    drag = Drag(from: square, start: point, point: point, wasSelected: selected == square)
    withAnimation(Self.fade) { selected = square }
  }

  func drag(to point: CGPoint) {
    guard var next = drag else { return }
    next.point = point
    if !next.isMoving, hypot(point.x - next.start.x, point.y - next.start.y) > 5 {
      next.isMoving = true
      withAnimation(reducesMotion ? nil : .spring(duration: 0.18)) { drag = next }
    } else {
      drag = next
    }
  }

  /// Lets go of the piece over `square`, or outside the board.
  func drop(on square: Square?, _ content: BoardContent) {
    guard let ended = drag else { return }
    if ended.isMoving {
      if let square, play(from: ended.from, to: square, content) { return }
      withAnimation(movement) { drag = nil }
      // Dropped somewhere else than where it came from.
      if square != ended.from { withAnimation(Self.fade) { selected = nil } }
    } else {
      drag = nil
      if ended.wasSelected { withAnimation(Self.fade) { selected = nil } }
    }
  }

  /// As if the piece had not been touched.
  func cancelDrag() {
    if drag?.wasSelected == false { withAnimation(Self.fade) { selected = nil } }
    withAnimation(movement) { drag = nil }
  }

  /// A tap on a square, or the same with VoiceOver.
  func activate(_ square: Square, _ content: BoardContent) {
    if let selected, selected != square, play(from: selected, to: square, content) { return }
    withAnimation(Self.fade) {
      selected = content.isOwn(square) && square != selected ? square : nil
    }
  }

  // MARK: Moves

  /// Returns false if the piece can't go there.
  private func play(from: Square, to: Square, _ content: BoardContent) -> Bool {
    let position = content.position
    guard content.onMove != nil else { return false }
    if position.isPromotion(from: from, to: to) {
      guard position.legalTargets(from: from).contains(to) else { return false }
      withAnimation(movement) {
        promotion = Promotion(from: from, to: to)
        drag = nil
      }
      selected = nil
      return true
    }
    let move = position.normalized(Move(from: from, to: to))
    guard position.isLegal(move) else { return false }
    commit(move, drag?.isMoving == true ? .dropped : .slides, content)
    return true
  }

  /// Makes the pawn a `role`, or takes the move back without one.
  func finishPromotion(_ role: Role?, _ content: BoardContent) {
    guard let promotion else { return }
    guard let role else {
      withAnimation(movement) { self.promotion = nil }
      return
    }
    commit(Move(from: promotion.from, to: promotion.to, promotion: role), .placed, content)
  }

  /// Shows the move at once, from where the finger is, and then reports it.
  private func commit(_ move: Move, _ arrival: Arrival, _ content: BoardContent) {
    withAnimation(movement) {
      layout.update(to: content.position.playing(move))
      drag = nil
      promotion = nil
    }
    withAnimation(Self.fade) { selected = nil }
    if content.onMove?(move, arrival) != true {
      withAnimation(movement) { layout.update(to: content.position) }
    }
  }
}

/// What both boards do when what they show changes.
struct BoardPlayUpdates: ViewModifier {
  let play: BoardPlay
  let content: BoardContent
  @Environment(\.accessibilityReduceMotion) private var reducesMotion

  func body(content view: Content) -> some View {
    view
      // White plays from a to h in every language.
      .environment(\.layoutDirection, .leftToRight)
      .sensoryFeedback(.selection, trigger: play.selected) { _, new in new != nil }
      .onChange(of: reducesMotion, initial: true) { play.reducesMotion = reducesMotion }
      .onChange(of: content.position) { play.show(content.position) }
      .onChange(of: content.onMove == nil) { play.reset() }
  }
}
