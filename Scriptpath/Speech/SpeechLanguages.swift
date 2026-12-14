import NaturalLanguage
import ScriptCore
import Speech

/// Which language a script is read in, and which languages this iPhone can follow on device.
enum SpeechLanguages {
    struct Catalog {
        var all: [Locale] = []
        var installed: Set<String> = []

        struct Matches {
            var installed: [Locale]
            var others: [Locale]

            var isEmpty: Bool { installed.isEmpty && others.isEmpty }
        }

        func isInstalled(_ locale: Locale) -> Bool { installed.contains(locale.identifier(.bcp47)) }

        /// The languages whose name contains `query` (all when empty), split by install state.
        func locales(matching query: String) -> Matches {
            let matches = query.isEmpty ? all : all.filter { SpeechLanguages.name($0).localizedStandardContains(query) }
            return Matches(installed: matches.filter(isInstalled), others: matches.filter { !isInstalled($0) })
        }
    }

    /// SpeechTranscriber and dictation languages together, sorted by name in the app's language.
    static func catalog() async -> Catalog {
        var seen = Set<String>()
        let all = (await SpeechTranscriber.supportedLocales + DictationTranscriber.supportedLocales)
            .filter { seen.insert($0.identifier(.bcp47)).inserted }
            .sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
        let installed = await SpeechTranscriber.installedLocales + DictationTranscriber.installedLocales
        return Catalog(all: all, installed: Set(installed.map { $0.identifier(.bcp47) }))
    }

    static func name(_ locale: Locale) -> String {
        Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
    }

    static func locale(for script: Script) -> Locale {
        if let identifier = script.languageIdentifier { return Locale(identifier: identifier) }
        return detectedLocale(for: script.body)
    }

    static func detectedLocale(for body: String) -> Locale {
        guard let language = NLLanguageRecognizer.dominantLanguage(for: String(body.prefix(1000))) else { return .current }
        // Keep the user's region when the script is in their language, so "en" reads as en-GB in the UK.
        if Locale.current.language.languageCode?.identifier == language.rawValue { return .current }
        return Locale(identifier: language.rawValue)
    }
}

extension ScriptText {
    /// The script parsed with the word rules of its spoken language.
    init(script: Script) {
        self.init(script.body, normalizer: Normalizer(locale: SpeechLanguages.locale(for: script)))
    }
}
