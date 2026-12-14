import AVFoundation
import CoreMedia
import ScriptCore
import Speech

/// A recognised chunk with per-word timings, used for the cursor and later for subtitles.
struct Recognized: Sendable {
    var event: TranscriptEvent
    var words: [TimedWord]
}

enum SpeechAvailability: Equatable {
    case ready
    case needsDownload
    case unsupportedLanguage
}

/// On-device recognition with SpeechAnalyzer: SpeechTranscriber where the device has it,
/// DictationTranscriber otherwise.
actor SpeechSession {
    let locale: Locale
    private var analyzer: SpeechAnalyzer?
    private var resultsTask: Task<Void, Never>?
    private var feed: AudioFeed?

    init(locale: Locale) {
        self.locale = locale
    }

    static func availability(for locale: Locale) async -> SpeechAvailability {
        guard let module = await makeModule(for: locale) else { return .unsupportedLanguage }
        return await AssetInventory.status(forModules: [module]) == .installed ? .ready : .needsDownload
    }

    /// Speech calls the handler on a background queue: a closure inheriting main-actor isolation
    /// from the caller would trap on Swift 6's isolation check, hence nonisolated.
    nonisolated static func requestAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        let status = SFSpeechRecognizer.authorizationStatus()
        guard status == .notDetermined else { return status }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }

    /// Downloads the language model; progress is reported from 0 to 1.
    /// KVO reports progress on a background thread, which is why this is nonisolated.
    nonisolated static func install(for locale: Locale, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let module = await makeModule(for: locale),
              let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) else { return }
        let observation = request.progress.observe(\.fractionCompleted) { value, _ in progress(value.fractionCompleted) }
        defer { observation.invalidate() }
        try await request.downloadAndInstall()
    }

    /// Prepares the model and returns the feed to push audio into and the stream of results.
    /// `vocabulary` biases recognition toward the script's own words, names in particular.
    func start(vocabulary: [String]) async throws -> (AudioFeed, AsyncThrowingStream<Recognized, any Error>) {
        guard let module = await Self.makeModule(for: locale) else { throw SpeechError.unsupportedLanguage }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
            throw SpeechError.unsupportedLanguage
        }
        let analyzer = SpeechAnalyzer(modules: [module], options: .init(priority: .userInitiated, modelRetention: .whileInUse))
        let context = AnalysisContext()
        context.contextualStrings[.general] = Array(vocabulary.prefix(100))
        try await analyzer.setContext(context)
        try await analyzer.prepareToAnalyze(in: format)

        let feed = AudioFeed(targetFormat: format)
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: Recognized.self)
        let resultsTask = Task {
            do {
                if let transcriber = module as? SpeechTranscriber {
                    for try await result in transcriber.results {
                        continuation.yield(Self.recognized(text: result.text, range: result.range, isFinal: result.isFinal))
                    }
                } else if let dictation = module as? DictationTranscriber {
                    for try await result in dictation.results {
                        continuation.yield(Self.recognized(text: result.text, range: result.range, isFinal: result.isFinal))
                    }
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        do {
            try await analyzer.start(inputSequence: feed.inputs)
        } catch {
            resultsTask.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }
        self.resultsTask = resultsTask
        self.analyzer = analyzer
        self.feed = feed
        return (feed, stream)
    }

    func stop() async {
        feed?.finish()
        if let analyzer {
            // A recogniser that never drains would hold up saving the take and closing the screen.
            let drained = await Self.completes(within: .seconds(3)) {
                do {
                    try await analyzer.finalizeAndFinishThroughEndOfInput()
                    return true
                } catch {
                    return false
                }
            }
            if !drained { await analyzer.cancelAndFinishNow() }
        }
        if let resultsTask, await !Self.completes(within: .seconds(1), { await resultsTask.value; return true }) {
            resultsTask.cancel()
        }
        resultsTask = nil
        analyzer = nil
        feed = nil
    }

    /// False when `work` fails or is still running after `limit`; the work itself isn't awaited past that.
    private nonisolated static func completes(within limit: Duration, _ work: @escaping @Sendable () async -> Bool) async -> Bool {
        let (outcome, continuation) = AsyncStream.makeStream(of: Bool.self)
        let worker = Task { continuation.yield(await work()) }
        let timer = Task {
            try? await Task.sleep(for: limit)
            continuation.yield(false)
        }
        let result = await outcome.first { _ in true } ?? false
        worker.cancel()
        timer.cancel()
        continuation.finish()
        return result
    }

    private static func makeModule(for locale: Locale) async -> (any SpeechModule)? {
        if SpeechTranscriber.isAvailable, let supported = await supportedLocale(for: locale, in: SpeechTranscriber.self) {
            return SpeechTranscriber(locale: supported, transcriptionOptions: [],
                                     reportingOptions: [.volatileResults, .fastResults], attributeOptions: [.audioTimeRange])
        }
        if let supported = await supportedLocale(for: locale, in: DictationTranscriber.self) {
            // The presets leave out word times, which the take's trim and subtitles are built from.
            return DictationTranscriber(locale: supported, contentHints: [], transcriptionOptions: [],
                                        reportingOptions: [.volatileResults, .frequentFinalization], attributeOptions: [.audioTimeRange])
        }
        return nil
    }

    /// The user's own region often has no model (English in Sweden): then any region of the language
    /// in the same script, the language's default region first.
    private static func supportedLocale(for locale: Locale, in module: any LocaleDependentSpeechModule.Type) async -> Locale? {
        if let equivalent = await module.supportedLocale(equivalentTo: locale) { return equivalent }
        let wanted = Locale.Language(identifier: locale.language.maximalIdentifier)
        let sameLanguage = await module.supportedLocales.filter {
            let language = Locale.Language(identifier: $0.language.maximalIdentifier)
            return language.languageCode == wanted.languageCode && language.script == wanted.script
        }
        return sameLanguage.first { Locale.Language(identifier: $0.language.maximalIdentifier).region == wanted.region } ?? sameLanguage.first
    }

    private static func recognized(text: AttributedString, range: CMTimeRange, isFinal: Bool) -> Recognized {
        var words: [TimedWord] = []
        for run in text.runs {
            guard let time = run.audioTimeRange else { continue }
            let piece = String(text[run.range].characters).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !piece.isEmpty else { continue }
            words.append(TimedWord(text: piece, start: time.start.seconds, end: time.end.seconds))
        }
        let spoken = ScriptText.spokenWords(String(text.characters))
        let event = TranscriptEvent(words: spoken, isFinal: isFinal, start: range.start.seconds, end: range.end.seconds)
        return Recognized(event: event, words: words)
    }
}

enum SpeechError: LocalizedError {
    case unsupportedLanguage

    var errorDescription: String? {
        String(localized: "Voice scrolling isn't available for this language on this iPhone.")
    }
}
