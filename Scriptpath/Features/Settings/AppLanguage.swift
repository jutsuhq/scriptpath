import ObjectiveC
import Synchronization
import SwiftUI

/// The language Scriptpath shows, chosen inside the app. The choice is stored where iOS keeps the
/// per-app language from Settings, so both stay in step and the next launch starts in it.
@MainActor @Observable final class AppLanguage {
    static let shared = AppLanguage()
    private static let key = "AppleLanguages"
    private static let systemKey = "systemLanguages"

    /// nil follows the iPhone's languages.
    private(set) var override: String?
    private(set) var code: String

    let available: [String] = Bundle.main.localizations
        .filter { $0 != "Base" }
        .sorted { nativeName($0).localizedStandardCompare(nativeName($1)) == .orderedAscending }

    private init() {
        let stored = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[Self.key] as? [String]
        override = stored?.first.flatMap { Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: [$0]).first }
        code = Bundle.main.preferredLocalizations.first ?? "en"
        if override == nil { UserDefaults.standard.set(Locale.preferredLanguages, forKey: Self.systemKey) }
        LocalizedBundle.install(code)
    }

    var locale: Locale { Locale(identifier: code) }

    var layoutDirection: LayoutDirection {
        Locale.Language(identifier: code).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    func select(_ language: String?) {
        if override == nil { UserDefaults.standard.set(Locale.preferredLanguages, forKey: Self.systemKey) }
        if let language {
            UserDefaults.standard.set([language], forKey: Self.key)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.key)
        }
        override = language
        code = language ?? Self.systemLanguage
        LocalizedBundle.install(code)
    }

    // note: a list changed in iOS Settings while a language is picked here shows on the next Automatic launch.
    /// The sandbox can't read the iPhone's language list past the app's own entry, so the list is
    /// remembered while there is no entry.
    static var systemLanguage: String {
        let preferences = UserDefaults.standard.stringArray(forKey: systemKey) ?? Locale.preferredLanguages
        return Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: preferences).first ?? "en"
    }

    /// The language's name in itself, as iOS lists it.
    static func nativeName(_ code: String) -> String {
        let locale = Locale(identifier: code)
        return locale.localizedString(forIdentifier: code)?.capitalized(with: locale) ?? code
    }

    func name(_ code: String) -> String {
        locale.localizedString(forIdentifier: code)?.capitalized(with: locale) ?? code
    }
}

/// `Bundle.main` reads strings from the chosen `.lproj` instead of the one picked at launch, so
/// `String(localized:)` and `Text` switch without a restart.
private nonisolated final class LocalizedBundle: Bundle, @unchecked Sendable {
    private static let strings = Mutex<Bundle?>(nil)

    static func install(_ code: String) {
        let path = Bundle.main.path(forResource: code, ofType: "lproj")
        strings.withLock { $0 = path.flatMap(Bundle.init(path:)) }
        if !(Bundle.main is LocalizedBundle) { object_setClass(Bundle.main, LocalizedBundle.self) }
    }

    override func localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        chosen(key, value, tableName) ?? super.localizedString(forKey: key, value: value, table: tableName)
    }

    /// `String(localized:)` and SwiftUI ask through this variant, with the languages from launch.
    override func __localizedString(forKey key: String, value: String?, table tableName: String?, localizations: [String]) -> String {
        chosen(key, value, tableName) ?? super.__localizedString(forKey: key, value: value, table: tableName, localizations: localizations)
    }

    /// A key missing from the chosen `.lproj` would fall through to the launch language; the
    /// source text is English, so the key itself is the right fallback.
    private func chosen(_ key: String, _ value: String?, _ table: String?) -> String? {
        guard let bundle = Self.strings.withLock({ $0 }) else { return nil }
        let missing = "\u{1}"
        let found = bundle.localizedString(forKey: key, value: missing, table: table)
        if found != missing { return found }
        return value.flatMap { $0.isEmpty ? nil : $0 } ?? key
    }
}

struct AppLanguageView: View {
    @State private var language = AppLanguage.shared

    var body: some View {
        List {
            Section {
                CheckmarkRow(title: String(localized: "Automatic"), subtitle: language.name(AppLanguage.systemLanguage),
                             isSelected: language.override == nil) { language.select(nil) }
            }
            Section {
                ForEach(language.available, id: \.self) { code in
                    CheckmarkRow(title: AppLanguage.nativeName(code), subtitle: language.name(code),
                                 isSelected: language.override == code) { language.select(code) }
                }
            }
        }
        .navigationTitle("App Language")
        .navigationBarTitleDisplayMode(.inline)
    }
}
