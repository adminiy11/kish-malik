import ChessCore
import SwiftUI

struct SettingsView: View {
  /// Whether the look of the board can be chosen from here too.
  var showsTheme = false
  @Environment(AppStore.self) private var store
  @Environment(\.openURL) private var openURL

  var body: some View {
    @Bindable var store = store
    Form {
      if showsTheme {
        Section {
          NavigationLink {
            ThemeView()
          } label: {
            LabeledContent {
              Text(store.boardShape == .flat ? store.boardStyle.name : store.board3DStyle.name)
            } label: {
              Text(.theme)
            }
          }
        }
        .cardRows()
      }
      Section {
        Toggle(isOn: $store.showsLegalMoves) { Text(.showLegalMoves) }
        Toggle(isOn: $store.showsCoordinates) { Text(.showCoordinates) }
        Toggle(isOn: $store.warnsAboutBlunders) { Text(.warnMistakes) }
        Toggle(isOn: $store.turnsBoard) { Text(.autoFlip) }
      }
      .cardRows()
      Section {
        Toggle(isOn: $store.playsSounds) { Text(.sounds) }
      }
      .cardRows()
      Section {
        // The system keeps the language of each app, and restarts it.
        leavingRow(to: URL(string: UIApplication.openSettingsURLString)!) {
          LabeledContent {
            Text(verbatim: languageName)
          } label: {
            Text(.language)
          }
        }
        webRow(.privacyPolicy, to: Support.privacyPolicy(in: Locale.app.language))
        webRow(.sourceCode, to: Support.sourceCode)
        NavigationLink {
          LicensesView()
        } label: {
          Text(.licenses)
        }
      }
      .cardRows()
    }
    .cardList()
    .navigationTitle(Text(.settings))
    .navigationBarTitleDisplayMode(.inline)
  }

  /// A row that opens something outside the app.
  private func leavingRow(to url: URL, @ViewBuilder label: () -> some View) -> some View {
    Button {
      openURL(url)
    } label: {
      HStack {
        label()
        Image(systemName: "arrow.up.forward").font(.footnote).foregroundStyle(.tertiary)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }

  private func webRow(_ title: LocalizedStringResource, to url: URL) -> some View {
    leavingRow(to: url) {
      Text(title).frame(maxWidth: .infinity, alignment: .leading)
    }
    .accessibilityRemoveTraits(.isButton)
    .accessibilityAddTraits(.isLink)
    .accessibilityHint(Text(.opensWebPage))
  }

  private var languageName: String {
    Locale.app.language.languageCode == .arabic ? "العربية" : "English"
  }
}

/// The settings over a game.
struct SettingsSheet: View {
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      SettingsView(showsTheme: true)
        .toolbar {
          ToolbarItem(placement: .confirmationAction) {
            Button {
              dismiss()
            } label: {
              Text(.done).font(.app(.body, .semibold))
            }
          }
        }
    }
    .environment(\.isInSheet, true)
    .font(.app(.body))
    .foregroundStyle(.ink)
  }
}

/// The work of others that the app is made with, and their terms.
struct LicensesView: View {
  private struct Credit: Hashable {
    let name: String
    let about: String
    let file: String
  }

  private let credits = [
    Credit(name: Support.appName, about: "GPL-3.0-or-later", file: "GPL-3.0"),
    Credit(
      name: "Stockfish 19", about: "The Stockfish developers, multistockfish by Lichess. GPL-3.0",
      file: "GPL-3.0"),
    Credit(
      name: "dartchess", about: "Lichess. Test for insufficient material. GPL-3.0",
      file: "GPL-3.0"),
    Credit(name: "Staunton-Pieces", about: "clarkerubber. MIT", file: "Staunton-Pieces"),
    Credit(name: "Minimal AgX", about: "Benjamin Wrensch. MIT", file: "AgX"),
    Credit(
      name: "Alexandria", about: "The Alexandria Project Authors. SIL OFL 1.1", file: "Alexandria"),
    Credit(name: "Puzzles: Lichess puzzle database", about: "CC0", file: "Puzzles"),
  ]
    + (AppFont.hasThmanyah
      ? [
        Credit(
          name: "Thmanyah", about: "Thmanyah Publishing and Distribution. Thmanyah Font License",
          file: "Thmanyah")
      ] : [])

  var body: some View {
    List(credits, id: \.self) { credit in
      NavigationLink {
        ScrollView {
          Text(verbatim: text(credit.file))
            .font(.app(.footnote))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .environment(\.layoutDirection, .leftToRight)
        .appBackground()
        .navigationTitle(Text(verbatim: credit.name))
      } label: {
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: credit.name).font(.app(.body, .semibold))
          Text(verbatim: credit.about).font(.app(.footnote)).foregroundStyle(.inkSecondary)
        }
      }
      .cardRows()
    }
    .cardList()
    .navigationTitle(Text(.licenses))
    .navigationBarTitleDisplayMode(.inline)
  }

  private func text(_ file: String) -> String {
    guard let url = Bundle.main.url(forResource: file, withExtension: "txt") else { return "" }
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }
}
