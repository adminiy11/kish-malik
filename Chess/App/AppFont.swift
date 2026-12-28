import SwiftUI

/// Thmanyah: the serif for headings, the sans for the rest. Text follows the size that
/// the user has chosen.
///
/// The files of Thmanyah are not in the repository, since their licence forbids it.
/// Without them, all text is in Alexandria.
enum AppFont {
  /// For the clock, whose digits need equal widths, and the marks of the board.
  static let name = "Alexandria"

  private static let heading = "thmanyahserifdisplay-Bold"
  private static let text = "Thmanyahsans12-Medium"
  /// The names of the files, which `Tools/fonts` has encoded.
  static let files = ["Thmanyah-Serif-Display-Bold", "Thmanyah-Sans-Medium"]

  /// The first use of it makes the fonts known to the app.
  static let hasThmanyah: Bool = {
    for data in files.compactMap(unpacked) {
      guard let font = CGDataProvider(data: data as CFData).flatMap(CGFont.init) else { continue }
      // Deprecated, but its successor refuses fonts that are only in memory.
      CTFontManagerRegisterGraphicsFont(font, nil)
    }
    return [heading, text].allSatisfy { UIFont(name: $0, size: 17) != nil }
  }()

  /// The font as it was before `Tools/fonts/pack_fonts.py`, or nil if it is missing.
  nonisolated static func unpacked(_ file: String) -> Data? {
    guard let url = Bundle.main.url(forResource: file, withExtension: "packed"),
      var data = try? Data(contentsOf: url)
    else { return nil }
    var state = UInt64(data.count)
    var key: UInt64 = 0
    for index in data.indices {
      if index % 8 == 0 {
        // SplitMix64
        state &+= 0x9E37_79B9_7F4A_7C15
        key = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
        key = (key ^ (key >> 27)) &* 0x94D0_49BB_1331_11EB
        key ^= key >> 31
      }
      data[index] ^= UInt8(truncatingIfNeeded: key >> (UInt64(index % 8) * 8))
    }
    return data
  }

  /// Nothing if Thmanyah is missing.
  static func thmanyah(_ size: CGFloat, isHeading: Bool) -> (name: String, size: CGFloat)? {
    guard hasThmanyah else { return nil }
    // The serif looks smaller than other fonts of its size.
    return isHeading ? (heading, size + (size < 20 ? 1 : 2)) : (text, size)
  }

  static func size(_ style: Font.TextStyle) -> CGFloat {
    switch style {
    case .largeTitle: 32
    case .title: 28
    case .title2: 22
    case .title3: 20
    case .callout: 16
    case .subheadline: 15
    case .footnote: 13
    case .caption: 12
    case .caption2: 11
    default: 17
    }
  }

  /// Titles of screens are drawn by UIKit.
  static func applyToBars() {
    func font(_ size: CGFloat, _ weight: CGFloat, _ style: UIFont.TextStyle, max: CGFloat) -> UIFont
    {
      let metrics = UIFontMetrics(forTextStyle: style)
      if let thmanyah = thmanyah(size, isHeading: true),
        let font = UIFont(name: thmanyah.name, size: thmanyah.size)
      {
        return metrics.scaledFont(for: font, maximumPointSize: max)
      }
      let axis = 0x7767_6874  // "wght"
      let variations = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
      let descriptor = UIFontDescriptor(fontAttributes: [.name: name, variations: [axis: weight]])
      return metrics.scaledFont(
        for: UIFont(descriptor: descriptor, size: size), maximumPointSize: max)
    }
    // The large title starts where the cards do, clear of the gold frame.
    let indent = NSMutableParagraphStyle()
    indent.firstLineHeadIndent = 10
    let bar = UINavigationBar.appearance()
    bar.titleTextAttributes = [
      .font: font(17, 600, .headline, max: 23), .foregroundColor: UIColor(resource: .ink),
    ]
    bar.largeTitleTextAttributes = [
      .font: font(32, 700, .largeTitle, max: 48), .foregroundColor: UIColor(resource: .ink),
      .paragraphStyle: indent,
    ]
  }
}

extension Font {
  /// Titles and all text in semibold or bold are headings.
  static func app(_ style: TextStyle, _ weight: Weight = .regular) -> Font {
    let isTitle = [.largeTitle, .title, .title2, .title3].contains(style)
    return app(style, weight, isHeading: isTitle || weight == .semibold || weight == .bold)
  }

  /// For names and moves, which are no headings even where they stand out.
  static func appText(_ style: TextStyle, _ weight: Weight) -> Font {
    app(style, weight, isHeading: false)
  }

  /// With digits of equal widths, so that the time doesn't shift as it runs.
  static let clock = alexandria(.body, .bold).monospacedDigit()

  private static func app(_ style: TextStyle, _ weight: Weight, isHeading: Bool) -> Font {
    guard let font = AppFont.thmanyah(AppFont.size(style), isHeading: isHeading) else {
      return alexandria(style, weight)
    }
    return .custom(font.name, size: font.size, relativeTo: style)
  }

  private static func alexandria(_ style: TextStyle, _ weight: Weight) -> Font {
    .custom(AppFont.name, size: AppFont.size(style), relativeTo: style).weight(weight)
  }
}
