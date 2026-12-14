import ScriptCore
import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @Binding var path: [UUID]
    @State private var query = ""
    @State private var importing = false
    @State private var showingSettings = false
    @State private var pendingDelete: Script?
    @State private var importError: String?

    private var filtered: [Script] {
        guard !query.isEmpty else { return model.scripts }
        return model.scripts.filter {
            $0.displayTitle.localizedStandardContains(query) || $0.body.localizedStandardContains(query)
        }
    }

    /// Most recently pinned first.
    private var pinned: [Script] {
        filtered.filter(\.isPinned).sorted { $0.pinnedAt! > $1.pinnedAt! }
    }

    var body: some View {
        content
            .navigationTitle("Scripts")
            .searchable(text: $query, prompt: Text("Search scripts"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showingSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    addMenu
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: TextImporter.types, onCompletion: importFile)
            .sheet(isPresented: $showingSettings) { SettingsView() }
            #if DEBUG
            .task { showingSettings = ProcessInfo.processInfo.environment["SCREEN"]?.hasPrefix("settings") == true }
            #endif
            .confirmationDialog("Delete this script?", isPresented: $pendingDelete.isPresent(), titleVisibility: .visible, presenting: pendingDelete) { script in
                Button("Delete Script and \(script.takes.count) Takes", role: .destructive) { model.delete(script.id) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("The script and its takes are removed from this iPhone. Takes saved to Photos stay there.")
            }
            .errorAlert("Couldn't Import the File", message: $importError)
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoaded && model.scripts.isEmpty {
            ContentUnavailableView {
                Label("No Scripts Yet", systemImage: "text.quote")
            } description: {
                Text("Write a script, paste one, or import a text file.")
            } actions: {
                Button("New Script", action: newScript)
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(.black)
                Button("Paste from Clipboard", action: paste)
            }
        } else if !query.isEmpty && filtered.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            List {
                if pinned.isEmpty {
                    rows(filtered)
                } else {
                    Section("Pinned") { rows(pinned) }
                    Section("Scripts") { rows(filtered.filter { !$0.isPinned }) }
                }
            }
            .listStyle(.plain)
            .animation(.default, value: pinned.map(\.id))
        }
    }

    private func rows(_ scripts: [Script]) -> some View {
        ForEach(scripts) { script in
            NavigationLink(value: script.id) {
                ScriptRow(script: script, wordsPerMinute: model.settings.wordsPerMinute)
            }
            .swipeActions(edge: .leading) { pinButton(script) }
            .swipeActions { deleteButton(script); duplicateButton(script) }
            .contextMenu { pinButton(script); duplicateButton(script); deleteButton(script) }
        }
    }

    private func pinButton(_ script: Script) -> some View {
        Button(script.isPinned ? "Unpin" : "Pin", systemImage: script.isPinned ? "pin.slash" : "pin") {
            model.togglePin(script.id)
        }
        .tint(.orange)
    }

    /// The app's white tint would otherwise turn the swipe button white on white.
    private func deleteButton(_ script: Script) -> some View {
        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = script }.tint(.red)
    }

    private func duplicateButton(_ script: Script) -> some View {
        Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicate(script.id) }.tint(.indigo)
    }

    private var addMenu: some View {
        Menu("New Script", systemImage: "plus") {
            Button("New Script", systemImage: "square.and.pencil", action: newScript)
            Button("Paste from Clipboard", systemImage: "doc.on.clipboard", action: paste)
            Button("Import File…", systemImage: "square.and.arrow.down") { importing = true }
        } primaryAction: {
            newScript()
        }
    }

    private func newScript() {
        open(model.createScript())
    }

    private func open(_ script: Script) {
        path.append(script.id)
    }

    private func paste() {
        if let script = model.createScriptFromClipboard() { open(script) }
    }

    private func importFile(_ result: Result<URL, Error>) {
        do {
            let imported = try TextImporter.read(try result.get())
            open(model.createScript(title: imported.title, body: imported.body))
        } catch {
            importError = error.localizedDescription
        }
    }
}

private struct ScriptRow: View {
    let script: Script
    let wordsPerMinute: Double
    @Environment(\.dynamicTypeSize) private var typeSize

    private var duration: TimeInterval {
        let text = ScriptText(script: script)
        return PaceModel.duration(of: text, wordsPerMinute: wordsPerMinute)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            GlowBar()
                .opacity(script.takes.isEmpty ? 0.35 : 1)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if script.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .accessibilityLabel("Pinned")
                    }
                    Text(script.displayTitle.isEmpty ? String(localized: "Untitled") : script.displayTitle)
                        .font(.headline)
                        .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                }
                if !script.body.isEmpty {
                    Text(preview)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                meta
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var preview: String {
        script.body
            .split(separator: "\n")
            .map { $0.replacing(ScriptText.pauseMarker, with: "").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && ScriptText.headingTitle($0) == nil }
            .joined(separator: " ")
    }

    private var meta: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Text(Duration.clock(duration))
                .monospacedDigit()
            if !script.takes.isEmpty {
                Label("\(script.takes.count)", systemImage: "video")
                    .accessibilityLabel("\(script.takes.count) takes")
            }
            if let best = script.bestTake {
                Text("Best take \(best.readFraction, format: .percent.precision(.fractionLength(0)))")
                    .foregroundStyle(best.readColor)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(script.modifiedAt, format: .relative(presentation: .named))
        }
        .labelStyle(.titleAndIcon)
    }
}
