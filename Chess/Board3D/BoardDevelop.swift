import Metal
import QuartzCore

/// Turns the light of the scene into a picture, as film would: with AgX, which the
/// designs were made with, and with a clear background.
final class BoardDevelop {
  private let queue: any MTLCommandQueue
  private let pipeline: any MTLRenderPipelineState

  init(_ device: any MTLDevice) async throws {
    guard let queue = device.makeCommandQueue() else { throw CocoaError(.featureUnsupported) }
    self.queue = queue
    // From source, so that building the app takes no other tools than Xcode.
    let library = try await device.makeLibrary(source: Self.source, options: nil)
    let descriptor = MTLRenderPipelineDescriptor()
    descriptor.vertexFunction = library.makeFunction(name: "wholeView")
    descriptor.fragmentFunction = library.makeFunction(name: "develop")
    descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
    pipeline = try await device.makeRenderPipelineState(descriptor: descriptor)
  }

  /// Draws `light` when `event` reaches `value`, and then sets it to `value + 1`.
  func draw(
    _ light: any MTLTexture, to drawable: any CAMetalDrawable, reachesSides: Bool,
    event: any MTLEvent, value: UInt64
  ) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = drawable.texture
    pass.colorAttachments[0].loadAction = .dontCare
    pass.colorAttachments[0].storeAction = .store
    guard let buffer = queue.makeCommandBuffer() else { return }
    buffer.encodeWaitForEvent(event, value: value)
    if let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) {
      encoder.setRenderPipelineState(pipeline)
      var reachesSides = reachesSides
      encoder.setFragmentBytes(&reachesSides, length: MemoryLayout<Bool>.size, index: 0)
      encoder.setFragmentTexture(light, index: 0)
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
      encoder.endEncoding()
    }
    buffer.encodeSignalEvent(event, value: value + 1)
    buffer.present(drawable)
    buffer.commit()
  }

  /// The curve is the approximation of AgX by Benjamin Wrensch (MIT).
  private static let source = """
    #include <metal_stdlib>
    using namespace metal;

    vertex float4 wholeView(uint i [[vertex_id]]) {
      return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1);
    }

    static float3 agx(float3 c) {
      const float3x3 inset = float3x3(
        0.842479062253094, 0.0423282422610123, 0.0423756549057051,
        0.0784335999999992, 0.878468636469772, 0.0784336,
        0.0792237451477643, 0.0791661274605434, 0.879142973793104);
      const float3x3 outset = float3x3(
        1.19687900512017, -0.0528968517574562, -0.0529716355144438,
        -0.0980208811401368, 1.15190312990417, -0.0980434501171241,
        -0.0990297440797205, -0.0989611768448433, 1.15107367264116);
      const float low = -12.47393, high = 4.026069;
      c = saturate((log2(max(inset * c, 1e-10)) - low) / (high - low));
      float3 c2 = c * c, c4 = c2 * c2;
      c = 15.5 * c4 * c2 - 40.14 * c4 * c + 31.96 * c4 - 6.868 * c2 * c + 0.4298 * c2
        + 0.1191 * c - 0.00232;
      // The look: more contrast, and a little more colour.
      c = pow(max(c, 0.0), 1.5);
      float grey = dot(c, float3(0.2126, 0.7152, 0.0722));
      c = grey + 1.06 * (c - grey);
      return saturate(outset * c);
    }

    fragment float4 develop(float4 at [[position]], texture2d<float> light [[texture(0)]],
                            constant bool &reachesSides [[buffer(0)]]) {
      float4 c = light.read(uint2(at.xy));
      float opacity = saturate(c.a);
      // The board fades out at the edges of the view when it is bigger than that,
      // but not at the sides of the screen.
      float2 size = float2(light.get_width(), light.get_height());
      float2 edge = min(at.xy, size - at.xy) / size.x;
      if (reachesSides) { edge.x = 1; }
      // Exposed for the lamp and the room, and a little warm.
      float3 color = agx(c.rgb / max(opacity, 1e-4) * float3(0.785, 0.72, 0.616));
      opacity *= smoothstep(0.0, 0.012, min(edge.x, edge.y));
      return float4(color * opacity, opacity);
    }
    """
}
