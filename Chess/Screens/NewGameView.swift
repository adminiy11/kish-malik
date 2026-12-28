import ChessCore
import ChessEngine
import SwiftUI

/// Chooses the level of the computer, the time and the colour for a new match.
struct NewGameView: View {
  let engine: ChessEngine
  let againstComputer: Bool
  @Binding var path: [Route]

  private enum SideChoice: CaseIterable {
    case white, random, black
  }

  @Environment(AppStore.self) private var store
  @State private var opponent: Opponent?
  @State private var time: TimeControl?
  @State private var side = SideChoice.white

  var body: some View {
    @Bindable var store = store
    Form {
      if againstComputer {
        Section {
          ForEach(Opponent.allCases, id: \.self) { row($0) }
        }
        .cardRows()
        // All the choices fit on one screen.
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
      }
      Section {
        Picker(
          selection: Binding {
            time ?? store.lastTime
          } set: {
            time = $0
          }
        ) {
          ForEach(TimeControl.allCases, id: \.self) { Text(verbatim: .name(of: $0)).tag($0) }
        } label: {
          Text(.time)
        }
        if againstComputer {
          Picker(selection: $side) {
            Text(.white).tag(SideChoice.white)
            Text(.black).tag(SideChoice.black)
            Text(.randomSide).tag(SideChoice.random)
          } label: {
            Text(.yourSide)
          }
          Toggle(isOn: $store.warnsAboutBlunders) { Text(.warnMistakes) }
        }
      }
      .cardRows()
    }
    .listSectionSpacing(20)
    .cardList()
    .safeAreaInset(edge: .bottom) {
      Button(action: start) { Text(.startMatch) }
        .mainButton()
        .frame(maxWidth: 480)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        // Rows fade out below the button on small screens.
        .background {
          LinearGradient(
            colors: [.appBackground.opacity(0), .appBackground], startPoint: .top, endPoint: .center
          )
          .ignoresSafeArea()
        }
    }
    .navigationTitle(Text(againstComputer ? .chooseLevel : .twoPlayers))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .task {
      // A failure shows up again in the game, with a way to try again.
      if againstComputer { try? await engine.warmUp() }
    }
  }

  private func row(_ choice: Opponent) -> some View {
    let isSelected = choice == (opponent ?? store.lastOpponent)
    return Button {
      opponent = choice
    } label: {
      HStack {
        PieceRow(piece: choice.piece, title: .name(of: choice), detail: .detail(of: choice))
        Spacer()
        Image(systemName: "checkmark")
          .fontWeight(.semibold)
          .foregroundStyle(.accent)
          .opacity(isSelected ? 1 : 0)
          .accessibilityHidden(true)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private func start() {
    let playerSide: Side =
      switch side {
      case .white: .white
      case .black: .black
      case .random: Side.allCases.randomElement()!
      }
    store.startMatch(
      MatchSetup(
        opponent: againstComputer ? opponent ?? store.lastOpponent : nil,
        playerSide: againstComputer ? playerSide : .white,
        time: time ?? store.lastTime))
    path = [.game]
  }
}
