import Foundation
import Testing
@testable import ScriptCore

@Suite struct PaceModelTests {
    @Test func durationCountsPauses() {
        let text = ScriptText(sample, normalizer: english)
        #expect(text.words.count == 41)
        // 41 words at 2.5 words per second, plus one second for the pause mark.
        #expect(abs(PaceModel.duration(of: text, wordsPerMinute: 150) - 17.4) < 1e-9)
    }

    @Test func pacePredictsLead() {
        var pace = PaceModel()
        #expect(pace.wordsPerMinute == 150)
        #expect(pace.leadWords == 4)
        for second in 0...6 {
            pace.record(cursor: second * 3, at: TimeInterval(second))
        }
        #expect(abs(pace.wordsPerMinute - 174.9579) < 1e-6)
        #expect(pace.leadWords == 5)
    }

    @Test func leadWordsStaysBetweenTwoAndSix() {
        #expect(PaceModel(wordsPerMinute: 70).leadWords == 2)
        #expect(PaceModel(wordsPerMinute: 260).leadWords == 6)
    }

    @Test func recordClampsToRange() {
        var fast = PaceModel()
        fast.record(cursor: 0, at: 0)
        fast.record(cursor: 1000, at: 2)
        #expect(fast.wordsPerMinute == 260)

        var slow = PaceModel(wordsPerMinute: 70)
        slow.record(cursor: 0, at: 0)
        slow.record(cursor: 1, at: 2)
        #expect(slow.wordsPerMinute == 70)
    }

    @Test func recordNeedsMoreThanOneAndAHalfSeconds() {
        var pace = PaceModel()
        pace.record(cursor: 0, at: 0)
        pace.record(cursor: 10, at: 1.5)
        #expect(pace.wordsPerMinute == 150)
        pace.record(cursor: 10, at: 2)
        #expect(abs(pace.wordsPerMinute - 195) < 1e-9)
    }

    @Test func recordIgnoresSamplesOlderThanSixSeconds() {
        var pace = PaceModel()
        pace.record(cursor: 0, at: 0)
        pace.record(cursor: 50, at: 10)
        #expect(pace.wordsPerMinute == 150)
        pace.record(cursor: 56, at: 12)
        #expect(abs(pace.wordsPerMinute - 159) < 1e-9)
    }

    @Test func recordIgnoresStandingStill() {
        var pace = PaceModel()
        pace.record(cursor: 5, at: 0)
        pace.record(cursor: 5, at: 3)
        #expect(pace.wordsPerMinute == 150)
    }
}
