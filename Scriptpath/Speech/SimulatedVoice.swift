import Foundation
import ScriptCore

/// Reads a script aloud as a recogniser would report it: volatile words, then a final every few words.
///
/// Drives the onboarding demo, and the prompter in Simulator where SpeechAnalyzer has no models.
enum SimulatedVoice {
    static func read(_ script: ScriptText, wordsPerMinute: Double, from start: Int = 0, adLibAfter: Int? = nil) -> AsyncStream<Recognized> {
        AsyncStream { continuation in
            let task = Task {
                let surface = script.words.map(script.surface(of:))
                let perWord = 60 / wordsPerMinute
                var clock: TimeInterval = 0
                var chunk: [String] = []
                var timed: [TimedWord] = []
                var index = start
                while index < surface.count, !Task.isCancelled {
                    if index == adLibAfter {
                        for word in ["so", "quick", "story", "this", "part", "is", "not", "in", "my", "notes", "at", "all"] {
                            try? await Task.sleep(for: .seconds(perWord))
                            clock += perWord
                            continuation.yield(Recognized(event: TranscriptEvent(words: [word], isFinal: true), words: []))
                        }
                    }
                    let duration = perWord * Double.random(in: 0.85...1.2)
                    try? await Task.sleep(for: .seconds(duration))
                    timed.append(TimedWord(text: surface[index], start: clock, end: clock + duration * 0.85))
                    clock += duration
                    chunk.append(surface[index])
                    let isFinal = chunk.count == 4 || script.pausesAfter.contains(index) || index == surface.count - 1
                    continuation.yield(Recognized(event: TranscriptEvent(words: chunk, isFinal: isFinal, start: clock, end: clock),
                                                  words: isFinal ? timed : []))
                    if isFinal {
                        chunk.removeAll()
                        timed.removeAll()
                    }
                    if script.pausesAfter.contains(index) {
                        try? await Task.sleep(for: .seconds(0.9))
                        clock += 0.9
                    }
                    index += 1
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
