import SwiftUI

/// Ways to write to the maker of the app.
struct SupportView: View {
  let address: String
  @Environment(\.openURL) private var openURL
  @State private var hasFailed = false
  @State private var isCopied = false
  @ScaledMetric(relativeTo: .title) private var iconSize = 72

  var body: some View {
    List {
      Section {
        VStack(spacing: 8) {
          Image(systemName: "envelope.fill")
            .font(.system(size: min(iconSize, 110) * 0.42))
            .foregroundStyle(.accent)
            .frame(width: min(iconSize, 110), height: min(iconSize, 110))
            .overlay { Circle().strokeBorder(Color.outline, lineWidth: 1) }
            .accessibilityHidden(true)
          Text(.supportTitle).font(.app(.title2, .bold)).accessibilityAddTraits(.isHeader)
          Text(.supportDetail).font(.app(.subheadline)).foregroundStyle(.inkSecondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
      }
      Section {
        row(.reportProblem, "ladybug.fill")
        row(.suggestIdea, "lightbulb.fill")
        row(.askQuestion, "questionmark.circle.fill")
      }
      .cardRows()
      Section {
        HStack {
          Text(verbatim: address)
            .font(.appText(.body, .semibold))
            .environment(\.layoutDirection, .leftToRight)
            .textSelection(.enabled)
          Spacer()
          Button(action: copy) {
            Label(.copyAddress, systemImage: isCopied ? "checkmark" : "doc.on.doc")
              .labelStyle(.iconOnly)
              .foregroundStyle(.accent)
              .frame(width: 44, height: 44)
              .contentShape(.rect)
          }
          .buttonStyle(.borderless)
        }
      } header: {
        SectionTitle(.writeDirectly)
      } footer: {
        Text(.supportNote).font(.app(.footnote)).foregroundStyle(.inkSecondary)
      }
      .cardRows()
    }
    .listSectionSpacing(16)
    .cardList()
    .navigationTitle(Text(.support))
    .navigationBarTitleDisplayMode(.inline)
    .alert(Text(.mailFailed), isPresented: $hasFailed) {
      Button(.copyAddress, action: copy)
      Button(.cancel, role: .cancel) {}
    } message: {
      Text(.mailFailedDetail)
    }
  }

  private func row(_ topic: LocalizedStringResource, _ symbol: String) -> some View {
    Button {
      write(String(localized: topic))
    } label: {
      HStack {
        IconRow(title: topic, symbol: symbol)
        Spacer()
        RowChevron()
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }

  private func write(_ subject: String) {
    guard let link = Support.mailLink(to: address, subject: subject, details: Support.details)
    else {
      hasFailed = true
      return
    }
    openURL(link) { if !$0 { hasFailed = true } }
  }

  private func copy() {
    UIPasteboard.general.string = address
    isCopied = true
    AccessibilityNotification.Announcement(String(localized: .addressCopied)).post()
  }
}
