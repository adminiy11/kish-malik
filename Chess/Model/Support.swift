import UIKit

/// Messages from players to the maker of the app, and its pages on the web.
enum Support {
  /// Where messages go.
  static let email = "x2011xp@gmail.com"

  static let sourceCode = URL(string: "https://github.com/adminiy11/kish-malik")!

  /// The privacy policy, which has a page for each language of the app.
  static func privacyPolicy(in language: Locale.Language) -> URL {
    let page = language.languageCode == .arabic ? "privacy" : "privacy-en"
    return URL(string: "https://kishmalik.pages.dev/\(page)")!
  }

  /// A mail that is ready to be written, with `details` at its end.
  static func mailLink(to address: String, subject: String, details: [String]) -> URL? {
    // Stricter than URLComponents, which leaves a plus as it is. Some mail apps
    // read that as a space.
    func encode(_ text: String, keeping kept: String = "") -> String? {
      let plain = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
      return text.addingPercentEncoding(
        withAllowedCharacters: CharacterSet(charactersIn: plain + kept))
    }
    let body = (["", "", ""] + details).joined(separator: "\r\n")
    guard let address = encode(address, keeping: "@"), let subject = encode(subject),
      let body = encode(body)
    else { return nil }
    return URL(string: "mailto:\(address)?subject=\(subject)&body=\(body)")
  }

  /// The name under the icon, in the language of the app.
  static var appName: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "?"
  }

  /// The version of the app and of the system, and the kind of device.
  static var details: [String] {
    func info(_ key: String) -> String { Bundle.main.infoDictionary?[key] as? String ?? "?" }
    let device = UIDevice.current
    return [
      "\(appName) \(info("CFBundleShortVersionString")) (\(info("CFBundleVersion")))",
      "\(device.systemName) \(device.systemVersion)",
      model,
    ]
  }

  /// Such as "iPhone18,1".
  private static var model: String {
    if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
      return simulated
    }
    var system = utsname()
    uname(&system)
    return withUnsafeBytes(of: system.machine) {
      String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
    }
  }
}
