import ChessEngine
import SwiftUI

@main
struct ChessApp: App {
  @State private var store = AppStore(sounds: SoundEngine())
  @State private var puzzles = PuzzleStore()
  private let engine = ChessEngine.stockfish()

  init() { AppFont.applyToBars() }

  var body: some Scene {
    WindowGroup {
      RootView(engine: engine)
        .environment(store)
        .environment(puzzles)
        .font(.app(.body))
        .foregroundStyle(.ink)
        .tint(.accent)
        .preferredColorScheme(.dark)
    }
  }
}

struct RootView: View {
  private enum Page { case home, puzzles, more }

  let engine: ChessEngine
  @Environment(AppStore.self) private var store
  @Environment(PuzzleStore.self) private var puzzles
  /// By name, since the tab of the puzzles may be missing.
  @State private var page = Page.home

  var body: some View {
    TabView(selection: $page) {
      Tab(value: Page.home) {
        HomeView(engine: engine)
      } label: {
        Label(.home, systemImage: "house.fill")
      }
      if showsPuzzles {
        Tab(value: Page.puzzles) {
          PuzzlesView()
        } label: {
          Label(.puzzles, systemImage: "puzzlepiece.fill")
        }
      }
      Tab(value: Page.more) {
        MoreView(engine: engine)
      } label: {
        Label(.more, systemImage: "ellipsis.circle.fill")
      }
    }
    .overlay { GoldFrame() }
    // The home indicator would lie on the line.
    .persistentSystemOverlays(.hidden)
    // The app can be used before the puzzles are there.
    .task(priority: .utility) { await puzzles.load(from: Self.puzzleFile) }
    .task(id: store.boardShape == .solid ? store.board3DStyle : nil) {
      // Ahead of the first game. A failure shows up again there.
      if store.boardShape == .solid { _ = try? await BoardModels.load(store.board3DStyle) }
    }
  }

  /// The tab is there from the start, so that the others keep their places. It goes
  /// away only if there turns out to be nothing in it.
  private var showsPuzzles: Bool {
    puzzles.library == nil
      ? Self.puzzleFile != nil && !puzzles.loadingFailed : puzzles.hasPuzzles
  }

  private static let puzzleFile: URL? = {
    #if DEBUG
      // To try the screens with a few puzzles: -puzzleFile /path/to/puzzles.csv
      if let path = UserDefaults.standard.string(forKey: "puzzleFile") {
        return URL(filePath: path)
      }
    #endif
    return Bundle.main.url(forResource: "puzzles", withExtension: "csv")
  }()
}
