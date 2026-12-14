import ScriptCore
import SwiftUI

struct StorageView: View {
    @Environment(AppModel.self) private var model
    @State private var takesSize: Int64?
    @State private var cacheSize: Int64?
    @State private var confirmingRemoval = false

    private var savedTakes: [Take] { model.scripts.flatMap(\.takes).filter(\.savedToPhotos) }

    var body: some View {
        Form {
            Section {
                LabeledContent("Takes", value: format(takesSize))
                LabeledContent("Cache", value: format(cacheSize))
            } footer: {
                Text("Scripts take almost no space. Takes are full-quality videos.")
            }

            Section {
                Button("Remove Takes Saved to Photos", role: .destructive) { confirmingRemoval = true }
                    .disabled(savedTakes.isEmpty)
            } footer: {
                Text("Frees space on this iPhone. The copies in Photos stay.")
            }

            Section {
                Button("Clear Cache") {
                    Task {
                        await DiskSpace.clearCaches()
                        await measure()
                    }
                }
                .disabled((cacheSize ?? 0) == 0)
            } footer: {
                Text("Copies made for sharing and other temporary files.")
            }
        }
        .navigationTitle("Storage")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: savedTakes.count) { await measure() }
        .confirmationDialog("Remove takes saved to Photos?", isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { model.deleteTakesSavedToPhotos() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They're removed from Scriptpath, with their trims and subtitles. The videos in Photos stay.")
        }
    }

    private func measure() async {
        takesSize = await DiskSpace.size(of: model.store.root)
        cacheSize = await DiskSpace.cacheSize()
    }

    private func format(_ bytes: Int64?) -> String {
        bytes.map { $0.formatted(.byteCount(style: .file)) } ?? "…"
    }
}

nonisolated enum DiskSpace {
    private static var caches: [URL] { [.temporaryDirectory, .cachesDirectory] }

    @concurrent static func size(of folder: URL) async -> Int64 { measure(folder) }

    @concurrent static func cacheSize() async -> Int64 { caches.map(measure).reduce(0, +) }

    @concurrent static func clearCaches() async {
        let manager = FileManager.default
        for folder in caches {
            for item in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
                try? manager.removeItem(at: item)
            }
        }
    }

    private static func measure(_ folder: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys)) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in files {
            guard let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? 0)
        }
        return total
    }
}
