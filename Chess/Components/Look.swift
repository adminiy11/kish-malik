import SwiftUI

/// The squares behind every screen, as on a chessboard.
private struct ChessboardBackground: View {
  /// Six squares over the width of a phone, and about as big on wider screens.
  static func columns(_ width: CGFloat) -> Int { max(6, Int((width / 78).rounded())) }

  var body: some View {
    Canvas { context, size in
      let columns = Self.columns(size.width)
      let side = size.width / CGFloat(columns)
      var light = Path()
      for row in 0..<Int((size.height / side).rounded(.up)) {
        for column in 0..<columns where (row + column) % 2 == 1 {
          light.addRect(
            CGRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side))
        }
      }
      context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.appBackground))
      context.fill(light, with: .color(.boardSquare))
    }
    .accessibilityHidden(true)
  }
}

private struct CardList: ViewModifier {
  let hasBackground: Bool
  @Environment(\.isInSheet) private var isInSheet
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.verticalSizeClass) private var height

  func body(content: Content) -> some View {
    // On other screens, the usual margins are wide enough.
    let isUprightPhone = width == .compact && height == .regular
    content
      .contentMargins(.horizontal, isUprightPhone && !isInSheet ? 24 : nil, for: .scrollContent)
      .scrollContentBackground(.hidden)
      .background { if hasBackground { AppBackground() } }
  }
}

/// The line around the screen, and the squares outside it, which cover what scrolls
/// past the line. It is drawn once, above everything but the sheets.
struct GoldFrame: View {
  /// From the edge of the screen.
  static let inset: CGFloat = 7
  static let width: CGFloat = 3

  private static let gold = LinearGradient(
    stops: [
      .init(color: Color(red: 0.965, green: 0.871, blue: 0.612), location: 0),
      .init(color: Color(red: 0.722, green: 0.525, blue: 0.184), location: 0.3),
      .init(color: Color(red: 0.541, green: 0.380, blue: 0.125), location: 0.55),
      .init(color: Color(red: 0.914, green: 0.776, blue: 0.443), location: 0.8),
      .init(color: Color(red: 0.659, green: 0.478, blue: 0.173), location: 1),
    ],
    // 145 degrees on the screen of a phone.
    startPoint: UnitPoint(x: -0.17, y: 0.06), endPoint: UnitPoint(x: 1.17, y: 0.94))

  var body: some View {
    GeometryReader { proxy in
      let hasRoundScreen = proxy.safeAreaInsets.bottom > 0
      ZStack {
        // In the same place as behind the screens, so the board seems to go on.
        ChessboardBackground().mask {
          ZStack {
            Color.black
            shape(hasRoundScreen).blendMode(.destinationOut)
          }
          .compositingGroup()
        }
        shape(hasRoundScreen, line: Self.gold)
      }
      .ignoresSafeArea()
    }
    .environment(\.layoutDirection, .leftToRight)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  /// The space inside the line, or the line itself.
  @ViewBuilder private func shape(
    _ hasRoundScreen: Bool, line: LinearGradient? = nil
  ) -> some View {
    let inset = Self.inset + Self.width / 2
    if #available(iOS 26, *) {
      let shape = ConcentricRectangle(corners: .concentric(minimum: 14), isUniform: true)
      Group {
        if let line { shape.stroke(line, lineWidth: Self.width) } else { shape }
      }
      .padding(inset)
    } else {
      let isPhone = UIDevice.current.userInterfaceIdiom == .phone
      let shape = RoundedRectangle(cornerRadius: isPhone && hasRoundScreen ? 55 - inset : 14)
      Group {
        if let line { shape.stroke(line, lineWidth: Self.width) } else { shape }
      }
      .padding(inset)
    }
  }
}

extension Color {
  /// The empty part of a meter, and buttons that can't be used now.
  static let track = Color.white.opacity(0.12)
}

extension EnvironmentValues {
  /// Sheets have a plain background.
  @Entry var isInSheet = false
}

private struct AppBackground: View {
  @Environment(\.isInSheet) private var isInSheet

  var body: some View {
    Group {
      if isInSheet { Color.appBackground } else { ChessboardBackground() }
    }
    .ignoresSafeArea()
  }
}

extension View {
  /// The background of the app behind a screen, also behind a list or a form.
  func appBackground() -> some View {
    scrollContentBackground(.hidden).background { AppBackground() }
  }

  /// For a list or a form of cards, which stay clear of the gold frame.
  func cardList(hasBackground: Bool = true) -> some View {
    modifier(CardList(hasBackground: hasBackground))
  }

  /// For the rows of a section, which form a card.
  func cardRows() -> some View {
    listRowBackground(Color.card).listRowSeparatorTint(.divider)
  }

  /// The main button of a screen, over its full width.
  func mainButton() -> some View { buttonStyle(GoldButtonStyle()) }

  /// A button that stands next to the main one, or takes its place.
  func outlinedButton() -> some View { buttonStyle(OutlinedButtonStyle()) }

  /// A filled button, with text that can be read on the accent colour.
  func prominent() -> some View { modifier(Prominent()) }
}

private struct GoldButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.app(.body, .semibold))
      .multilineTextAlignment(.center)
      .foregroundStyle(isEnabled ? Color.onAccent : .inkSecondary)
      .padding(.horizontal, 20)
      .padding(.vertical, 10)
      .frame(maxWidth: .infinity, minHeight: 52)
      .background {
        RoundedRectangle(cornerRadius: 26)
          .fill(
            isEnabled
              ? AnyShapeStyle(
                LinearGradient(
                  colors: [
                    Color(red: 0.922, green: 0.784, blue: 0.463),
                    Color(red: 0.788, green: 0.592, blue: 0.235),
                  ], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.track))
      }
      .contentShape(.rect(cornerRadius: 26))
      .brightness(configuration.isPressed ? -0.12 : 0)
  }
}

private struct OutlinedButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.app(.body, .semibold))
      .foregroundStyle(isEnabled ? Color.accent : .inkSecondary)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .frame(maxWidth: .infinity, minHeight: 52)
      .background(Color.card, in: .rect(cornerRadius: 26))
      .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(Color.outline, lineWidth: 1) }
      .contentShape(.rect(cornerRadius: 26))
      .brightness(configuration.isPressed ? -0.12 : 0)
  }
}

private struct Prominent: ViewModifier {
  @Environment(\.isEnabled) private var isEnabled

  func body(content: Content) -> some View {
    content
      .foregroundStyle(isEnabled ? Color.onAccent : .inkSecondary)
      .buttonStyle(.borderedProminent)
      .buttonBorderShape(.capsule)
  }
}

/// The title above a card.
struct SectionTitle: View {
  private let text: LocalizedStringResource
  init(_ text: LocalizedStringResource) { self.text = text }

  var body: some View {
    Text(text)
      .font(.app(.subheadline, .semibold))
      .foregroundStyle(.accent)
      .textCase(nil)
      .accessibilityAddTraits(.isHeader)
  }
}

/// A symbol and a title, for rows of a list.
struct IconRow: View {
  private let title: Text
  private let symbol: String
  private let detail: Text?
  /// At the other end of the row, or below the rest if the text is very large.
  private let value: Text?
  @ScaledMetric(relativeTo: .body) private var size = 40
  @Environment(\.locale) private var locale
  @Environment(\.dynamicTypeSize) private var textSize

  init(
    title: LocalizedStringResource, symbol: String, detail: LocalizedStringResource? = nil,
    value: Text? = nil
  ) {
    self.title = Text(title)
    self.symbol = symbol
    self.detail = detail.map { Text($0) }
    self.value = value
  }

  init(verbatim title: String, symbol: String, detail: String, value: Text) {
    self.title = Text(verbatim: title)
    self.symbol = symbol
    self.detail = Text(verbatim: detail)
    self.value = value
  }

  private var hasValueAtEnd: Bool { value != nil && !textSize.isAccessibilitySize }

  var body: some View {
    let size = min(size, 64)
    HStack(spacing: 14) {
      Image(systemName: symbol)
        .font(.system(size: size * 0.48))
        .foregroundStyle(.accent)
        .frame(width: size, height: size)
        // Symbols of numbers would have other digits than the rest of the app.
        .environment(\.locale, symbol.first?.isNumber == true ? Locale(identifier: "en") : locale)
        .overlay {
          RoundedRectangle(cornerRadius: size * 0.27).strokeBorder(Color.outline, lineWidth: 1)
        }
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        title.font(.app(.body, .semibold)).foregroundStyle(.ink)
        if let detail {
          detail.font(.app(.subheadline)).foregroundStyle(.inkSecondary)
        }
        if textSize.isAccessibilitySize { value }
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: hasValueAtEnd ? .infinity : nil, alignment: .leading)
      // Never cut or broken. The texts get all the room that it leaves.
      if hasValueAtEnd { value.lineLimit(1).fixedSize() }
    }
    .padding(.vertical, 4)
  }
}

/// For rows that open a screen without being a link.
struct RowChevron: View {
  var body: some View {
    Image(systemName: "chevron.forward")
      .font(.footnote.weight(.semibold))
      .foregroundStyle(.tertiary)
      .accessibilityHidden(true)
  }
}
