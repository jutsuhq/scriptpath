import Testing
@testable import ScriptCore

@Suite struct SubtitlesTests {
    private func words(_ text: String, from start: Double = 0, step: Double = 0.4) -> [TimedWord] {
        text.split(separator: " ").enumerated().map { index, word in
            TimedWord(text: String(word), start: start + Double(index) * step, end: start + Double(index) * step + step * 0.8)
        }
    }

    @Test func sentenceEndClosesACue() {
        let cues = Subtitles.cues(from: words("Hi there. Welcome back"))
        #expect(cues.map(\.text) == ["Hi there.", "Welcome back"])
    }

    @Test func pauseClosesACue() {
        let cues = Subtitles.cues(from: words("first part") + words("second part", from: 3))
        #expect(cues.map(\.text) == ["first part", "second part"])
        #expect(cues[1].start == 3)
    }

    @Test func longRunsSplitByLengthAndDuration() {
        let byLength = Subtitles.cues(from: words("one two three four five six seven eight nine ten eleven"), maxDuration: 100)
        #expect(byLength.allSatisfy { $0.text.count <= 32 })
        #expect(byLength.count == 2)

        let byTime = Subtitles.cues(from: words("a b c d e f", step: 1), maxCharacters: 100, maxDuration: 3)
        #expect(byTime.map(\.text) == ["a b c", "d e f"])
    }

    @Test func trimShiftsTimesAndDropsWordsOutside() {
        let cues = Subtitles.cues(from: words("cut keep this cut", step: 1), start: 1, end: 3)
        #expect(cues.map(\.text) == ["keep this"])
        #expect(cues[0].start == 0)
        #expect(abs(cues[0].end - 1.8) < 0.001)
    }

    @Test func cutPiecesJoinAndWordsInTheGapDrop() {
        let cues = Subtitles.cues(from: words("one two gone three", step: 1), keeping: [ClipRange(start: 0, end: 2), ClipRange(start: 3, end: 4)], pause: 5)
        #expect(cues.map(\.text) == ["one two three"])
        #expect(abs(cues[0].end - 2.8) < 0.001)
    }

    @Test func unspacedScriptsJoinWithoutSpaces() {
        let cues = Subtitles.cues(from: [TimedWord(text: "今日は", start: 0, end: 0.5), TimedWord(text: "晴れ", start: 0.5, end: 1)])
        #expect(cues.map(\.text) == ["今日は晴れ"])
    }

    @Test func srtNumbersCuesWithSubRipTimestamps() {
        let srt = Subtitles.srt(from: [TimedWord(text: "Hello.", start: 3661.5, end: 3662.25), TimedWord(text: "Bye", start: 3663, end: 3663.4)])
        #expect(srt == "1\n01:01:01,500 --> 01:01:02,250\nHello.\n\n2\n01:01:03,000 --> 01:01:03,400\nBye\n")
    }
}
