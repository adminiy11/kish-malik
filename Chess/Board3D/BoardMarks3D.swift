import ChessCore
import CoreText
import RealityKit
import SwiftUI

/// Something drawn on the squares of a 3D board, as BoardMarks does on a flat one.
enum BoardMark3D: Hashable {
  case last(Square)
  case highlight(BoardContent.Highlight)
  case selected(Square)
  case check(Square)
  case target(Square, isCapture: Bool)
  case hovered(Square)
  case arrow(BoardContent.Arrow)
}

/// Makes the marks, from the same shapes and colours as those of the flat board.
final class MarkTextures {
  /// Above the marks, which lie just above the board.
  static let contactHeight: Float = 0.0006

  private let group = ModelSortGroup(depthPass: nil)
  private let square = MeshResource.generatePlane(width: 1, depth: 1)
  private let dot: TextureResource
  private let ring: TextureResource
  private let glow: TextureResource
  private let hover: TextureResource
  private let contactTexture: TextureResource

  init() throws {
    dot = try Self.draw(Circle().fill(Color.legalMove).frame(width: 60, height: 60))
    ring = try Self.draw(
      Circle().strokeBorder(Color.legalMove, lineWidth: 18).frame(width: 192, height: 192))
    glow = try Self.draw(CheckGlow())
    hover = try Self.draw(
      Rectangle().fill(.white.opacity(0.28)).strokeBorder(.white.opacity(0.9), lineWidth: 12))
    contactTexture = try Self.draw(
      EllipticalGradient(
        stops: [
          .init(color: .black, location: 0), .init(color: .black, location: 0.55),
          .init(color: .black.opacity(0.45), location: 0.72), .init(color: .clear, location: 1),
        ], endRadiusFraction: 0.5))
  }

  private static func draw(_ view: some View) throws -> TextureResource {
    let renderer = ImageRenderer(content: view.frame(width: 200, height: 200))
    renderer.scale = 1.28
    guard let image = renderer.cgImage else { throw CocoaError(.featureUnsupported) }
    return try mask(image)
  }

  /// How much of a picture is seen, as RealityKit wants it: in grey.
  static func mask(_ image: CGImage) throws -> TextureResource {
    let size = image.width * image.height
    var opacity = [UInt8](repeating: 0, count: size)
    opacity.withUnsafeMutableBytes {
      CGContext(
        data: $0.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
      )?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }
    guard let data = CGDataProvider(data: Data(opacity) as CFData),
      let grey = CGImage(
        width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 8,
        bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
        provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else { throw CocoaError(.featureUnsupported) }
    return try TextureResource(image: grey, options: .init(semantic: .raw))
  }

  /// Darkens what is below it.
  static func dark(_ mask: TextureResource, opacity: Float) -> any RealityKit.Material {
    paint(.black.opacity(Double(opacity)), mask)
  }

  private func plane(_ material: any RealityKit.Material, order: Int32) -> ModelEntity {
    let plane = ModelEntity(mesh: square, materials: [material])
    plane.components.set(ModelSortGroupComponent(group: group, order: order))
    return plane
  }

  func contact() -> Entity { plane(Self.dark(contactTexture, opacity: 1), order: 10) }

  func entity(for mark: BoardMark3D) throws -> Entity {
    let (square, scale, material, order): (Square, Float, any RealityKit.Material, Int32) =
      switch mark {
      case .last(let square): (square, 1, Self.paint(.lastMove, strength: 1.1), 0)
      case .highlight(let mark): (mark.square, 1, Self.paint(mark.color, light: 4.2), 0)
      case .selected(let square): (square, 1, Self.paint(.selectedSquare, strength: 1.25), 1)
      case .check(let square):
        // Wider than on the flat board, since the king stands in front of it.
        (square, 1.9, Self.paint(Color(red: 1, green: 0.07, blue: 0.05), glow, strength: 1.4), 2)
      case .target(let square, let isCapture):
        (square, 1, Self.paint(.black, isCapture ? ring : dot, strength: 1.6), 3)
      case .hovered(let square): (square, 1, Self.paint(.white, hover), 4)
      case .arrow(let arrow): (arrow.move.from, 1, Self.paint(arrow.color, light: 2.2), 5)
      }
    if case .arrow(let arrow) = mark { return try self.arrow(arrow, material, order: order) }
    return tile(square, scale, material, order: order)
  }

  private func tile(
    _ square: Square, _ scale: Float, _ material: any RealityKit.Material, order: Int32
  ) -> Entity {
    let entity = plane(material, order: order)
    let center = Board3DSize.center(square)
    entity.position = [center.x, 0.0002 + Float(order) * 0.00005, center.y]
    entity.scale = SIMD3(scale, 1, scale) * SIMD3(Board3DSize.square, 1, Board3DSize.square)
    return entity
  }

  /// Shines by itself, so that the colours stay what they are on the flat board
  /// after the picture has been exposed. With a mask, that alone says how much is
  /// seen.
  private static func paint(
    _ color: Color, _ mask: TextureResource? = nil, strength: Float = 1,
    light: Float = 4.8
  ) -> PhysicallyBasedMaterial {
    let color = UIColor(color)
    var opacity: CGFloat = 1
    color.getRed(nil, green: nil, blue: nil, alpha: &opacity)
    var material = PhysicallyBasedMaterial()
    material.baseColor.tint = .black
    material.specular = 0.0
    material.roughness = 1.0
    material.emissiveColor = .init(color: color.withAlphaComponent(1))
    material.emissiveIntensity = light
    material.blending = .transparent(
      opacity: .init(scale: Float(opacity) * strength, texture: mask.map { .init($0) }))
    return material
  }

  private func arrow(
    _ arrow: BoardContent.Arrow, _ material: any RealityKit.Material, order: Int32
  ) throws -> Entity {
    let from = Board3DSize.center(arrow.move.from)
    let to = Board3DSize.center(arrow.move.to)
    // Drawn upright, a thousand times bigger, and then laid down.
    let path = ArrowShape(
      from: CGPoint(x: CGFloat(from.x) * 1000, y: CGFloat(-from.y) * 1000),
      to: CGPoint(x: CGFloat(to.x) * 1000, y: CGFloat(-to.y) * 1000),
      step: CGFloat(Board3DSize.square) * 1000
    ).path(in: .zero)
    var options = MeshResource.ShapeExtrusionOptions()
    options.extrusionMethod = .linear(depth: 0.1)
    let model = ModelEntity(mesh: try MeshResource(extruding: path, extrusionOptions: options))
    model.model?.materials = [material]
    model.components.set(ModelSortGroupComponent(group: group, order: order))
    model.scale = SIMD3(repeating: 0.001)
    model.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
    model.position.y = 0.0006
    let entity = Entity()
    entity.addChild(model)
    // Pieces can hide a short arrow, but not all of the squares that it joins.
    for square in [arrow.move.from, arrow.move.to] {
      entity.addChild(tile(square, 1, Self.paint(arrow.color, strength: 0.9, light: 2.2), order: 3))
    }
    return entity
  }
}

/// The names of files and ranks, which turn with the board.
enum CoordinateModels {
  static func make(_ style: Board3DStyle, _ side: Side) -> Entity {
    let root = Entity()
    if side == .black { root.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0]) }
    let isOnFrame = style == .walnut
    let font =
      UIFont(name: AppFont.name, size: isOnFrame ? 0.0155 : 0.0095) ?? .systemFont(ofSize: 0.0155)
    let bold = UIFont(
      descriptor: font.fontDescriptor.addingAttributes([
        .traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold]
      ]), size: 0)
    var brass = PhysicallyBasedMaterial()
    brass.baseColor.tint = UIColor(red: 0.93, green: 0.74, blue: 0.38, alpha: 1)
    brass.metallic = 0.5
    brass.roughness = 0.35
    func ink(_ color: UIColor) -> PhysicallyBasedMaterial {
      var ink = PhysicallyBasedMaterial()
      ink.baseColor.tint = color
      ink.roughness = 0.5
      return ink
    }
    let onLight = ink(UIColor(red: 0.29, green: 0.11, blue: 0.07, alpha: 1))
    let onDark = ink(UIColor(red: 0.95, green: 0.87, blue: 0.70, alpha: 1))

    func add(_ text: String, x: Float, z: Float, _ material: PhysicallyBasedMaterial) {
      let mesh = MeshResource.generateText(text, extrusionDepth: 0.0002, font: bold)
      let model = ModelEntity(mesh: mesh, materials: [material])
      let middle = mesh.bounds.center
      model.position = [-middle.x, -middle.y, 0]
      let letter = Entity()
      letter.addChild(model)
      letter.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
      letter.position = [x, isOnFrame ? 0.0026 : 0.0002, z]
      root.addChild(letter)
    }
    let step = Board3DSize.square
    for i in 0..<8 {
      let along = (Float(i) - 3.5) * step
      let file = Square(file: side == .white ? i : 7 - i, rank: 0).fileName
      let rank = "\(side == .white ? 8 - i : i + 1)"
      if isOnFrame {
        add(file, x: along, z: 4.37 * step, brass)
        add(rank, x: -4.37 * step, z: along, brass)
      } else {
        // In the corners of the squares, since the frame is full.
        add(file, x: along - 0.41 * step, z: 3.89 * step, i % 2 == 0 ? onDark : onLight)
        add(rank, x: 3.89 * step, z: along - 0.38 * step, i % 2 == 0 ? onDark : onLight)
      }
    }
    return root
  }
}
