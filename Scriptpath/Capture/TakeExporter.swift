import AVFoundation
import CoreTransferable
import Photos
import ScriptCore
import UIKit
import UniformTypeIdentifiers

nonisolated enum TakeExporter {
    fileprivate static let sharedPrefix = "Scriptpath-"

    /// A fresh name in the temporary folder that `removeSharedCopies()` will clean up.
    fileprivate static func sharedURL(_ suffix: String = "", directoryHint: URL.DirectoryHint = .inferFromPath) -> URL {
        URL.temporaryDirectory.appending(path: "\(sharedPrefix)\(UUID().uuidString.prefix(8))\(suffix)", directoryHint: directoryHint)
    }

    /// Joins the kept pieces without re-encoding, so it takes seconds and loses no quality.
    static func trimmed(_ source: URL, keeping ranges: [ClipRange], duration: TimeInterval) async throws -> URL {
        guard ranges.count > 1 || ranges.contains(where: { $0.start > 0.05 || duration - $0.end > 0.05 }) else { return source }
        let asset = AVURLAsset(url: source)
        let composition = AVMutableComposition()
        var cursor = CMTime.zero
        for range in ranges {
            let piece = CMTimeRange(start: CMTime(seconds: range.start, preferredTimescale: 600),
                                    end: CMTime(seconds: range.end, preferredTimescale: 600))
            try await composition.insertTimeRange(piece, of: asset, at: cursor)
            cursor = CMTimeAdd(cursor, piece.duration)
        }
        // Takes recorded before frames were turned upright carry their rotation as a track transform.
        if let source = try await asset.loadTracks(withMediaType: .video).first,
           let target = composition.tracks(withMediaType: .video).first {
            target.preferredTransform = try await source.load(.preferredTransform)
        }
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let output = sharedURL(".mov")
        try await session.export(to: output, as: .mov)
        return output
    }

    /// Files handed to the share sheet can't be removed when it closes, so they go on next launch.
    static func removeSharedCopies() {
        let folder = URL.temporaryDirectory
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix(sharedPrefix) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func saveToPhotos(_ url: URL) async throws {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else {
            throw ExportError.photosDenied
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
        }
    }

    private static func generator(for video: URL, maxSize: CGSize) -> AVAssetImageGenerator {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = maxSize
        return generator
    }

    static func frame(of video: URL, at seconds: TimeInterval, maxSize: CGSize) async -> UIImage? {
        let generator = generator(for: video, maxSize: maxSize)
        guard let (image, _) = try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Evenly spaced small frames for the trim timeline; approximate times keep it fast.
    static func filmstrip(of video: URL, duration: TimeInterval, count: Int) async -> [UIImage] {
        let generator = generator(for: video, maxSize: CGSize(width: 160, height: 160))
        let tolerance = CMTime(seconds: duration / Double(count) / 2, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        var frames: [UIImage] = []
        for index in 0..<count {
            let time = CMTime(seconds: duration * (Double(index) + 0.5) / Double(count), preferredTimescale: 600)
            guard let (image, _) = try? await generator.image(at: time) else { continue }
            frames.append(UIImage(cgImage: image))
        }
        return frames
    }

    static func writeThumbnail(of video: URL, to url: URL) async {
        guard let data = await frame(of: video, at: 1, maxSize: CGSize(width: 640, height: 640))?.jpegData(compressionQuality: 0.7) else { return }
        try? data.write(to: url, options: .atomic)
    }

    enum ExportError: LocalizedError {
        case photosDenied

        var errorDescription: String? {
            String(localized: "Scriptpath can't add videos to Photos. Allow it in Settings.")
        }
    }
}

/// A take as a shareable file: cut only when the share sheet asks for it.
struct ShareableTake: Transferable {
    let source: URL
    let ranges: [ClipRange]
    let duration: TimeInterval

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .quickTimeMovie) { take in
            SentTransferredFile(try await TakeExporter.trimmed(take.source, keeping: take.ranges, duration: take.duration))
        }
    }
}

/// The take's subtitles as an `.srt` file, timed to the current cut.
struct ShareableSubtitles: Transferable {
    let words: [TimedWord]
    let ranges: [ClipRange]
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { subtitles in
            let folder = TakeExporter.sharedURL(directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: "\(subtitles.name).srt")
            try Subtitles.srt(from: subtitles.words, keeping: subtitles.ranges).write(to: file, atomically: true, encoding: .utf8)
            return SentTransferredFile(file)
        }
    }
}
