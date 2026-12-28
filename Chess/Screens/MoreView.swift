import ChessCore
import ChessEngine
import SwiftUI

/// The last tab: the player, and what is not needed for a game.
struct MoreView: View {
  private enum Page: Hashable {
    case profile, statistics, theme, settings, support
  }

  let engine: ChessEngine
  @Environment(AppStore.self) private var store

  var body: some View {
    NavigationStack {
      List {
        Section {
          NavigationLink(value: Page.profile) {
            HStack(spacing: 14) {
              PlayerPicture(size: 56)
              VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: .playerName(store)).font(.app(.body, .semibold))
                Text(.profile).font(.app(.subheadline)).foregroundStyle(.inkSecondary)
              }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
          }
        }
        .cardRows()
        Section {
          row(.statistics, "chart.bar.fill", .statistics)
          row(.theme, "paintpalette.fill", .theme)
        }
        .cardRows()
        Section {
          row(.settings, "gearshape.fill", .settings)
          row(.support, "lifepreserver.fill", .support)
        }
        .cardRows()
      }
      .listSectionSpacing(16)
      .cardList()
      .navigationTitle(Text(.more))
      .navigationDestination(for: Page.self) { page in
        switch page {
        case .profile: ProfileView()
        case .statistics: StatisticsView()
        case .theme: ThemeView()
        case .settings: SettingsView()
        case .support: SupportView(address: Support.email)
        }
      }
      .navigationDestination(for: Match.self) { ReviewView(match: $0, engine: engine) }
    }
  }

  private func row(_ title: LocalizedStringResource, _ symbol: String, _ page: Page) -> some View {
    NavigationLink(value: page) { IconRow(title: title, symbol: symbol) }
  }
}
