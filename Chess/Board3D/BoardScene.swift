import ChessCore
import RealityKit
import SwiftUI

/// What there is to see on a 3D board, apart from the camera.
struct BoardSceneState: Equatable {
  struct Held: Equatable {
    let square: Square
    /// Where the finger is, on the board.
    let point: SIMD2<Float>
  }

  var items: [PieceLayout.Item]
  var marks: Set<BoardMark3D>
  var held: Held?
  /// A pawn that waits on its last square for the choice of the player.
  var promotion: BoardPlay.Promotion?
  /// The side whose player reads the coordinates, if they are shown.
  var coordinates: Side?
}

/// The board, the pieces and the marks, and how they move.
final class BoardScene {
  private struct Timing {
    var elapsed: Double
    let duration: Double

    init(duration: Double, delay: Double = 0) {
      elapsed = -delay
      self.duration = duration
    }

    /// From 0 to 1, and 1 when it is over.
    var progress: Float { Float(min(max(elapsed / duration, 0), 1)) }
    var isDone: Bool { elapsed >= duration }
  }

  /// A piece on its way to `to`.
  private struct Motion {
    var timing: Timing
    let from: SIMD3<Float>
    let to: SIMD3<Float>
    let arc: Float
    /// Fades out and in again instead of sliding.
    let fades: Bool
  }

  private final class Node {
    var item: PieceLayout.Item
    var shown: Piece
    let root = Entity()
    let body = Entity()
    let contact: Entity
    /// Where the piece is, with its height above the board.
    var place: SIMD3<Float>
    var motion: Motion?
    var isHeld = false

    init(_ item: PieceLayout.Item, contact: Entity) {
      self.item = item
      shown = item.piece
      self.contact = contact
      let center = Board3DSize.center(item.square)
      place = SIMD3(center.x, 0, center.y)
      root.addChild(body)
      root.addChild(contact)
    }
  }

  let root = Entity()
  /// Stays where it is when the board turns to the other player.
  let lamp = BoardScene.makeLamp()
  private let shadow: Entity
  private let models: BoardModels
  private let textures: MarkTextures
  private var nodes: [Int: Node] = [:]
  private var leaving: [(node: Node, timing: Timing)] = []
  private var marks: [BoardMark3D: Entity] = [:]
  private var fades: [(entity: Entity, from: Float, to: Float, timing: Timing)] = []
  private var coordinates: [Side: Entity] = [:]
  private var state: BoardSceneState?
  private var heldTarget: SIMD3<Float>?
  var reducesMotion = false

  init(_ models: BoardModels) throws {
    self.models = models
    textures = try MarkTextures()
    shadow = try Self.makeShadow(models.shadow)
    let board = models.board.clone(recursive: true)
    // Letters that can be read from both sides take the place of these.
    board.findEntity(named: "letters")?.isEnabled = false
    root.addChild(board)
    root.addChild(shadow)
  }

  var isMoving: Bool {
    !leaving.isEmpty || !fades.isEmpty || nodes.values.contains { $0.motion != nil }
      || heldTarget.map { target in
        nodes.values.contains { $0.isHeld && distance($0.place, target) > 0.0001 }
      } ?? false
  }

  // MARK: Light and shadow

  /// From the back left, where the brightest lamp of the studio is.
  private static func makeLamp() -> Entity {
    let lamp = DirectionalLight()
    lamp.light.color = UIColor(red: 1, green: 0.89, blue: 0.74, alpha: 1)
    lamp.light.intensity = 8000
    lamp.shadow = .init(
      shadowProjection: .automatic(maximumDistance: 2.5), depthBias: 1, cullMode: nil)
    lamp.look(at: .zero, from: [-0.62, 0.9, -0.3], relativeTo: nil)
    return lamp
  }

  private static func makeShadow(_ texture: TextureResource) throws -> Entity {
    let shadow = ModelEntity(
      mesh: .generatePlane(width: 0.8, depth: 0.8),
      materials: [MarkTextures.dark(texture, opacity: 1)])
    shadow.position.y = Board3DSize.bottom
    return shadow
  }

  /// Turns the board below the light.
  func turn(_ angle: Float) {
    let turn = simd_quatf(angle: angle, axis: [0, 1, 0])
    root.orientation = turn
    // In its picture, the shadow falls to the right and to the front.
    let fall = SIMD3<Float>(0.006, 0, 0.011)
    shadow.position = turn.inverse.act(fall) - fall + [0, Board3DSize.bottom, 0]
  }

  // MARK: Changes

  func show(_ next: BoardSceneState) throws {
    let last = state
    if next == last { return }
    state = next
    if next.items != last?.items || next.promotion != last?.promotion
      || next.held?.square != last?.held?.square
    {
      showPieces(next, isFirst: last == nil)
    }
    heldTarget = next.held.map { SIMD3($0.point.x, 0.045, $0.point.y) }
    if next.marks != last?.marks { try showMarks(next.marks, isFirst: last == nil) }
    if next.coordinates != last?.coordinates || last == nil { showCoordinates(next.coordinates) }
  }

  private func showPieces(_ next: BoardSceneState, isFirst: Bool) {
    var longest = 0.0
    let moved = next.items.filter { nodes[$0.id].map { $0.item.square } ?? $0.square != $0.square }
    // The king goes first, and the rook jumps over it.
    let castles =
      moved.count == 2 && Set(moved.map(\.piece.role)) == [.king, .rook]
      && moved[0].piece.side == moved[1].piece.side

    for item in next.items {
      guard let node = nodes[item.id] else {
        let node = Node(item, contact: textures.contact())
        dress(node)
        nodes[item.id] = node
        root.addChild(node.root)
        place(node)
        if !isFirst { fade(node.root, from: 0, to: 1, duration: 0.2) }
        continue
      }
      let isHeld = next.held?.square == item.square
      let square = next.promotion?.from == item.square ? next.promotion!.to : item.square
      let center = Board3DSize.center(square)
      let to = SIMD3(center.x, 0, center.y)
      let wasHeld = node.isHeld
      node.item = item
      node.isHeld = isHeld
      if isHeld {
        node.motion = nil
        continue
      }
      if node.motion.map({ $0.to == to }) ?? (node.place == to) {
        if node.motion == nil, node.shown != item.piece { dress(node) }
        continue
      }
      let squares = Double(distance(node.place, to) / Board3DSize.square)
      let jumps = item.piece.role == .knight || (castles && item.piece.role == .rook)
      let timing: Timing
      if reducesMotion {
        timing = Timing(duration: Travel3D.reduced)
      } else if wasHeld {
        timing = Timing(duration: Travel3D.dropped)
      } else {
        timing = Timing(
          duration: Travel3D.sliding(squares: squares),
          delay: castles && item.piece.role == .rook ? 0.16 : 0)
      }
      node.motion = Motion(
        timing: timing, from: node.place, to: to,
        arc: wasHeld ? 0 : castles && jumps ? 0.1 : jumps ? 0.05 : 0.007,
        fades: reducesMotion && !wasHeld)
      if !wasHeld { longest = max(longest, timing.duration) }
    }

    let here = Set(next.items.map(\.id))
    for (id, node) in nodes where !here.contains(id) {
      nodes[id] = nil
      // Until the other piece is there.
      leaving.append((node, Timing(duration: 0.2, delay: reducesMotion ? 0 : longest * 0.55)))
    }
  }

  /// Gives a piece its model.
  private func dress(_ node: Node) {
    node.shown = node.item.piece
    for child in Array(node.body.children) { child.removeFromParent() }
    guard let model = models.pieces[node.shown]?.clone(recursive: true) else { return }
    node.body.addChild(model)
    if node.shown.role == .knight {
      // To the left, to show the profile, and a little towards the other side.
      node.body.orientation = simd_quatf(
        angle: node.shown.side == .white ? Self.knightTurn : Self.knightTurn + .pi, axis: [0, 1, 0])
    }
    let width: Float =
      switch node.shown.role {
      case .pawn, .knight: 0.052
      case .rook, .bishop: 0.058
      case .queen, .king: 0.062
      }
    node.contact.scale = [width, 1, width]
  }

  private static let knightTurn: Float = 320 * .pi / 180

  private func showMarks(_ next: Set<BoardMark3D>, isFirst: Bool) throws {
    for (mark, entity) in marks where !next.contains(mark) {
      marks[mark] = nil
      fade(entity, to: 0, duration: 0.16)
    }
    for mark in next where marks[mark] == nil {
      let entity = try textures.entity(for: mark)
      marks[mark] = entity
      root.addChild(entity)
      if !isFirst { fade(entity, from: 0, to: 1, duration: 0.16) }
    }
  }

  private func showCoordinates(_ side: Side?) {
    for (other, entity) in coordinates { entity.isEnabled = other == side }
    if let side, coordinates[side] == nil {
      let entity = CoordinateModels.make(models.style, side)
      coordinates[side] = entity
      root.addChild(entity)
    }
  }

  /// Without an opacity to start from, goes on from what it is now.
  private func fade(_ entity: Entity, from: Float? = nil, to: Float, duration: Double) {
    let now = from ?? entity.components[OpacityComponent.self]?.opacity ?? 1
    fades.removeAll { $0.entity === entity }
    entity.components.set(OpacityComponent(opacity: now))
    fades.append((entity, now, to, Timing(duration: duration)))
  }

  // MARK: Time

  func advance(_ time: Double) {
    for node in nodes.values {
      if node.isHeld, let heldTarget {
        node.place += (heldTarget - node.place) * Float(1 - exp(-time * 28))
        if distance(node.place, heldTarget) < 0.0001 { node.place = heldTarget }
      } else if var motion = node.motion {
        motion.timing.elapsed += time
        move(node, motion)
      } else {
        continue
      }
      place(node)
    }
    for i in leaving.indices {
      leaving[i].timing.elapsed += time
      setOpacity(leaving[i].node.root, 1 - leaving[i].timing.progress)
      if leaving[i].timing.isDone { leaving[i].node.root.removeFromParent() }
    }
    leaving.removeAll { $0.timing.isDone }
    for i in fades.indices {
      fades[i].timing.elapsed += time
      let fade = fades[i]
      setOpacity(fade.entity, fade.from + (fade.to - fade.from) * fade.timing.progress)
      if fade.timing.isDone, fade.to == 0 { fade.entity.removeFromParent() }
    }
    fades.removeAll { $0.timing.isDone }
  }

  private func move(_ node: Node, _ motion: Motion) {
    let t = motion.timing.progress
    node.motion = motion.timing.isDone ? nil : motion
    if motion.fades {
      node.place = t < 0.5 ? motion.from : motion.to
      setOpacity(node.root, abs(2 * t - 1))
    } else {
      // Slows down at the end more than it speeds up.
      let along = 1 - pow(1 - t, 2.6) * (1 + 1.6 * t)
      node.place = motion.from + (motion.to - motion.from) * along
      node.place.y += motion.arc * 4 * along * (1 - along)
      // Leans a little into the move, and is upright when it arrives.
      let way = motion.to - motion.from
      if motion.arc > 0, length(way) > 0 {
        let axis = normalize(cross([0, 1, 0], way))
        node.root.orientation = simd_quatf(angle: 0.1 * sin(.pi * t) * (1 - t), axis: axis)
      }
    }
    if node.motion == nil {
      node.root.orientation = .init(angle: 0, axis: [0, 1, 0])
      if node.shown != node.item.piece { dress(node) }
    }
  }

  private func place(_ node: Node) {
    node.root.position = [node.place.x, 0, node.place.z]
    node.body.position.y = node.place.y
    // The dark below a piece goes when it is lifted.
    node.contact.position.y = MarkTextures.contactHeight
    setOpacity(node.contact, max(0, 1 - node.place.y / 0.02))
  }

  private func setOpacity(_ entity: Entity, _ opacity: Float) {
    if opacity >= 1 {
      entity.components.remove(OpacityComponent.self)
    } else {
      entity.components.set(OpacityComponent(opacity: opacity))
    }
  }
}
