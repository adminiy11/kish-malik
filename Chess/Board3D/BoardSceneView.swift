import ChessCore
import RealityKit
import SwiftUI
import os

/// Draws a 3D board, and tells what a finger does on it. It draws only while
/// something moves.
final class BoardSceneView: UIView {
  /// The touch of a piece or a square. Everything else moves the camera.
  enum Touch {
    case pickUp(Square, CGPoint)
    case drag(CGPoint)
    case drop(CGPoint)
    case cancel
    case tap(Square)
  }

  override class var layerClass: AnyClass { CAMetalLayer.self }
  private var metalLayer: CAMetalLayer { layer as! CAMetalLayer }

  private static let log = Logger(subsystem: "Chess", category: "board3D")

  private let renderer: RealityRenderer
  private let develop: BoardDevelop
  private let device: any MTLDevice
  private let event: any MTLEvent
  private var eventValue: UInt64 = 0
  private var light: (any MTLTexture)?
  private let scene: BoardScene
  private let eye = Entity()
  private let style: Board3DStyle

  private(set) var camera: BoardCamera
  private var side: Side
  private var swing: (from: BoardCamera, to: BoardCamera, elapsed: Double)?
  /// How far the board has turned below the light, which comes from behind it for
  /// both players, and the same at both ends of a swing.
  private var turn: Float
  private var turns: (from: Float, to: Float)
  /// How fast the board still turns after a drag.
  private var spin = CGSize.zero

  private var link: CADisplayLink?
  private var lastTime: CFTimeInterval = 0
  /// Pictures still to draw, although nothing moves.
  private var framesLeft = 0
  private var state: BoardSceneState?

  var reducesMotion = false { didSet { scene.reducesMotion = reducesMotion } }
  /// The square that a finger touches, if it holds a piece that can be moved.
  var movable: ((CGPoint) -> Square?)?
  var tapped: ((CGPoint) -> Square?)?
  var onTouch: ((Touch) -> Void)?
  /// Called when the camera has come to rest.
  var onCamera: ((BoardCamera) -> Void)?

  init(_ models: BoardModels, side: Side) async throws {
    guard let device = MTLCreateSystemDefaultDevice(), let event = device.makeEvent() else {
      throw CocoaError(.featureUnsupported)
    }
    self.device = device
    self.event = event
    style = models.style
    self.side = side
    camera = .home(side, models.style)
    turn = side == .white ? 0 : -.pi
    turns = (turn, turn)
    develop = try await BoardDevelop(device)
    scene = try BoardScene(models)
    renderer = try RealityRenderer()
    super.init(frame: .zero)

    renderer.cameraSettings.colorBackground = .color(CGColor(gray: 0, alpha: 0))
    renderer.cameraSettings.antialiasing = .multisample4X
    renderer.cameraSettings.isToneMappingEnabled = false
    renderer.lighting.resource = models.light
    renderer.lighting.intensityExponent = 0
    eye.components.set(
      PerspectiveCameraComponent(
        near: 0.05, far: 10, fieldOfViewInDegrees: 2 * atan(BoardCamera.tangent) * 180 / .pi))
    renderer.entities.append(contentsOf: [scene.root, scene.lamp, eye])
    renderer.activeCamera = eye

    metalLayer.device = device
    metalLayer.pixelFormat = .bgra8Unorm
    metalLayer.isOpaque = false
    isOpaque = false
    backgroundColor = .clear
    isMultipleTouchEnabled = true
    addGestureRecognizer(BoardRecognizer(view: self))
    NotificationCenter.default.addObserver(
      self, selector: #selector(redraw), name: UIApplication.didBecomeActiveNotification,
      object: nil)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  // MARK: What to show

  func show(_ next: BoardSceneState, side nextSide: Side) {
    if next != state {
      state = next
      do {
        try scene.show(next)
      } catch {
        Self.log.error("Cannot show the board: \(error)")
      }
      draw()
    }
    if nextSide != side {
      side = nextSide
      let home = BoardCamera.home(side, style)
      // Against the camera, so that only the board seems to move.
      let way = remainder(home.yaw - camera.yaw, 2 * .pi)
      moveCamera(to: home, turning: way > 0 ? -.pi : .pi)
    }
  }

  func resetCamera() { moveCamera(to: .home(side, style)) }

  private func moveCamera(to next: BoardCamera, turning change: Float = 0) {
    turns = (turn, turns.to + change)
    spin = .zero
    if camera == next { return }
    if reducesMotion {
      let picture = snapshotView(afterScreenUpdates: false)
      camera = next
      turn = turns.to
      onCamera?(camera)
      if let picture {
        addSubview(picture)
        UIView.animate(withDuration: 0.2) {
          picture.alpha = 0
        } completion: { _ in
          picture.removeFromSuperview()
        }
      }
    } else {
      swing = (camera, next, 0)
    }
    draw()
  }

  // MARK: Drawing

  override func layoutSubviews() {
    super.layoutSubviews()
    let scale = traitCollection.displayScale
    let size = CGSize(
      width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
    guard size.width > 0, size.height > 0 else { return }
    metalLayer.contentsScale = scale
    if light?.width == Int(size.width), light?.height == Int(size.height) { return }
    metalLayer.drawableSize = size
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .rgba16Float, width: Int(size.width), height: Int(size.height), mipmapped: false)
    descriptor.usage = [.renderTarget, .shaderRead]
    descriptor.storageMode = .private
    light = device.makeTexture(descriptor: descriptor)
    draw()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    link?.invalidate()
    link = nil
    guard window != nil else { return }
    let link = CADisplayLink(target: Weak(self), selector: #selector(Weak.tick))
    link.add(to: .main, forMode: .common)
    self.link = link
    draw()
  }

  /// The link keeps its target, which must not keep the view.
  private final class Weak: NSObject {
    private weak var view: BoardSceneView?
    init(_ view: BoardSceneView) { self.view = view }
    @objc func tick(_ link: CADisplayLink) { view?.tick(link) }
  }

  @objc private func redraw() { draw() }

  /// A few pictures, since what was just added is not always in the first.
  private func draw() {
    framesLeft = 3
    if link?.isPaused == true {
      lastTime = 0
      link?.isPaused = false
    }
  }

  private func tick(_ link: CADisplayLink) {
    if UIApplication.shared.applicationState == .background {
      link.isPaused = true
      return
    }
    let time = lastTime == 0 ? 0 : min(link.targetTimestamp - lastTime, 0.05)
    lastTime = link.targetTimestamp

    let wasMoving = swing != nil || spin != .zero
    advanceCamera(time)
    scene.advance(time)
    let isMoving = swing != nil || spin != .zero || scene.isMoving
    if wasMoving, swing == nil, spin == .zero { onCamera?(camera) }
    render(time)
    if isMoving { framesLeft = 2 } else { framesLeft -= 1 }
    if framesLeft <= 0 {
      link.isPaused = true
      lastTime = 0
    }
  }

  private func advanceCamera(_ time: Double) {
    if var swing {
      swing.elapsed += time
      let t = Float(min(swing.elapsed / 0.75, 1))
      let along = t * t * (3 - 2 * t)
      camera = swing.from.moved(to: swing.to, along)
      turn = turns.from + (turns.to - turns.from) * along
      self.swing = t < 1 ? swing : nil
    } else if spin != .zero {
      camera.orbit(by: CGSize(width: spin.width * time, height: spin.height * time))
      let slower = exp(-time * 6)
      spin = CGSize(width: spin.width * slower, height: spin.height * slower)
      if hypot(spin.width, spin.height) < 0.01 { spin = .zero }
    }
  }

  private func render(_ time: Double) {
    guard let light, let drawable = metalLayer.nextDrawable() else { return }
    scene.turn(turn)
    eye.transform = Transform(matrix: scene.root.transform.matrix * camera.matrix)
    do {
      let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: light))
      try renderer.updateAndRender(
        deltaTime: time, cameraOutput: output,
        // The picture before this one has to be done with the texture.
        actionsBeforeRender: [.wait(for: event, value: eventValue)],
        actionsAfterRender: [.signal(event, value: eventValue + 1)])
      develop.draw(
        light, to: drawable, reachesSides: bounds.width > (window?.bounds.width ?? 0) - 2,
        event: event, value: eventValue + 1)
      eventValue += 2
    } catch {
      Self.log.error("Cannot draw the board: \(error)")
    }
  }

  // MARK: Touches

  fileprivate enum Gesture {
    case none
    /// A finger on a piece that can move.
    case piece
    /// A finger that may still become a tap.
    case pending(CGPoint)
    case orbit(CGPoint, time: TimeInterval)
    case pinch
  }

  private var gesture = Gesture.none
  private var lastTap: (time: TimeInterval, point: CGPoint)?

  /// From 0 to 1 over the view.
  private func unit(_ point: CGPoint) -> CGPoint {
    CGPoint(x: point.x / max(bounds.width, 1), y: point.y / max(bounds.height, 1))
  }

  fileprivate func touchBegan(_ point: CGPoint) {
    if swing != nil {
      swing = nil
      turn = turns.to
    }
    spin = .zero
    if let square = movable?(unit(point)) {
      gesture = .piece
      onTouch?(.pickUp(square, point))
    } else {
      gesture = .pending(point)
    }
  }

  fileprivate func touchMoved(_ point: CGPoint, time: TimeInterval) {
    switch gesture {
    case .piece: onTouch?(.drag(point))
    case .pending(let start) where hypot(point.x - start.x, point.y - start.y) > 8:
      gesture = .orbit(point, time: time)
    case .orbit(let last, let lastTime):
      let change = CGSize(
        width: (point.x - last.x) / bounds.width, height: (point.y - last.y) / bounds.height)
      camera.orbit(by: change)
      let seconds = max(time - lastTime, 0.004)
      spin = CGSize(width: change.width / seconds, height: change.height / seconds)
      gesture = .orbit(point, time: time)
      framesLeft = 0
      draw()
      // The spin starts when the finger lets go.
      held = spin
      spin = .zero
    case .none, .pending, .pinch: break
    }
  }

  /// How fast the finger turns the board.
  private var held = CGSize.zero

  fileprivate func touchEnded(_ point: CGPoint, time: TimeInterval) {
    switch gesture {
    case .piece: onTouch?(.drop(point))
    case .pending:
      if let lastTap, time - lastTap.time < 0.32,
        hypot(point.x - lastTap.point.x, point.y - lastTap.point.y) < 40
      {
        self.lastTap = nil
        resetCamera()
      } else {
        lastTap = (time, point)
        if let square = tapped?(unit(point)) { onTouch?(.tap(square)) }
      }
    case .orbit(_, let last):
      if !reducesMotion, time - last < 0.05 {
        spin = CGSize(
          width: min(max(held.width, -2), 2), height: min(max(held.height, -2), 2))
        draw()
      }
      if spin == .zero { onCamera?(camera) }
    case .none, .pinch: break
    }
    gesture = .none
  }

  fileprivate func touchCancelled() {
    if case .piece = gesture { onTouch?(.cancel) }
    gesture = .none
    onCamera?(camera)
  }

  fileprivate func pinchBegan() {
    if case .piece = gesture { onTouch?(.cancel) }
    gesture = .pinch
  }

  fileprivate func pinched(by factor: CGFloat, from: CGPoint, to: CGPoint) {
    camera.zoom(by: Float(factor), from: unit(from), to: unit(to))
    draw()
  }

  /// A square in the points of this view.
  func point(_ unit: CGPoint) -> CGPoint {
    CGPoint(x: unit.x * bounds.width, y: unit.y * bounds.height)
  }
}

/// Claims a touch at once, as TouchSurface does, and follows one or two fingers.
private final class BoardRecognizer: UIGestureRecognizer {
  private weak var board: BoardSceneView?
  private var fingers: [UITouch] = []
  private var isPinching = false

  init(view: BoardSceneView) {
    board = view
    super.init(target: nil, action: nil)
  }

  private func point(_ touch: UITouch) -> CGPoint { touch.location(in: board) }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    for touch in touches {
      if fingers.count == 2 {
        ignore(touch, for: event)
        continue
      }
      fingers.append(touch)
      if fingers.count == 1 { board?.touchBegan(point(touch)) }
    }
    if fingers.count == 2, !isPinching {
      isPinching = true
      board?.pinchBegan()
    }
    if state == .possible { state = .began }
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    state = .changed
    if isPinching {
      guard fingers.count == 2 else { return }
      let now = fingers.map(point)
      let before = fingers.map { $0.previousLocation(in: board) }
      func middle(_ p: [CGPoint]) -> CGPoint {
        CGPoint(x: (p[0].x + p[1].x) / 2, y: (p[0].y + p[1].y) / 2)
      }
      func width(_ p: [CGPoint]) -> CGFloat { max(hypot(p[0].x - p[1].x, p[0].y - p[1].y), 10) }
      board?.pinched(by: width(now) / width(before), from: middle(before), to: middle(now))
    } else if let finger = fingers.first {
      board?.touchMoved(point(finger), time: finger.timestamp)
    }
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
    fingers.removeAll(where: touches.contains)
    guard fingers.isEmpty else { return }
    if isPinching {
      board?.touchCancelled()
    } else if let touch = touches.first {
      board?.touchEnded(point(touch), time: touch.timestamp)
    }
    state = .ended
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
    board?.touchCancelled()
    state = .cancelled
  }

  override func reset() {
    fingers = []
    isPinching = false
  }
}
