import Foundation
import Observation
import ScriptCore
import UIKit

@Observable
final class AppModel {
    private(set) var scripts: [Script] = []
    private(set) var isLoaded = false
    var settings = PrompterSettings.load() {
        didSet { if settings != oldValue { settings.save() } }
    }

    let store = ScriptStore()
    @ObservationIgnored private var pendingSaves: [UUID: Task<Void, Never>] = [:]

    func load() async {
        guard !isLoaded else { return }
        scripts = await store.loadAll()
        isLoaded = true
    }

    func script(_ id: UUID) -> Script? {
        scripts.first { $0.id == id }
    }

    @discardableResult
    func createScript(title: String = "", body: String = "", languageIdentifier: String? = nil) -> Script {
        let script = Script(title: title, body: body, languageIdentifier: languageIdentifier)
        scripts.insert(script, at: 0)
        saveNow(script)
        return script
    }

    func createScriptFromClipboard() -> Script? {
        guard let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return createScript(body: text)
    }

    func duplicate(_ id: UUID) {
        guard let original = script(id) else { return }
        createScript(title: String(localized: "\(original.displayTitle) copy"), body: original.body,
                     languageIdentifier: original.languageIdentifier)
    }

    /// Pinning isn't an edit, so it leaves `modifiedAt` alone.
    func togglePin(_ id: UUID) {
        update(id, touch: false) { $0.pinnedAt = $0.isPinned ? nil : .now }
    }

    /// Edits are saved half a second after the last keystroke.
    func update(_ id: UUID, touch: Bool = true, _ change: (inout Script) -> Void) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        change(&scripts[index])
        if touch { scripts[index].modifiedAt = .now }
        let script = scripts[index]
        pendingSaves[id]?.cancel()
        pendingSaves[id] = Task { [store] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await store.save(script)
        }
    }

    /// Writes edits still waiting on the debounce, before the system can end the app.
    func savePending() {
        for (id, task) in pendingSaves {
            task.cancel()
            guard let script = scripts.first(where: { $0.id == id }) else { continue }
            saveNow(script)
        }
        pendingSaves.removeAll()
    }

    func delete(_ id: UUID) {
        pendingSaves[id]?.cancel()
        scripts.removeAll { $0.id == id }
        Task { [store] in await store.delete(id) }
    }

    func addTake(_ take: Take, timings: [TimedWord], to scriptID: UUID) {
        update(scriptID) { $0.takes.insert(take, at: 0) }
        Task { [store] in await store.saveTimings(timings, of: take, in: scriptID) }
    }

    func updateTake(_ takeID: UUID, in scriptID: UUID, _ change: (inout Take) -> Void) {
        update(scriptID) { script in
            guard let index = script.takes.firstIndex(where: { $0.id == takeID }) else { return }
            change(&script.takes[index])
        }
    }

    func deleteTake(_ take: Take, from scriptID: UUID) {
        update(scriptID) { $0.takes.removeAll { $0.id == take.id } }
        Task { [store] in await store.deleteFiles(of: take, in: scriptID) }
    }

    /// Frees space: takes already copied to Photos leave the app, their Photos copies stay.
    func deleteTakesSavedToPhotos() {
        for script in scripts {
            for take in script.takes where take.savedToPhotos { deleteTake(take, from: script.id) }
        }
    }

    private func saveNow(_ script: Script) {
        Task { [store] in await store.save(script) }
    }
}

#if DEBUG
extension AppModel {
    /// Sample library for screenshots and previews, enabled with the `-demo` launch argument.
    func loadDemo() {
        let now = Date.now
        scripts = DemoScripts.all.enumerated().map { index, item in
            var script = Script(title: item.title, body: item.body, createdAt: now.addingTimeInterval(Double(-index) * 86_400 * 1.5))
            script.takes = (0..<item.takes).map { n in
                Take(createdAt: script.createdAt.addingTimeInterval(Double(n) * 600), duration: 30 + Double(n * 17),
                     readFraction: [1, 0.82, 0.61, 0.22][n % 4], isStarred: n == 0)
            }
            return script
        }
        copyDemoMedia()
        isLoaded = true
    }

    /// Gives demo takes a playable video and thumbnail when sample files are in `Documents/demo-media`.
    private func copyDemoMedia() {
        let media = URL.documentsDirectory.appending(path: "demo-media")
        let files = FileManager.default
        guard files.fileExists(atPath: media.path) else { return }
        var index = 0
        for script in scripts {
            try? files.createDirectory(at: store.takesFolder(for: script.id), withIntermediateDirectories: true)
            let text = ScriptText(script.body, normalizer: Normalizer(locale: .current))
            let timings = text.words.enumerated().map { n, word in
                TimedWord(text: text.surface(of: word), start: 0.5 + Double(n) * 0.4, end: 0.8 + Double(n) * 0.4)
            }
            for take in script.takes {
                let sample = index % 3
                try? files.copyItem(at: media.appending(path: "take-\(sample).mov"), to: store.videoURL(of: take, in: script.id))
                try? files.copyItem(at: media.appending(path: "take-\(sample).jpg"), to: store.thumbnailURL(of: take, in: script.id))
                Task { [store] in await store.saveTimings(timings, of: take, in: script.id) }
                index += 1
            }
        }
    }
}
#endif
