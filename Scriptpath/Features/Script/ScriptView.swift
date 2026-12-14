import ScriptCore
import SwiftUI
import StoreKit

struct ScriptView: View {
    @Environment(AppModel.self) private var model
    let scriptID: UUID
    @State private var recording: Int?
    @State private var reviewing: Take?
    @State private var pendingDelete: Take?
    #if DEBUG
    @State private var pickingLanguage = false
    #endif
    @State private var summary: String?
    @State private var parsed: ScriptText?
    @State private var selection: TextSelection?
    @FocusState private var editorFocused: Bool
    @Environment(\.requestReview) private var requestReview

    private struct SummaryInput: Hashable {
        let body: String
        let languageIdentifier: String?
        let wordsPerMinute: Double
    }

    var body: some View {
        if let script = model.script(scriptID) {
            content(script)
        } else {
            ContentUnavailableView("Script Deleted", systemImage: "trash")
        }
    }

    private func content(_ script: Script) -> some View {
        List {
            editorSection(script)
            outlineSection()
            voiceSection(script)
            takesSection(script)
        }
        .listStyle(.insetGrouped)
        .task(id: SummaryInput(body: script.body, languageIdentifier: script.languageIdentifier, wordsPerMinute: model.settings.wordsPerMinute)) {
            if summary != nil {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
            }
            let text = ScriptText(script: script)
            parsed = text
            summary = summaryText(for: text)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(script.displayTitle.isEmpty ? String(localized: "New Script") : script.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(script) }
        .safeAreaBar(edge: .bottom) {
            if !editorFocused {
                Button {
                    recording = 0
                } label: {
                    Label("Record", systemImage: "record.circle")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(script.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
        }
        #if DEBUG
        .navigationDestination(isPresented: $pickingLanguage) { languagePicker(script) }
        #endif
        .fullScreenCover(isPresented: $recording.isPresent()) {
            RecordingView(script: script, startWord: recording ?? 0) { take in
                recording = nil
                if let take {
                    if take.isFullyRead { ReviewPrompt.recordSuccess() }
                    reviewing = take
                }
            }
        }
        .sheet(item: $reviewing, onDismiss: askForReview) { take in
            TakeReviewView(scriptID: scriptID, takeID: take.id)
        }
        #if DEBUG
        .task { openDebugScreen() }
        #endif
    }

    private func editorSection(_ script: Script) -> some View {
        Section {
            TextField("Title", text: binding(\.title), prompt: Text(script.displayTitle.isEmpty ? String(localized: "Title") : script.displayTitle), axis: .vertical)
                .font(.title2.weight(.bold))
            TextEditor(text: binding(\.body), selection: $selection)
                .font(.body)
                .frame(minHeight: 220)
                .focused($editorFocused)
                .scrollDisabled(true)
                .overlay(alignment: .topLeading) {
                    if script.body.isEmpty {
                        Text("Paste or write your script. Use the buttons above the keyboard to add sections, pauses and [notes] that aren't read aloud.")
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
        } footer: {
            Text(verbatim: summary ?? "")
                .monospacedDigit()
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private func outlineSection() -> some View {
        if let parsed, !parsed.sections.isEmpty {
            Section {
                ForEach(parsed.sections.indices, id: \.self) { index in
                    sectionRow(parsed, index)
                }
            } header: {
                Text("Sections")
            } footer: {
                Text("Tap a section to record from it.")
            }
        }
    }

    private func voiceSection(_ script: Script) -> some View {
        Section {
            NavigationLink {
                languagePicker(script)
            } label: {
                LabeledContent("Voice Language", value: languageName(script))
            }
        }
    }

    @ViewBuilder
    private func takesSection(_ script: Script) -> some View {
        if !script.takes.isEmpty {
            Section("Takes") {
                ForEach(script.takes) { take in
                    Button { reviewing = take } label: {
                        TakeRow(take: take, thumbnail: model.store.thumbnailURL(of: take, in: scriptID))
                    }
                    .foregroundStyle(.primary)
                    .deleteTakeDialog(take, pending: $pendingDelete) { model.deleteTake($0, from: scriptID) }
                    .swipeActions {
                        // No destructive role: it removes the row before the dialog, attached to the row, can ask.
                        Button("Delete", systemImage: "trash") { pendingDelete = take }
                            .tint(.red)
                    }
                    .swipeActions(edge: .leading) {
                        Button(take.isStarred ? "Unstar" : "Star", systemImage: take.isStarred ? "star.slash" : "star") {
                            model.updateTake(take.id, in: scriptID) { $0.isStarred.toggle() }
                        }
                        .tint(.yellow)
                    }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ script: Script) -> some ToolbarContent {
        ToolbarItem(placement: .keyboard) {
            HStack {
                Button("Section", systemImage: "number") { insert("\(ScriptText.sectionMarker) ", onNewLine: true) }
                Button("Pause", systemImage: "pause") { insert(" \(ScriptText.pauseMarker) ") }
                Button("Note", systemImage: "text.bubble") {
                    insert(ScriptText.noteMarkers.0, then: ScriptText.noteMarkers.1)
                }
                Button("Emphasis", systemImage: "bold") {
                    insert(ScriptText.emphasisMarker, then: ScriptText.emphasisMarker)
                }
                Spacer()
                Button("Done") { editorFocused = false }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if !script.body.isEmpty {
                ShareLink(item: script.body, subject: Text(script.displayTitle)) {
                    Label("Share Script", systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    private func sectionRow(_ text: ScriptText, _ index: Int) -> some View {
        let section = text.sections[index]
        let words = text.words(inSection: index)
        let title = section.title.isEmpty ? String(localized: "Untitled") : section.title
        return Button {
            editorFocused = false
            recording = section.firstWord
        } label: {
            LabeledContent {
                Text(Duration.clock(PaceModel.duration(of: text, words: words, wordsPerMinute: model.settings.wordsPerMinute)))
                    .monospacedDigit()
            } label: {
                Label(title, systemImage: "record.circle")
            }
        }
        .foregroundStyle(.primary)
        .disabled(words.isEmpty)
        .accessibilityLabel(Text("Record from \(title)"))
    }

    /// After a sheet closes, so the system prompt never covers a take the user is still looking at.
    private func askForReview() {
        guard ReviewPrompt.shouldAsk() else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            requestReview()
        }
    }

    private func summaryText(for text: ScriptText) -> String {
        let duration = PaceModel.duration(of: text, wordsPerMinute: model.settings.wordsPerMinute)
        // Two strings so the word count can take its plural form on its own.
        let words = String(localized: "\(text.words.count) words")
        let pace = String(localized: "about \(Duration.clock(duration)) at \(Int(model.settings.wordsPerMinute)) wpm")
        return "\(words) · \(pace)"
    }

    private func languageName(_ script: Script) -> String {
        let name = SpeechLanguages.name(SpeechLanguages.locale(for: script))
        return script.languageIdentifier == nil ? String(localized: "\(name) (auto)") : name
    }

    private func languagePicker(_ script: Script) -> some View {
        LanguagePickerView(
            selection: Binding {
                model.script(scriptID)?.languageIdentifier
            } set: { value in
                model.update(scriptID) { $0.languageIdentifier = value }
            },
            detected: SpeechLanguages.detectedLocale(for: script.body)
        )
    }

    private func binding(_ keyPath: WritableKeyPath<Script, String>) -> Binding<String> {
        Binding {
            model.script(scriptID)?[keyPath: keyPath] ?? ""
        } set: { value in
            model.update(scriptID) { $0[keyPath: keyPath] = value }
        }
    }

    /// Wraps the selection in `marker` and `closing` and leaves the cursor after them, or inserts both
    /// at the cursor and leaves it between them.
    private func insert(_ marker: String, then closing: String = "", onNewLine: Bool = false) {
        guard var body = model.script(scriptID)?.body else { return }
        var range = body.endIndex..<body.endIndex
        if case .selection(let selected) = selection?.indices, selected.upperBound <= body.endIndex {
            range = selected
        }
        let selected = String(body[range])
        var text = marker
        if onNewLine, range.lowerBound > body.startIndex, !body[body.index(before: range.lowerBound)].isNewline {
            text = "\n" + text
        }
        var closing = closing
        if !closing.isEmpty, range.upperBound < body.endIndex, body[range.upperBound].isLetter || body[range.upperBound].isNumber {
            closing += " "
        }
        body.replaceSubrange(range, with: text + selected + closing)
        let cursor = body.index(range.lowerBound, offsetBy: text.count + selected.count + (selected.isEmpty ? 0 : closing.count))
        model.update(scriptID) { $0.body = body }
        selection = TextSelection(insertionPoint: cursor)
    }

    #if DEBUG
    private func openDebugScreen() {
        switch ProcessInfo.processInfo.environment["SCREEN"] {
        case "record": recording = 0
        case "take": reviewing = model.script(scriptID)?.takes.first
        case "script-language": pickingLanguage = true
        default: break
        }
    }
    #endif
}
