import Testing
import UIKit

@testable import Chess

struct FontTests {
  @Test func alexandriaIsThere() {
    #expect(UIFont(name: AppFont.name, size: 17) != nil)
  }

  /// Files that are in the app must also load. They may be missing, see the README.
  @Test func thmanyahLoadsIfItIsThere() {
    let fonts = AppFont.files.compactMap(AppFont.unpacked)
    #expect(AppFont.hasThmanyah == (fonts.count == AppFont.files.count))
    #expect(fonts.allSatisfy { $0.starts(with: Data("wOF2".utf8)) })
  }

  /// Their licence doesn't allow passing on the files.
  @Test func thmanyahIsNotThereAsAFile() {
    #expect(Bundle.main.urls(forResourcesWithExtension: "woff2", subdirectory: nil) ?? [] == [])
  }

  @Test func headingsAreALittleLarger() throws {
    guard AppFont.hasThmanyah else { return }
    let title = try #require(AppFont.thmanyah(22, isHeading: true))
    let button = try #require(AppFont.thmanyah(17, isHeading: true))
    let text = try #require(AppFont.thmanyah(17, isHeading: false))
    #expect(title.size == 24)
    #expect(button.size == 18)
    #expect(text.size == 17)
    #expect(title.name == button.name)
    #expect(title.name != text.name)
  }
}
