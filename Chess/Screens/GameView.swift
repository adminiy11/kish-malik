import ChessCore
import ChessEngine
import SwiftUI

/// The match in progress, against the computer or between two people.
struct GameView: View {
  private enum Question: Identifiable {
    case draw, resign
    var id: Self { self }
  }

  private let store: AppStore
  @Binding private var path: [Route]
  @State private var model: GameModel
  @State private var question: Question?
  @State private var newGame: Bool?
  @State private var showsSettings = false
  @Environment(\.scenePhase) private var scenePhase

  init(match: Match, store: AppStore, engine: ChessEngine, path: Binding<[Route]>) {
    self.store = store
    _path = path
    _model = State(initialValue: GameModel(match: match, store: store, engine: engine))
  }

  @State private var barWidth: CGFloat?
  @Environment(\.dynamicTypeSize) private var textSize
  private var statusIsInBar: Bool { barWidth != nil && !textSize.isAccessibilitySize }

  var body: some View {
    GameLayout {
      GameBoard(
        BoardContent(
          position: model.game.position(at: model.ply),
          lastMove: model.game.lastMove(at: model.ply),
          orientation: model.orientation,
          showsCoordinates: store.showsCoordinates,
          showsLegalMoves: store.showsLegalMoves,
          arrow: arrow,
          onMove: model.canMove ? { model.move($0, $1) } : nil))
    } above: {
      if !statusIsInBar { status }
      player(model.orientation.opposite)
    } below: {
      player(model.orientation)
      moves
    } beside: {
      player(model.orientation.opposite)
      status
      moves
      player(model.orientation)
    }
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .onGeometryChange(for: CGFloat?.self) { proxy in
      let insets = proxy.safeAreaInsets
      return GameLayoutSize.statusInBar(
        width: proxy.size.width, height: proxy.size.height + insets.top + insets.bottom)
    } action: {
      barWidth = $0
    }
    .toolbar {
      if statusIsInBar {
        ToolbarItem(placement: .principal) { status.frame(width: barWidth, height: 44) }
      }
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          showsSettings = true
        } label: {
          Label(.settings, systemImage: "gearshape")
        }
      }
      ToolbarItemGroup(placement: .bottomBar) { actions }
    }
    .sheet(isPresented: $showsSettings) { SettingsSheet() }
    .sensoryFeedback(trigger: model.lastEvent) { _, event in event?.feedback }
    .modifier(SoundsReady())
    .onAppear { model.resume() }
    .onDisappear { model.pause() }
    .onChange(of: scenePhase) {
      if scenePhase == .background { model.pause() }
      if scenePhase == .active { model.resume() }
    }
    .onChange(of: announcement) { AccessibilityNotification.Announcement(announcement).post() }
  }

  private var arrow: BoardContent.Arrow? {
    if !model.isLive { return nil }
    if let hint = model.hint { return .init(move: hint, color: .hint) }
    return model.blunderReply.map { .init(move: $0, color: .danger) }
  }

  private func player(_ side: Side) -> some View {
    PlayerRow(match: model.match, side: side, ply: model.ply, style: store.boardStyle)
  }

  private var moves: some View {
    MoveStrip(game: model.game, ply: model.ply) { model.show($0) }
  }

  // MARK: What is going on

  private var status: some View {
    let message = message
    return StatusView(
      title: message.title, detail: message.detail, action: message.action,
      isInBar: statusIsInBar)
  }

  /// Read out after each change: the last move and what comes next.
  private var announcement: String {
    let message = message
    let move = model.isLive ? model.game.moves.last?.san : nil
    return [move ?? "", message.title, message.detail ?? ""].asList
  }

  private typealias Message = (
    title: String, detail: String?, action: (label: LocalizedStringResource, run: () -> Void)?
  )

  private var message: Message {
    let game = model.game
    func say(
      _ title: LocalizedStringResource, _ detail: String? = nil,
      _ action: (LocalizedStringResource, () -> Void)? = nil
    ) -> Message { (String(localized: title), detail, action) }
    func san(_ move: Move) -> String { game.position.san(move).isolated }

    if !model.isLive { return say(.reviewing, nil, (.backToGame, model.showLatest)) }
    if let result = game.result {
      return (.result(of: model.match), .reason(of: result.reason), nil)
    }
    if model.engineFailed { return say(.engineFailed, nil, (.tryAgain, model.retryEngine)) }
    if let reply = model.blunderReply {
      return say(.blunderTitle, String(localized: .blunderDetail(move: san(reply))))
    }
    let isWhite = game.position.turn == .white
    let isCheck = game.position.isCheck
    if !model.isAgainstComputer {
      return isCheck
        ? say(isWhite ? .whiteInCheck : .blackInCheck) : say(isWhite ? .whiteToMove : .blackToMove)
    }
    if model.match.isComputerTurn { return say(.thinking) }
    let hint = model.hint.map { String(localized: .hintMove(move: san($0))) }
    return say(isCheck ? .yourTurnCheck : .yourTurn, hint)
  }

  private var questionTitle: LocalizedStringResource {
    switch question {
    case .resign where model.isAgainstComputer: .resignConfirm
    case .resign: model.game.position.turn == .white ? .whiteResignConfirm : .blackResignConfirm
    case .draw, nil: .drawConfirm
    }
  }

  // MARK: What the player can do

  /// All in the same bar, so that the board stays where it is.
  @ViewBuilder private var actions: some View {
    if model.game.isOver {
      wideButton(.review, isMain: true) { path.append(.review(model.match)) }
        .disabled(model.game.ply == 0)
      wideButton(.newGame, isMain: false) {
        path = [.newGame(againstComputer: model.isAgainstComputer)]
      }
    } else if model.blunderReply != nil {
      wideButton(.takeBack, isMain: true) { model.undo() }
      wideButton(.keepMove, isMain: false) { model.keepMove() }
    } else {
      Button {
        model.undo()
      } label: {
        Label(.undo, systemImage: "arrow.uturn.backward")
      }
      .disabled(!model.canUndo)
      Spacer()
      if model.isAgainstComputer {
        Button {
          model.showHint()
        } label: {
          Label(.hint, systemImage: "lightbulb")
        }
        .disabled(!model.canAskForHint)
        Spacer()
      }
      Button {
        model.flip()
      } label: {
        Label(.flip, systemImage: "arrow.up.arrow.down")
      }
      Spacer()
      Menu {
        if model.game.canClaimDraw {
          Button(.claimDraw, systemImage: "equal") { model.claimDraw() }
        } else if !model.isAgainstComputer {
          Button(.offerDraw, systemImage: "equal") { question = .draw }.disabled(
            model.game.ply == 0)
        }
        Button(.resign, systemImage: "flag") { question = .resign }.disabled(model.game.ply == 0)
        Divider()
        Button(.newGame, systemImage: "plus") {
          if store.matchInProgress == nil {
            path = [.newGame(againstComputer: model.isAgainstComputer)]
          } else {
            newGame = model.isAgainstComputer
          }
        }
      } label: {
        Label(.more, systemImage: "ellipsis")
      }
      .confirmationDialog(
        Text(questionTitle),
        isPresented: Binding {
          question != nil
        } set: {
          if !$0 { question = nil }
        },
        titleVisibility: .visible, presenting: question
      ) { question in
        switch question {
        case .draw: Button(.agree) { model.agreeDraw() }
        case .resign: Button(.resign, role: .destructive) { model.resign() }
        }
      }
      .newGameQuestion($newGame) { path = [.newGame(againstComputer: $0)] }
    }
  }

  @ViewBuilder private func wideButton(
    _ label: LocalizedStringResource, isMain: Bool, action: @escaping () -> Void
  ) -> some View {
    let button = Button(action: action) {
      Text(label).font(.app(.body, .semibold)).lineLimit(1).frame(maxWidth: .infinity)
    }
    if isMain {
      button.prominent()
    } else {
      button
    }
  }
}

extension GameModel.Event {
  var feedback: SensoryFeedback {
    switch kind {
    case .move: .impact(weight: .light)
    case .capture: .impact(weight: .medium)
    case .warning: .warning
    case .end: .success
    }
  }
}

extension Color {
  /// Arrows on the board: a good idea, and something to watch out for.
  static let hint = Color(red: 0.18, green: 0.545, blue: 0.341).opacity(0.85)
  static let danger = Color(red: 0.753, green: 0.224, blue: 0.169).opacity(0.85)
}
