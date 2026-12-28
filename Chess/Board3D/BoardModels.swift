import ChessCore
import ImageIO
import RealityKit
import SwiftUI

/// The models of a style, with its light. They are read once, away from the main
/// thread, and copied for each board.
final class BoardModels {
  let style: Board3DStyle
  let board: Entity
  let pieces: [Piece: Entity]
  let light: EnvironmentResource
  let shadow: TextureResource

  private static var cache: (style: Board3DStyle, task: Task<BoardModels, any Error>)?

  /// Only the last style is kept.
  static func load(_ style: Board3DStyle) async throws -> BoardModels {
    if let cache, cache.style == style { return try await cache.task.value }
    let task = Task { try await BoardModels(style) }
    cache = (style, task)
    do {
      return try await task.value
    } catch {
      if cache?.style == style { cache = nil }
      throw error
    }
  }

  private init(_ style: Board3DStyle) async throws {
    self.style = style
    func file(_ name: String, _ type: String) throws -> URL {
      guard let url = Bundle.main.url(forResource: style.rawValue + name, withExtension: type)
      else { throw CocoaError(.fileNoSuchFile) }
      return url
    }
    async let models = Entity(contentsOf: file("", "usdz"))
    async let picture = Self.readPicture(file("-light", "hdr"))
    async let shadowPicture = Self.readPicture(file("-shadow", "png"))
    light = try await EnvironmentResource(equirectangular: picture, withName: style.rawValue)
    shadow = try await MarkTextures.mask(shadowPicture)

    let root = try await models
    guard let board = root.findEntity(named: "board") else {
      throw CocoaError(.fileReadCorruptFile)
    }
    self.board = board
    var pieces: [Piece: Entity] = [:]
    for side in Side.allCases {
      for role in Role.allCases {
        guard let model = root.findEntity(named: "\(side.rawValue)_\(role.rawValue)") else {
          throw CocoaError(.fileReadCorruptFile)
        }
        // Warmer than the light squares, to stand out from them.
        if side == .white { Self.tint(model, UIColor(red: 1, green: 0.92, blue: 0.8, alpha: 1)) }
        pieces[Piece(side, role)] = model
      }
    }
    self.pieces = pieces
    for entity in [board] + pieces.values {
      // The file turns all of them to make y point up.
      let place = entity.transformMatrix(relativeTo: nil)
      entity.removeFromParent()
      entity.transform = Transform(matrix: place)
    }
  }

  /// Tints the wood of a piece, but not its ring.
  private static func tint(_ entity: Entity, _ color: UIColor) {
    if var model = entity.components[ModelComponent.self] {
      model.materials = model.materials.map {
        guard var material = $0 as? PhysicallyBasedMaterial, material.baseColor.texture != nil
        else { return $0 }
        material.baseColor.tint = color
        return material
      }
      entity.components.set(model)
    }
    for child in entity.children { tint(child, color) }
  }

  @concurrent private static func readPicture(_ url: URL) async throws -> CGImage {
    let options = [kCGImageSourceShouldAllowFloat: true] as CFDictionary
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, options)
    else { throw CocoaError(.fileReadCorruptFile) }
    return image
  }
}
