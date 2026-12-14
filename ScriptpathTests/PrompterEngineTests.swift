import Foundation
import ScriptCore
import Testing
@testable import Scriptpath

private let sample = """
# Hook
Most people quit filming because reading a script makes them sound like robots.
Today I will show you three ways to fix that. ||
# Body
First, write the way you talk. Short sentences win.
Second, look at the lens, not at the words.
"""

/// 6000 words a minute: the simulated voice and the speed loop cover the sample in well under a second.
private func makeEngine(_ mode: ScrollMode, wordsPerMinute: Double = 6000) -> PrompterEngine {
    var settings = PrompterSettings()
    settings.mode = mode
    settings.wordsPerMinute = wordsPerMinute
    return PrompterEngine(script: Script(body: sample, languageIdentifier: "en-US"), settings: settings)
}

/// The engine works in main-actor tasks, so the test yields between checks to let them run.
private func eventually(within seconds: TimeInterval = 5, _ condition: () -> Bool) async -> Bool {
    let deadline = Date.now.addingTimeInterval(seconds)
    while !condition() {
        guard Date.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

private struct RecogniserCrashed: Error {}

struct PrompterEngineTests {
    @Test func voiceFollowsTheReaderToTheLastWord() async throws {
        let engine = makeEngine(.voice)
        engine.prepareSimulated()
        engine.start()

        #expect(await eventually { engine.isFinished })
        #expect(engine.signal == .following)
        #expect(engine.timings.count == engine.text.words.count)
        let first = try #require(engine.firstSpoken)
        let last = try #require(engine.lastSpoken)
        #expect(first < last)
        await engine.stop()
    }

    @Test func voiceWaitsWhileTheReaderGoesOffScriptThenFollowsAgain() async {
        let engine = makeEngine(.voice)
        engine.prepareSimulated(adLibAfter: 5)
        engine.start()

        #expect(await eventually { engine.signal == .adLib })
        #expect(engine.cursor < 5)
        #expect(await eventually { engine.isFinished })
        await engine.stop()
    }

    @Test(arguments: [false, true])
    func aRecogniserThatDiesMidTakeFallsBackToSpeed(throwing: Bool) async {
        let engine = makeEngine(.voice)
        engine.start()
        let (stream, continuation) = AsyncThrowingStream<Recognized, any Error>.makeStream()
        engine.listen(to: stream)
        if throwing { continuation.finish(throwing: RecogniserCrashed()) } else { continuation.finish() }

        #expect(await eventually { engine.signal == .speed })
        #expect(engine.mode == .speed)
        #expect(engine.notice != nil)
        #expect(await eventually { engine.isFinished })
        await engine.stop()
    }

    @Test func speedRunsToTheEndAndAJumpBackStartsItAgain() async {
        let engine = makeEngine(.speed)
        engine.start()
        #expect(engine.signal == .speed)
        #expect(await eventually { engine.isFinished })

        engine.jump(to: 0)
        #expect(engine.cursor == -1)
        #expect(await eventually { engine.isFinished })
        await engine.stop()
    }

    @Test func jumpStaysInsideTheScript() {
        let engine = makeEngine(.manual)
        engine.jump(to: 10_000)
        #expect(engine.cursor == engine.text.words.count - 2)
        engine.jump(to: -5)
        #expect(engine.cursor == -1)
    }

    @Test func backToSectionReturnsToTheStartOfTheSectionBeingRead() {
        let engine = makeEngine(.manual)
        let body = engine.text.sections[1].firstWord
        engine.manualPosition(body + 6)
        engine.backToSection()
        #expect(engine.cursor == body - 1)
    }
}
