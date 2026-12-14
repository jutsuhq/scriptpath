import AVFoundation
import ScriptCore
import os

/// Scripts and their takes on disk: `Scripts/<id>/script.json` and `Scripts/<id>/takes/<take>.mov`.
actor ScriptStore {
    let root = URL.applicationSupportDirectory.appending(path: "Scripts", directoryHint: .isDirectory)
    private static let log = Logger.scriptpath("Storage")
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    nonisolated func folder(for scriptID: UUID) -> URL {
        root.appending(path: scriptID.uuidString, directoryHint: .isDirectory)
    }

    nonisolated func takesFolder(for scriptID: UUID) -> URL {
        folder(for: scriptID).appending(path: "takes", directoryHint: .isDirectory)
    }

    nonisolated func videoURL(of take: Take, in scriptID: UUID) -> URL {
        takesFolder(for: scriptID).appending(path: take.fileName)
    }

    nonisolated func thumbnailURL(of take: Take, in scriptID: UUID) -> URL {
        takesFolder(for: scriptID).appending(path: "\(take.id.uuidString).jpg")
    }

    nonisolated func timingsURL(of take: Take, in scriptID: UUID) -> URL {
        takesFolder(for: scriptID).appending(path: take.timingsFileName)
    }

    /// Loads every script and adopts take files a crash left without a record.
    func loadAll() async -> [Script] {
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        var scripts: [Script] = []
        for folder in folders {
            let file = folder.appending(path: "script.json")
            guard let data = try? Data(contentsOf: file) else { continue }
            guard var script = try? decoder.decode(Script.self, from: data) else {
                Self.log.error("Undecodable \(file.path(percentEncoded: false)), kept as script.json.corrupt")
                try? manager.moveItem(at: file, to: folder.appending(path: "script.json.corrupt"))
                continue
            }
            if await adoptOrphanTakes(of: &script) { save(script) }
            scripts.append(script)
        }
        return scripts.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    private func adoptOrphanTakes(of script: inout Script) async -> Bool {
        let known = Set(script.takes.map(\.fileName))
        let files = (try? FileManager.default.contentsOfDirectory(at: takesFolder(for: script.id), includingPropertiesForKeys: nil)) ?? []
        var adopted = false
        for file in files where file.pathExtension == "mov" && !known.contains(file.lastPathComponent) {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  let duration = try? await AVURLAsset(url: file).load(.duration).seconds,
                  duration > 0.5 else { continue }
            script.takes.append(Take(id: id, duration: duration, readFraction: 0, isRecovered: true))
            adopted = true
        }
        return adopted
    }

    func save(_ script: Script) {
        let folder = folder(for: script.id)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try encoder.encode(script).write(to: folder.appending(path: "script.json"), options: .atomic)
        } catch {
            Self.log.error("Saving script \(script.id.uuidString) failed: \(error)")
            assertionFailure("Saving script failed: \(error)")
        }
    }

    func delete(_ scriptID: UUID) {
        try? FileManager.default.removeItem(at: folder(for: scriptID))
    }

    func deleteFiles(of take: Take, in scriptID: UUID) {
        try? FileManager.default.removeItem(at: videoURL(of: take, in: scriptID))
        try? FileManager.default.removeItem(at: thumbnailURL(of: take, in: scriptID))
        try? FileManager.default.removeItem(at: timingsURL(of: take, in: scriptID))
    }

    func timings(of take: Take, in scriptID: UUID) -> [TimedWord] {
        guard let data = try? Data(contentsOf: timingsURL(of: take, in: scriptID)) else { return [] }
        return (try? decoder.decode([TimedWord].self, from: data)) ?? []
    }

    func saveTimings(_ words: [TimedWord], of take: Take, in scriptID: UUID) {
        guard let data = try? encoder.encode(words) else { return }
        try? data.write(to: timingsURL(of: take, in: scriptID), options: .atomic)
    }
}
