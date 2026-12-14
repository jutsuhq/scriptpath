import SwiftUI

/// The language one script is read in: detected from the text, or picked by hand.
struct LanguagePickerView: View {
    @Binding var selection: String?
    let detected: Locale
    @State private var store = VoiceLanguageStore()
    @State private var query = ""

    var body: some View {
        let matches = store.catalog.locales(matching: query)
        List {
            Section {
                CheckmarkRow(title: String(localized: "Automatic"),
                    subtitle: String(localized: "Detected: \(SpeechLanguages.name(detected))"),
                    isSelected: selection == nil) { selection = nil }
            } footer: {
                Text("Detected from the script's text.")
            }
            if !matches.installed.isEmpty {
                Section("On This iPhone") { ForEach(matches.installed, id: \.self, content: languageRow) }
            }
            if !matches.others.isEmpty {
                Section("Downloads on First Use") { ForEach(matches.others, id: \.self, content: languageRow) }
            }
        }
        .searchable(text: $query, prompt: Text("Search Languages"))
        .overlay {
            if !query.isEmpty, matches.isEmpty { ContentUnavailableView.search(text: query) }
        }
        .navigationTitle("Voice Language")
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.load() }
    }

    private func languageRow(_ locale: Locale) -> some View {
        let identifier = locale.identifier(.bcp47)
        return CheckmarkRow(title: SpeechLanguages.name(locale), subtitle: nil, isSelected: selection == identifier) {
            selection = identifier
        }
    }
}

struct CheckmarkRow: View {
    let title: String
    let subtitle: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                    if let subtitle {
                        Text(verbatim: subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint)
                }
            }
            .contentShape(.rect)
        }
        .foregroundStyle(.primary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The on-device speech catalog and the model downloads in progress.
@MainActor @Observable final class VoiceLanguageStore {
    private(set) var catalog = SpeechLanguages.Catalog()
    private(set) var isLoading = true
    private(set) var progress: [String: Double] = [:]
    var failure: String?

    func load() async {
        catalog = await SpeechLanguages.catalog()
        isLoading = false
    }

    func download(_ locale: Locale) {
        let identifier = locale.identifier(.bcp47)
        progress[identifier] = 0
        Task {
            do {
                try await SpeechSession.install(for: locale) { value in
                    Task { @MainActor in if self.progress[identifier] != nil { self.progress[identifier] = value } }
                }
                catalog = await SpeechLanguages.catalog()
            } catch {
                failure = error.localizedDescription
            }
            progress[identifier] = nil
        }
    }

    /// The catalog locales closest to the languages in the user's iPhone settings, in that order.
    var preferred: [Locale] {
        var seen = Set<String>()
        return Locale.preferredLanguages.compactMap { tag -> Locale? in
            let wanted = Locale(identifier: tag)
            let code = wanted.language.languageCode
            let sameLanguage = catalog.all.filter { $0.language.languageCode == code }
            let match = sameLanguage.first { $0.identifier(.bcp47) == wanted.identifier(.bcp47) }
                ?? sameLanguage.first { $0.region == (wanted.region ?? Locale.current.region) }
                ?? sameLanguage.first
            guard let match, seen.insert(match.identifier(.bcp47)).inserted else { return nil }
            return match
        }
    }
}

struct VoiceLanguageRow: View {
    let locale: Locale
    let store: VoiceLanguageStore

    var body: some View {
        if store.catalog.isInstalled(locale) {
            Label(SpeechLanguages.name(locale), systemImage: "checkmark.circle.fill")
                .symbolRenderingMode(.multicolor)
        } else {
            HStack {
                Text(SpeechLanguages.name(locale))
                Spacer()
                if let value = store.progress[locale.identifier(.bcp47)] {
                    ProgressView(value: value)
                        .progressViewStyle(.circular)
                        .accessibilityLabel("Downloading")
                } else {
                    Button("Download", systemImage: "arrow.down.circle") { store.download(locale) }
                        .labelStyle(.iconOnly)
                        .imageScale(.large)
                        .buttonStyle(.borderless)
                }
            }
        }
    }
}

struct VoiceLanguagesView: View {
    @State private var store = VoiceLanguageStore()
    @State private var query = ""

    var body: some View {
        @Bindable var store = store
        let matches = store.catalog.locales(matching: query)
        List {
            Section {
                if matches.installed.isEmpty {
                    Text("No languages yet. Each one downloads the first time you record in it.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(matches.installed, id: \.self) { VoiceLanguageRow(locale: $0, store: store) }
                }
            } header: {
                Text("On This iPhone")
            } footer: {
                Text("Speech is recognised on this iPhone and never uploaded.")
            }

            if !matches.others.isEmpty {
                Section("Available") {
                    ForEach(matches.others, id: \.self) { VoiceLanguageRow(locale: $0, store: store) }
                }
            }
        }
        .searchable(text: $query, prompt: Text("Search Languages"))
        .overlay {
            if store.isLoading {
                ProgressView()
            } else if store.catalog.all.isEmpty {
                ContentUnavailableView("Voice Not Available", systemImage: "waveform.slash",
                                       description: Text("This iPhone can't recognise speech on device. Speed and Manual scrolling still work."))
            } else if !query.isEmpty, matches.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationTitle("Voice Languages")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert("Download Failed", message: $store.failure)
        .task { await store.load() }
    }
}
