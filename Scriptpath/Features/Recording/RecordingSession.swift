import AVFoundation
import ScriptCore
import SwiftUI

/// One visit to the recording screen: camera and recogniser setup, the countdown, the take itself and saving it.
@Observable
final class RecordingSession {
    enum Phase: Equatable {
        case preparing, ready, recording, saving
        case blocked(String)
    }

    let engine: PrompterEngine
    let capture = CaptureController()
    private(set) var phase = Phase.preparing
    private(set) var countdown: Int?
    private(set) var startedAt: Date?

    private let model: AppModel
    private let scriptID: UUID
    private let onFinish: (Take?) -> Void
    private var takeID = UUID()
    private var isClosed = false
    private var feed: AudioFeed?
    private var prepareTask: Task<Void, Never>?
    /// Set from the Record tap until the take is running, so a second tap or Close can't race it.
    private var isStarting = false

    init(script: Script, startWord: Int, model: AppModel, onFinish: @escaping (Take?) -> Void) {
        engine = PrompterEngine(script: script, settings: model.settings)
        if startWord > 0 { engine.jump(to: startWord) }
        self.model = model
        scriptID = script.id
        self.onFinish = onFinish
    }

    private var settings: PrompterSettings { model.settings }

    private var videoURL: URL {
        model.store.videoURL(of: Take(id: takeID, duration: 0, readFraction: 0), in: scriptID)
    }

    func prepare() async {
        if CaptureController.isCameraAvailable {
            do {
                try await CaptureController.requestAccess()
                guard !isClosed else { return }
                try await capture.configure(quality: settings.quality)
                // Closed while the session was starting: tearDown's stop may have run first.
                guard !isClosed else { capture.stopSession(); return }
            } catch {
                phase = .blocked(error.localizedDescription)
                return
            }
        }
        feed = await engine.prepare()
        guard !isClosed else { return }
        phase = .ready
        #if DEBUG
        if ProcessInfo.processInfo.environment["SCREEN"] == "record" { await record() }
        #endif
    }

    func record() async {
        guard phase == .ready, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        // Voice chosen just before: the take needs the recogniser's feed, so wait for it to load.
        await prepareTask?.value
        if settings.countdown {
            for value in stride(from: 3, through: 1, by: -1) {
                countdown = value
                try? await Task.sleep(for: .seconds(1))
            }
            countdown = nil
        }
        guard !isClosed, phase == .ready else { return }
        takeID = UUID()
        if CaptureController.isCameraAvailable {
            do {
                try FileManager.default.createDirectory(at: model.store.takesFolder(for: scriptID), withIntermediateDirectories: true)
                // Speed or Manual chosen after Voice loaded: the recogniser stays ready but hears nothing.
                try await capture.startRecording(to: videoURL, feed: engine.mode == .voice ? feed : nil)
                // Closed while the writer was starting: nothing would ever finish this file.
                guard !isClosed else {
                    _ = await capture.stopRecording()
                    try? FileManager.default.removeItem(at: videoURL)
                    return
                }
            } catch {
                phase = .blocked(String(localized: "Recording couldn't start. Check that your iPhone has free space."))
                return
            }
        }
        startedAt = .now
        phase = .recording
        engine.start()
    }

    func stop() async {
        guard phase == .recording else { return }
        phase = .saving
        // The file closes first so the take doesn't run on while recognition finishes.
        var duration = await capture.stopRecording()
        capture.stopSession()
        await engine.stop()
        // The writer failed to close (the disk filled up), but the fragmented file plays up to its last fragment.
        let recovered = duration == nil && FileManager.default.fileExists(atPath: videoURL.path(percentEncoded: false))
        if recovered { duration = try? await AVURLAsset(url: videoURL).load(.duration).seconds }
        guard let duration, duration > 0.5 else {
            if duration != nil { try? FileManager.default.removeItem(at: videoURL) }
            onFinish(nil)
            return
        }
        var take = Take(id: takeID, duration: duration, readFraction: engine.progress, isRecovered: recovered)
        if settings.autoTrim, let first = engine.firstSpoken, let last = engine.lastSpoken {
            take.trimToSpeech(from: first, to: last)
        }
        await TakeExporter.writeThumbnail(of: videoURL, to: model.store.thumbnailURL(of: take, in: scriptID))
        model.addTake(take, timings: engine.timings, to: scriptID)
        onFinish(take)
    }

    func close() async {
        if phase == .recording { await stop() } else { onFinish(nil) }
    }

    /// The screen went away: nothing may start after this, and whatever runs stops.
    func tearDown() {
        isClosed = true
        prepareTask?.cancel()
        capture.stopSession()
        Task { await engine.stop() }
    }

    func stopAfterReaderFinishes() async {
        guard engine.isFinished, phase == .recording, engine.mode != .manual else { return }
        if engine.mode == .voice {
            // A sign-off after the last line belongs to the take: stop once the reader goes quiet,
            // or after a while in a room too loud to tell.
            let finishedAt = Date.now
            var quietSince = Date.now
            while !Task.isCancelled, Date.now.timeIntervalSince(quietSince) < 1.5, Date.now.timeIntervalSince(finishedAt) < 15 {
                if engine.level > 0.3 { quietSince = .now }
                try? await Task.sleep(for: .milliseconds(100))
            }
        } else {
            try? await Task.sleep(for: .seconds(1.5))
        }
        guard !Task.isCancelled, phase == .recording else { return }
        await stop()
    }

    /// Choosing Voice before recording loads recognition, which the engine skips in other modes.
    func choose(_ mode: ScrollMode) {
        model.settings.mode = mode
        engine.mode = mode
        // One load at a time: a second would replace the first session while it keeps running.
        if mode == .voice, phase == .ready, feed == nil, prepareTask == nil {
            prepareTask = Task {
                feed = await engine.prepare()
                prepareTask = nil
            }
        }
    }
}
