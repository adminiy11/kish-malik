import ChessCore
import CoreGraphics
import simd

/// Looks at the board from somewhere around it. Points on the screen go from 0 to
/// 1, from the top left of a square view.
struct BoardCamera: Equatable {
  /// Half the width of the view at a distance of 1, as with a 62 mm lens.
  static let tangent: Float = 18 / 62
  /// How much of the view the board fills.
  static let filled: Float = 0.955
  static let pitches: ClosedRange<Float> = 35 * .pi / 180...85 * .pi / 180
  static let zooms: ClosedRange<Float> = 1...3

  /// From the side of White, to the right.
  var yaw: Float
  /// Above the board.
  var pitch: Float = 56 * .pi / 180
  var zoom: Float = 1
  /// The point of the board to look at when zoomed in.
  var focus = SIMD2<Float>.zero

  /// From the middle of the board to its outer edge.
  let half: Float

  static func home(_ side: Side, _ style: Board3DStyle) -> BoardCamera {
    BoardCamera(yaw: side == .white ? 0 : .pi, half: Board3DSize.half(style))
  }

  // MARK: Where the camera is

  /// To the right, up and backwards, as seen by the camera.
  var axes: simd_float3x3 {
    let back = SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
    let right = SIMD3(cos(yaw), 0, -sin(yaw))
    return simd_float3x3(right, cross(back, right), back)
  }

  var eye: SIMD3<Float> {
    let fit = fit
    let axes = axes
    return SIMD3(focus.x, 0, focus.y)
      + (axes.columns.0 * fit.x + axes.columns.1 * fit.y + axes.columns.2 * fit.z) / zoom
  }

  /// How far to go right, up and back so that the whole board just fits.
  private var fit: SIMD3<Float> {
    let axes = axes
    let inner = 3.5 * Board3DSize.square
    var points: [SIMD3<Float>] = []
    for x: Float in [-1, 1] {
      for z: Float in [-1, 1] {
        points.append(axes.transpose * SIMD3(x * half, Board3DSize.bottom, z * half))
        points.append(axes.transpose * SIMD3(x * half, 0, z * half))
        // The tallest pieces can stand in the corners.
        points.append(axes.transpose * SIMD3(x * inner, 0.075, z * inner))
      }
    }
    var fit = SIMD3<Float>(0, 0, 1)
    for _ in 0..<12 {
      let seen = points.map { SIMD2($0.x - fit.x, $0.y - fit.y) / ((fit.z - $0.z) * Self.tangent) }
      let low = seen.reduce(seen[0], simd_min)
      let high = seen.reduce(seen[0], simd_max)
      let middle = (low + high) / 2 * fit.z * Self.tangent
      fit.x += middle.x
      fit.y += middle.y
      fit.z *= (high - low).max() / 2 / Self.filled
    }
    return fit
  }

  // MARK: Between the board and the screen

  func project(_ point: SIMD3<Float>) -> CGPoint {
    let p = axes.transpose * (point - eye)
    return CGPoint(
      x: CGFloat(p.x / (-p.z * Self.tangent) + 1) / 2,
      y: CGFloat(1 - p.y / (-p.z * Self.tangent)) / 2)
  }

  func ray(_ point: CGPoint) -> (origin: SIMD3<Float>, direction: SIMD3<Float>) {
    let x = Float(point.x * 2 - 1) * Self.tangent
    let y = Float(1 - point.y * 2) * Self.tangent
    return (eye, normalize(axes * SIMD3(x, y, -1)))
  }

  /// The point of the board, or of a plane above it, that is seen at `point`.
  func ground(_ point: CGPoint, height: Float = 0) -> SIMD2<Float>? {
    let ray = ray(point)
    guard ray.direction.y < -0.01 else { return nil }
    let p = ray.origin + ray.direction * ((height - ray.origin.y) / ray.direction.y)
    return SIMD2(p.x, p.z)
  }

  func frame(of square: Square) -> CGRect {
    let c = Board3DSize.center(square)
    let h = Board3DSize.square / 2
    let corners = [(-h, -h), (h, -h), (-h, h), (h, h)].map {
      project(SIMD3(c.x + $0.0, 0, c.y + $0.1))
    }
    let xs = corners.map(\.x)
    let ys = corners.map(\.y)
    return CGRect(
      x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
  }

  /// What a finger at `point` means: the piece it touches, which can stand in
  /// front of other squares, or else the square below it.
  func square(at point: CGPoint, position: Position, targets: SquareSet) -> Square? {
    let ground = ground(point)
    let below = ground.flatMap(Board3DSize.square(at:))
    // The middle of a square where the piece can go is always that square.
    if let below, let ground, targets.contains(below),
      distance(ground, Board3DSize.center(below)) < 0.3 * Board3DSize.square
    {
      return below
    }
    let ray = ray(point)
    let hits = position.pieces.compactMap { square, piece -> (Square, Float)? in
      let c = Board3DSize.center(square)
      let height = Board3DSize.height(piece.role)
      // The nearest that the ray comes to the axis of the piece.
      let flat = SIMD2(ray.direction.x, ray.direction.z)
      let t = dot(c - SIMD2(ray.origin.x, ray.origin.z), flat) / max(dot(flat, flat), 1e-6)
      let p = ray.origin + ray.direction * t
      guard (0...height).contains(p.y) else { return nil }
      // Wide at the foot, and narrower above it.
      let radius = Board3DSize.square * (p.y < height * 0.3 ? 0.4 : 0.26)
      return distance(SIMD2(p.x, p.z), c) < radius ? (square, t) : nil
    }
    return hits.min { $0.1 < $1.1 }?.0 ?? below
  }

  // MARK: Moving

  mutating func orbit(by change: CGSize) {
    yaw -= Float(change.width) * 2.6
    pitch = min(
      max(pitch + Float(change.height) * 1.8, Self.pitches.lowerBound), Self.pitches.upperBound)
  }

  /// Zooms so that what was seen at `from` is then at `to`.
  mutating func zoom(by factor: Float, from: CGPoint, to: CGPoint) {
    let before = ground(from)
    zoom = min(max(zoom * factor, Self.zooms.lowerBound), Self.zooms.upperBound)
    if let before, let after = ground(to) { focus += before - after }
    let limit = half * (1 - 1 / zoom)
    focus = simd_clamp(focus, SIMD2(repeating: -limit), SIMD2(repeating: limit))
  }

  /// Part of the way to `other`, the short way round.
  func moved(to other: BoardCamera, _ t: Float) -> BoardCamera {
    var next = other
    next.yaw = yaw + remainder(other.yaw - yaw, 2 * .pi) * t
    next.pitch = pitch + (other.pitch - pitch) * t
    next.zoom = zoom + (other.zoom - zoom) * t
    next.focus = focus + (other.focus - focus) * t
    return next
  }
}

extension BoardCamera {
  /// From the space of the camera to that of the board.
  var matrix: simd_float4x4 {
    let axes = axes
    return simd_float4x4(
      SIMD4(axes.columns.0, 0), SIMD4(axes.columns.1, 0), SIMD4(axes.columns.2, 0), SIMD4(eye, 1))
  }
}
