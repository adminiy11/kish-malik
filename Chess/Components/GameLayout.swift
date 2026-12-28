import SwiftUI

/// A board with rows above and below it, or beside it where there is more width
/// than height. The rows keep their size, so the board never moves.
struct GameLayout<Board: View, Above: View, Below: View, Beside: View, Bottom: View>: View {
  @ViewBuilder let board: Board
  @ViewBuilder let above: Above
  @ViewBuilder let below: Below
  @ViewBuilder let beside: Beside
  /// At the end of the screen, below everything. Not used with `beside`.
  @ViewBuilder let bottom: Bottom

  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    GeometryReader { proxy in
      if proxy.size.width > proxy.size.height {
        HStack(spacing: 16) {
          board.padding(.vertical, 12)
          ScrollView {
            VStack(spacing: 4) { beside }.frame(minHeight: proxy.size.height)
          }
          .frame(maxWidth: 480)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        VStack(spacing: 0) {
          GeometryReader { upright($0) }
          bottom
        }
      }
    }
    .appBackground()
  }

  private func upright(_ proxy: GeometryProxy) -> some View {
    // The same views whether they scroll or not, since a new board would first
    // have to load.
    let scrolls = textSize.isAccessibilitySize || proxy.size.height < 540
    return ScrollView {
      VStack(spacing: 0) {
        Spacer(minLength: 0).layoutPriority(-1)
        above.fixedSize(horizontal: false, vertical: true).layoutPriority(1)
        board
          .padding(.horizontal, GameLayoutSize.margin)
          .padding(.vertical, scrolls ? 0 : 4)
        // Anew for each size, so that the moves scroll to the one shown.
        below.fixedSize(horizontal: false, vertical: true).layoutPriority(1).id(textSize)
        Spacer(minLength: 0).layoutPriority(-1)
      }
      .frame(maxWidth: .infinity)
      .frame(height: scrolls ? nil : proxy.size.height)
    }
    .scrollDisabled(!scrolls)
    .scrollBounceBehavior(.basedOnSize)
  }
}

extension GameLayout where Bottom == EmptyView {
  init(
    @ViewBuilder board: () -> Board, @ViewBuilder above: () -> Above,
    @ViewBuilder below: () -> Below, @ViewBuilder beside: () -> Beside
  ) {
    self.init(board: board, above: above, below: below, beside: beside, bottom: { EmptyView() })
  }
}

enum GameLayoutSize {
  /// Between the board and the edges of a phone, clear of the gold frame.
  static let margin: CGFloat = 15

  /// On the smallest iPhones, the status goes between the buttons at the top, since below
  /// them there would be no room for the moves. This is the width that the buttons leave,
  /// or nothing on other screens.
  nonisolated static func statusInBar(width: CGFloat, height: CGFloat) -> CGFloat? {
    height < 700 && height > width ? width - 140 : nil
  }
}

/// What to tell the player, with a line about it and what they can do. It takes the
/// same room whatever it says.
struct StatusView: View {
  let title: String
  var detail: String?
  var color: Color = .ink
  var action: (label: LocalizedStringResource, run: () -> Void)?
  /// Smaller and in the middle, to fit between the buttons of the navigation bar.
  var isInBar = false

  var body: some View {
    HStack(spacing: isInBar ? 8 : 12) {
      ZStack(alignment: .leading) {
        if !isInBar { lines(" ", " ").hidden() }
        lines(title, detail)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: [title, detail ?? ""].asList))
      .accessibilityAddTraits(.isHeader)
      if !isInBar { Spacer(minLength: 0) }
      if let action {
        if isInBar {
          // Bars take the background from the usual style.
          Button(action: action.run) {
            Text(action.label)
              .font(.app(.footnote, .semibold))
              .foregroundStyle(.onAccent)
              .padding(.horizontal, 10)
              .frame(height: 32)
              .background(.accent, in: .capsule)
              .frame(minHeight: 44)
              .contentShape(.rect)
          }
          .buttonStyle(.plain)
          .fixedSize()
        } else {
          Button(action.label, action: action.run)
            .font(.app(.subheadline, .semibold))
            .prominent()
        }
      }
    }
    .padding(.horizontal, isInBar ? 0 : 18)
    .padding(.bottom, isInBar ? 0 : 4)
  }

  private func lines(_ title: String, _ detail: String?) -> some View {
    VStack(alignment: isInBar ? .center : .leading, spacing: 0) {
      Text(verbatim: title).font(.app(isInBar ? .body : .title2, .bold)).foregroundStyle(color)
      if let detail {
        Text(verbatim: detail).font(.app(isInBar ? .footnote : .subheadline))
          .foregroundStyle(.inkSecondary)
      }
    }
    .multilineTextAlignment(isInBar ? .center : .leading)
    .lineLimit(isInBar && detail == nil ? 2 : 1)
    .minimumScaleFactor(0.7)
  }
}
