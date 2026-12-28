import ChessCore
import ChessEngine
import SwiftUI

enum Route: Hashable {
  case newGame(againstComputer: Bool)
  case game
  case review(Match)
}

/// The first tab: goes on with a match or starts another.
struct HomeView: View {
  let engine: ChessEngine
  @Environment(AppStore.self) private var store
  @State private var path: [Route] = []
  @State private var choice: Bool?

  var body: some View {
    NavigationStack(path: $path) {
      GeometryReader { proxy in
        if proxy.size.width > proxy.size.height {
          HStack(spacing: 0) {
            board.padding(24)
            list(boardSize: nil)
          }
          .appBackground()
        } else {
          list(boardSize: min(proxy.size.width * 0.66, proxy.size.height * 0.42))
        }
      }
      .navigationTitle(Text(.home))
      .navigationDestination(for: Route.self) { route in
        switch route {
        case .newGame(let againstComputer):
          NewGameView(engine: engine, againstComputer: againstComputer, path: $path)
        case .game:
          if let match = store.match {
            GameView(match: match, store: store, engine: engine, path: $path)
          }
        case .review(let match): ReviewView(match: match, engine: engine)
        }
      }
    }
    .newGameQuestion($choice) { path.append(.newGame(againstComputer: $0)) }
  }

  private func list(boardSize: CGFloat?) -> some View {
    List {
      Section {
        VStack(spacing: 16) {
          if let boardSize { board.frame(width: boardSize, height: boardSize) }
          Button(action: goOn) { goOnLabel }.mainButton()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
      }
      .cardRows()
      Section {
        row(
          Piece(.black, .knight), .againstComputer, .againstComputerDetail, againstComputer: true)
        row(Piece(.white, .pawn), .twoPlayers, .twoPlayersDetail, againstComputer: false)
      } header: {
        SectionTitle(.play)
      }
      .cardRows()
    }
    .listSectionSpacing(16)
    // Next to the board, the background is that of both.
    .cardList(hasBackground: boardSize != nil)
  }

  // MARK: The match in progress

  private var board: some View {
    let match = store.matchInProgress
    return BoardView(
      BoardContent(
        position: match?.game.position ?? .initial,
        lastMove: match.flatMap { $0.game.lastMove(at: $0.game.ply) },
        orientation: match.map(store.orientation) ?? .white,
        showsCoordinates: store.showsCoordinates),
      style: store.boardStyle
    )
    .overlay {
      Rectangle().inset(by: -1.5).strokeBorder(.accent, lineWidth: 1.5)
    }
    .contentShape(.rect)
    .onTapGesture { if match != nil { goOn() } }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: description(of: match)))
    .accessibilityAddTraits(.isImage)
  }

  private func description(of match: Match?) -> String {
    guard let match else { return String(localized: .boardAtStart) }
    let isWhite = match.game.position.turn == .white
    guard let opponent = match.setup.opponent else {
      return [
        String(localized: .boardOfTwoPlayers),
        String(localized: isWhite ? .whiteToMove : .blackToMove),
      ]
      .asList
    }
    return [
      String(localized: .boardOfComputerGame(level: .name(of: opponent))),
      match.isComputerTurn ? "" : String(localized: .yourTurn),
    ].asList
  }

  private var goOnLabel: some View {
    let match = store.matchInProgress
    return VStack(spacing: 0) {
      Text(match == nil ? .playComputer : .resumeGame)
      if let opponent = match?.setup.opponent {
        Text(verbatim: [String(localized: .againstComputer), .name(of: opponent)].asList)
          .font(.app(.footnote, .medium))
      }
    }
  }

  private func goOn() {
    path.append(store.matchInProgress == nil ? .newGame(againstComputer: true) : .game)
  }

  // MARK: New matches

  private func row(
    _ piece: Piece, _ title: LocalizedStringResource, _ detail: LocalizedStringResource,
    againstComputer: Bool
  ) -> some View {
    Button {
      if store.matchInProgress == nil {
        path.append(.newGame(againstComputer: againstComputer))
      } else {
        choice = againstComputer
      }
    } label: {
      HStack {
        PieceRow(piece: piece, title: String(localized: title), detail: String(localized: detail))
        Spacer()
        RowChevron()
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}

extension View {
  /// Asks before a new game replaces the one in progress. `choice` is whether to
  /// play against the computer, while the question is open.
  func newGameQuestion(_ choice: Binding<Bool?>, start: @escaping (Bool) -> Void) -> some View {
    alert(
      Text(.newGameConfirm),
      isPresented: Binding {
        choice.wrappedValue != nil
      } set: {
        if !$0 { choice.wrappedValue = nil }
      },
      presenting: choice.wrappedValue
    ) { againstComputer in
      Button(.newGame, role: .destructive) { start(againstComputer) }
      Button(.cancel, role: .cancel) {}
    } message: { _ in
      Text(.newGameLoses)
    }
  }
}
