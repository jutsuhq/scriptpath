import Foundation
import Testing
@testable import ScriptCore

@Suite struct ScriptTextTests {
    @Test func headingNeedsASpaceAfterTheMarker() {
        let text = ScriptText("#1 mistake people make.\n## Body\n#\nSecond line.", normalizer: english)
        #expect(text.sections.map(\.title) == ["Body", ""])
        #expect(text.words.prefix(2).map(\.key) == ["one", "mistake"])
        #expect(Script(body: "#hashtag first").displayTitle == "#hashtag first")
    }

    @Test func parsesSectionsPausesAndSentences() {
        let text = ScriptText(sample, normalizer: english)
        #expect(text.sections.map(\.title) == ["Hook", "Body"])
        #expect(text.words.first?.key == "most")
        #expect(!text.words.contains { $0.key == "hook" })
        let that = text.words.firstIndex { $0.key == "that" }!
        #expect(text.pausesAfter == [that])
        let first = text.words.firstIndex { $0.key == "first" }!
        #expect(text.sections[1].firstWord == first)
        #expect(text.words[first + 2].sentenceStart == first)
    }

    @Test func bracketedNotesAreShownButNotSpoken() {
        let text = ScriptText("Hi [smile, look up] there [unclosed", normalizer: english)
        #expect(text.words.map(\.key) == ["hi", "there", "unclosed"])
        #expect(text.noteRanges == [NSRange(location: 3, length: 16)])
    }

    @Test func emphasisIsSpokenAndShown() {
        let text = ScriptText("This is *really* simple, 5 * 3 * 2", normalizer: english)
        #expect(text.words.map(\.key) == ["this", "is", "really", "simple", "five", "three", "two"])
        #expect(text.emphasisRanges == [NSRange(location: 8, length: 8)])
    }

    @Test func wordIndexAtOffset() {
        let text = ScriptText("one two three", normalizer: english)
        #expect(text.wordIndex(atOffset: 0) == 0)
        #expect(text.wordIndex(atOffset: 5) == 1)
        #expect(text.wordIndex(atOffset: 100) == 2)
    }

    @Test func surfaceKeepsCaseAndPunctuationOutsideTheWord() {
        let text = ScriptText("Hello, World!", normalizer: english)
        #expect(text.words.map(text.surface(of:)) == ["Hello", "World"])
    }

    @Test func previousSectionStartGoesBackFromTheFirstWordsOfASection() {
        let text = ScriptText("# A\none two three four five six\n# B\nseven eight nine ten eleven\n# C", normalizer: english)
        #expect(text.sections.map(\.firstWord) == [0, 6, 11])
        #expect(text.words.count == 11)
        // Within the first three words of a section, back goes to the section before it.
        #expect(text.previousSectionStart(from: 6) == 0)
        #expect(text.previousSectionStart(from: 9) == 0)
        // Further in, "back" restarts the current section.
        #expect(text.previousSectionStart(from: 10) == 6)
    }

    @Test func sectionWordsAndDuration() {
        let text = ScriptText("# A\none two || three\n# B\nfour\n# C", normalizer: english)
        #expect(text.words(inSection: 0) == 0..<3)
        #expect(text.words(inSection: 1) == 3..<4)
        #expect(text.words(inSection: 2) == 4..<4)
        // 3 words at 60 wpm plus one pause.
        #expect(PaceModel.duration(of: text, words: text.words(inSection: 0), wordsPerMinute: 60) == 4)
    }

    @Test func previousSectionStartWithoutSectionsIsTheStart() {
        let text = ScriptText("one two three four five six", normalizer: english)
        #expect(text.previousSectionStart(from: 5) == 0)
    }
}
