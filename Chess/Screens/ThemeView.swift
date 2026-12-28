import ChessCore
import SwiftUI

/// Chooses the look of the board.
struct ThemeView: View {
  @Environment(AppStore.self) private var store
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    List {
      section(.flat) {
        ForEach(BoardStyle.allCases, id: \.self) { style in
          choice(style.name, isSelected: store.boardShape == .flat && store.boardStyle == style) {
            store.boardStyle = style
            store.boardShape = .flat
          } picture: {
            BoardView(BoardContent(position: .initial), style: style)
              .frame(width: 380, height: 380)
          }
        }
      }
      section(.solid) {
        ForEach(Board3DStyle.allCases, id: \.self) { style in
          choice(style.name, isSelected: store.boardShape == .solid && store.board3DStyle == style)
          {
            store.board3DStyle = style
            store.boardShape = .solid
          } picture: {
            Image(style.picture).resizable().scaledToFill()
          }
        }
      }
    }
    .cardList()
    .navigationTitle(Text(.theme))
    .navigationBarTitleDisplayMode(.inline)
  }

  private func section(_ shape: BoardShape, @ViewBuilder choices: () -> some View) -> some View {
    let layout =
      textSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: 18)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
    return Section {
      layout { choices() }.padding(.vertical, 6)
    } header: {
      SectionTitle(shape.name)
    }
    .cardRows()
  }

  /// A corner of the board.
  private func choice(
    _ name: LocalizedStringResource, isSelected: Bool, choose: @escaping () -> Void,
    @ViewBuilder picture: () -> some View
  ) -> some View {
    Button(action: choose) {
      VStack(spacing: 8) {
        Color.clear
          .frame(height: 122)
          .overlay(alignment: .bottomLeading) { picture() }
          .environment(\.layoutDirection, .leftToRight)
          .clipShape(.rect(cornerRadius: 15))
          .overlay {
            RoundedRectangle(cornerRadius: 15)
              .strokeBorder(isSelected ? Color.accent : .outline, lineWidth: isSelected ? 3 : 1)
          }
          .accessibilityHidden(true)
        HStack(spacing: 6) {
          if isSelected { Image(systemName: "checkmark") }
          Text(name)
        }
        .font(.appText(.subheadline, isSelected ? .semibold : .regular))
        .foregroundStyle(isSelected ? .accent : .ink)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(name))
    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    .accessibilityAction(.default, choose)
  }
}
