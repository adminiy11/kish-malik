import CoreGraphics
import Testing

@testable import Chess

struct GameLayoutTests {
  @Test func theStatusIsInTheBarOnSmallPhonesOnly() {
    #expect(GameLayoutSize.statusInBar(width: 375, height: 667) == 235)
    #expect(GameLayoutSize.statusInBar(width: 320, height: 568) == 180)
    #expect(GameLayoutSize.statusInBar(width: 667, height: 375) == nil)
    #expect(GameLayoutSize.statusInBar(width: 375, height: 812) == nil)
    #expect(GameLayoutSize.statusInBar(width: 402, height: 874) == nil)
    #expect(GameLayoutSize.statusInBar(width: 744, height: 1133) == nil)
  }
}
