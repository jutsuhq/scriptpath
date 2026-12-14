import AVFoundation
import Observation
import os
import ScriptCore

/// Moves the cursor through a script by voice, at a set speed, or not at all (manual).
@Observable
final class PrompterEngine {
    enum Signal: Equatable {
        case waiting, following, adLib, speed, manual

        var label: String {
            switch self {
            case .waiting: String(localized: "Listening")
            case .following: String(localized: "Following")
            case .adLib: String(localized: "Off-script · waiting for you")
            case .speed: String(localized: "Speed")
            case .manual: String(localized: "Manual")
            }
        }
    }

    let text: ScriptText
    let locale: Locale
    private(set) var cursor = -1
    private(set) var signal = Signal.waiting
    private(set) var level: Float = 0
    private(set) var isRunning = false
    private(set) var notice: String?
    private(set) var modelProgress: Double?
    var mode: ScrollMode
    var wordsPerMinute: Double {
        didSet { pace = PaceModel(wordsPerMinute: wordsPerMinute) }
    }

    @ObservationIgnored private(set) var lastMove = Date.distantPast
    @ObservationIgnored private(set) var pace: PaceModel
    @ObservationIgnored private var aligner: Aligner
    @ObservationIgnored private var session: SpeechSession?
    @ObservationIgnored private var recognized: AsyncThrowingStream<Recognized, any Error>?
    @ObservationIgnored private var feed: AudioFeed?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var speedTask: Task<Void, Never>?
    @ObservationIgnored private var simulated = false
    @ObservationIgnored private var simulatedAdLib: Int?
    @ObservationIgnored private(set) var timings: [TimedWord] = []
    @ObservationIgnored private(set) var firstSpoken: TimeInterval?
    @ObservationIgnored private(set) var lastSpoken: TimeInterval?

    private nonisolated static let log = Logger.scriptpath("Prompter")

    init(script: Script, settings: PrompterSettings) {
        locale = SpeechLanguages.locale(for: script)
        let normalizer = Normalizer(locale: locale)
        text = ScriptText(script.body, normalizer: normalizer)
        aligner = Aligner(script: text, normalizer: normalizer)
        mode = settings.mode
        wordsPerMinute = settings.wordsPerMinute
        pace = PaceModel(wordsPerMinute: settings.wordsPerMinute)
    }

    var progress: Double { text.words.isEmpty ? 0 : Double(cursor + 1) / Double(text.words.count) }
    var isFinished: Bool { !text.words.isEmpty && cursor >= text.words.count - 1 }

    // MARK: Voice

    /// Gets recognition ready and returns the feed to push audio into; nil means no live audio is needed.
    /// Falls back to Speed with a notice when the language or permission isn't there.
    func prepare() async -> AudioFeed? {
        guard mode == .voice else { return nil }
        #if targetEnvironment(simulator)
        simulated = true
        return nil
        #else
        simulated = false
        // Language before permission: an unsupported language never shows a prompt it can't use.
        guard await installModel(), !Task.isCancelled else { return nil }
        _ = await SpeechSession.requestAuthorization()
        guard !Task.isCancelled else { return nil }
        return await startSession()
        #endif
    }

    #if !targetEnvironment(simulator)
    /// True once the recogniser for the script's language is on the device; false after falling back to Speed.
    private func installModel() async -> Bool {
        let availability = await SpeechSession.availability(for: locale)
        guard !Task.isCancelled else { return false }
        switch availability {
        case .ready:
            return true
        case .unsupportedLanguage:
            fallBackToSpeed(String(localized: "Voice scrolling isn't available for this language, so the script scrolls at your set speed."))
            return false
        case .needsDownload:
            modelProgress = 0
            defer { modelProgress = nil }
            do {
                try await SpeechSession.install(for: locale) { [weak self] value in
                    // A late update must not bring the capsule back after the download ends.
                    Task { @MainActor in if self?.modelProgress != nil { self?.modelProgress = value } }
                }
                return true
            } catch {
                guard !Task.isCancelled else { return false }
                fallBackToSpeed(String(localized: "The voice model couldn't download, so the script scrolls at your set speed."))
                return false
            }
        }
    }

    private func startSession() async -> AudioFeed? {
        let session = SpeechSession(locale: locale)
        do {
            let (feed, stream) = try await session.start(vocabulary: vocabulary)
            // The screen closed while the model loaded; nothing will ever read this session.
            guard !Task.isCancelled else {
                await session.stop()
                return nil
            }
            self.session = session
            self.feed = feed
            self.recognized = stream
            return feed
        } catch {
            guard !Task.isCancelled else { return nil }
            Self.log.error("Speech session failed to start: \(error)")
            fallBackToSpeed(error.localizedDescription)
            return nil
        }
    }
    #endif

    /// Words the recogniser is least likely to know: names first, then long words. Only the first
    /// 100 are used, and a capital that starts a sentence says nothing about the word.
    private var vocabulary: [String] {
        var seen = Set<String>()
        var names: [String] = [], long: [String] = []
        for (index, word) in text.words.enumerated() {
            let surface = text.surface(of: word)
            let isName = index != word.sentenceStart && surface.first?.isUppercase == true
            guard isName || surface.count > 6, seen.insert(word.key).inserted else { continue }
            if isName { names.append(surface) } else { long.append(surface) }
        }
        return names + long
    }

    /// The onboarding demo reads with a simulated voice on every device.
    /// `adLibAfter` makes the voice go off-script once, before that word.
    func prepareSimulated(adLibAfter: Int? = nil) {
        simulated = true
        simulatedAdLib = adLibAfter
    }

    private func fallBackToSpeed(_ message: String) {
        mode = .speed
        notice = message
    }

    func dismissNotice() { notice = nil }

    // MARK: Running

    func start() {
        guard !isRunning else { return }
        isRunning = true
        switch mode {
        case .voice:
            signal = .waiting
            if simulated {
                listenSimulated(from: cursor + 1)
            } else if let recognized {
                listen(to: recognized)
                meterLevel()
            }
        case .speed:
            signal = .speed
            runSpeed()
        case .manual:
            signal = .manual
        }
    }

    func stop() async {
        isRunning = false
        cancelTasks()
        level = 0
        await session?.stop()
        session = nil
        feed = nil
        recognized = nil
    }

    /// Restarts reading from `word`: a tap on a line, a drag, or "back to section".
    func jump(to word: Int) {
        let target = min(max(0, word), max(0, text.words.count - 1))
        // The simulated voice restarts its clock at the target, so its times can't be compared.
        aligner.jump(to: target, audioTime: simulated ? nil : feed?.audioTime)
        cursor = target - 1
        lastMove = .now
        pace.reset()
        if simulated, isRunning, mode == .voice {
            cancelTasks()
            listenSimulated(from: target)
        }
        // The speed loop ends at the last word; a jump back from there starts it again.
        if isRunning, mode == .speed { runSpeed() }
        if mode == .voice { signal = .waiting }
    }

    func backToSection() {
        jump(to: text.previousSectionStart(from: max(0, cursor)))
    }

    /// In Manual mode the scroll position is the cursor.
    func manualPosition(_ word: Int) {
        guard mode == .manual else { return }
        cursor = word - 1
    }

    private func cancelTasks() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        speedTask?.cancel()
        speedTask = nil
    }

    private func listenSimulated(from word: Int) {
        listen(to: SimulatedVoice.read(text, wordsPerMinute: wordsPerMinute, from: word, adLibAfter: simulatedAdLib))
        meterLevel()
    }

    /// The simulated voice ends at the last word; the recogniser's results end only on `stop()`,
    /// so a stream from it that ends earlier is a failure too. Internal so tests can stand in for the recogniser.
    func listen<Stream: AsyncSequence & Sendable>(to stream: Stream) where Stream.Element == Recognized {
        let endsOnlyOnStop = !simulated
        tasks.append(Task { [weak self] in
            do {
                for try await item in stream {
                    guard let self, !Task.isCancelled else { return }
                    self.handle(item)
                }
                guard endsOnlyOnStop, let self, !Task.isCancelled, self.isRunning else { return }
                self.recognitionFailed(message: String(localized: "Voice recognition stopped, so the script scrolls at your set speed."))
            } catch {
                guard let self, !Task.isCancelled else { return }
                Self.log.error("Recognition failed: \(error)")
                self.recognitionFailed(message: error.localizedDescription)
            }
        })
    }

    /// The recogniser died mid-take: keep the script moving at the set speed instead of hanging on "Listening".
    private func recognitionFailed(message: String) {
        fallBackToSpeed(message)
        let failed = session
        session = nil
        recognized = nil
        Task { await failed?.stop() }
        guard isRunning else { return }
        signal = .speed
        runSpeed()
    }

    private func handle(_ item: Recognized) {
        let update = aligner.ingest(item.event)
        if update.moved {
            cursor = update.cursor
            lastMove = .now
            pace.record(cursor: cursor, at: Date.now.timeIntervalSinceReferenceDate)
        }
        switch update.status {
        case .waiting: signal = .waiting
        case .following: signal = .following
        case .adLib: signal = .adLib
        }
        guard item.event.isFinal, !item.event.words.isEmpty else { return }
        timings.append(contentsOf: item.words)
        let start = item.words.first?.start ?? item.event.start
        let end = item.words.last?.end ?? item.event.end
        // Speech after the last line is a sign-off and belongs to the take, matched or not.
        if update.status == .following || (isFinished && firstSpoken != nil) {
            if firstSpoken == nil { firstSpoken = start }
            lastSpoken = end
        }
    }

    private func meterLevel() {
        tasks.append(Task { [weak self] in
            var phase = 0.0
            while !Task.isCancelled, let self {
                if let feed = self.feed {
                    self.level = feed.level
                } else {
                    // The simulated voice has no audio; give the glow a speaking rhythm.
                    phase += 0.35
                    let speaking = Date.now.timeIntervalSince(self.lastMove) < 0.8
                    self.level = speaking ? Float(0.45 + 0.3 * sin(phase) * sin(phase * 0.37)) : 0.05
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        })
    }

    private func runSpeed() {
        speedTask?.cancel()
        speedTask = Task { [weak self] in
            while !Task.isCancelled, let self, self.cursor < self.text.words.count - 1 {
                // The `||` breath comes before the next word, so a jump that lands on a pause keeps it.
                let pause = self.text.pausesAfter.contains(self.cursor) ? 1.0 : 0
                do { try await Task.sleep(for: .seconds(pause + 60 / self.wordsPerMinute)) } catch { return }
                self.cursor += 1
                self.lastMove = .now
            }
        }
    }
}
