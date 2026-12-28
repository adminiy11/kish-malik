import ChessCore
import SwiftUI

/// The player's name, results and past matches.
struct ProfileView: View {
  @Environment(AppStore.self) private var store
  @State private var isEditing = false
  @State private var name = ""

  var body: some View {
    let results = Statistics(store.history).overall
    List {
      Section {
        VStack(spacing: 10) {
          PlayerPicture(size: 92)
          Text(verbatim: .playerName(store))
            .font(.app(.title2, .bold))
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
      }
      if results.total > 0 {
        Section { CountsRow(results).padding(.vertical, 4) }.cardRows()
      }
      Section {
        if store.history.isEmpty {
          Text(.noPastMatches).foregroundStyle(.inkSecondary).padding(.vertical, 8)
        }
        ForEach(store.history) { match in
          NavigationLink(value: match) { row(match) }
        }
      } header: {
        SectionTitle(.pastMatches)
      }
      .cardRows()
    }
    .listSectionSpacing(16)
    .cardList()
    .navigationTitle(Text(.profile))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      Button {
        name = store.playerName ?? ""
        isEditing = true
      } label: {
        Label(.editName, systemImage: "pencil")
      }
    }
    .alert(Text(.editName), isPresented: $isEditing) {
      TextField(text: $name) { Text(.name) }
        .onChange(of: name) { name = String(name.prefix(AppStore.nameLength)) }
      Button(.cancel, role: .cancel) {}
      Button(.save) { store.rename(name) }
    }
  }

  private func row(_ match: Match) -> some View {
    let opponent = match.setup.opponent
    let date = match.startedAt.formatted(.dateTime.day().month().locale(.app))
    return PieceRow(
      piece: opponent?.piece ?? Piece(.white, .pawn),
      title: opponent.map { .computer($0) } ?? String(localized: .twoPlayers),
      detail: [.result(of: match), .moveCount((match.game.ply + 1) / 2), date].asList)
  }
}
