import Foundation
import Testing
@testable import ScriptCore

@Suite struct ScriptTests {
    @Test func displayTitlePrefersTheTrimmedTitle() {
        let script = Script(title: "  My video \n", body: "# Hook\nignored")
        #expect(script.displayTitle == "My video")
    }

    @Test func displayTitleFallsBackToTheFirstLineWithoutHeadingMarks() {
        #expect(Script(body: "\n\n## Hook line\nmore text").displayTitle == "Hook line")
        #expect(Script(title: "   ", body: "Plain first line\nsecond").displayTitle == "Plain first line")
        #expect(Script(body: "###").displayTitle == "")
        #expect(Script().displayTitle == "")
    }

    @Test func scriptSavedBeforePinningDecodesUnpinned() throws {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Script(body: "Hi"))) as? [String: Any])
        json["pinnedAt"] = nil
        let script = try JSONDecoder().decode(Script.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(script.body == "Hi")
        #expect(!script.isPinned)
    }

    @Test func trimToSpeechKeepsABreathAroundTheWordsWithinTheTake() {
        var take = Take(duration: 10, readFraction: 1)
        take.trimToSpeech(from: 2, to: 8)
        #expect(take.trimStart == 1.6)
        #expect(take.trimEnd == 8.6)
        take.trimToSpeech(from: 0.1, to: 9.9)
        #expect(take.trimStart == 0)
        #expect(take.trimEnd == 10)
    }

    @Test func cuttingOutTheMiddleKeepsTwoPiecesAndTheirLength() {
        var take = Take(duration: 10, readFraction: 1, trimStart: 1, trimEnd: 9)
        take.splitSegment(at: 4, minimum: 0.3)
        take.splitSegment(at: 6, minimum: 0.3)
        #expect(take.segments == [ClipRange(start: 1, end: 4), ClipRange(start: 4, end: 6), ClipRange(start: 6, end: 9)])
        #expect(take.keptRanges == [ClipRange(start: 1, end: 9)])
        take.removeSegment(at: 1)
        #expect(take.keptRanges == [ClipRange(start: 1, end: 4), ClipRange(start: 6, end: 9)])
        #expect(take.trimmedDuration == 6)
        #expect(take.trimStart == 1 && take.trimEnd == 9)
    }

    @Test func splitRefusesPiecesShorterThanTheMinimumAndTheLastPieceStays() {
        var take = Take(duration: 10, readFraction: 1)
        take.splitSegment(at: 0.2, minimum: 0.3)
        #expect(take.segments.count == 1)
        take.removeSegment(at: 0)
        #expect(take.segments == [ClipRange(start: 0, end: 10)])
    }

    @Test func takesSavedBeforePiecesDecodeAsOnePiece() throws {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Take(duration: 10, readFraction: 1, trimStart: 2, trimEnd: 7))) as? [String: Any])
        json["savedSegments"] = nil
        let take = try JSONDecoder().decode(Take.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(take.segments == [ClipRange(start: 2, end: 7)])
    }

    @Test func bestTakeIsNilWithoutTakes() {
        #expect(Script().bestTake == nil)
    }

    @Test func bestTakePrefersTheMostReadTake() {
        let short = Take(duration: 10, readFraction: 0.4)
        let long = Take(duration: 10, readFraction: 0.9)
        #expect(Script(takes: [long, short]).bestTake == long)
        #expect(Script(takes: [short, long]).bestTake == long)
    }

    @Test func bestTakePrefersStarredOverMoreRead() {
        let starred = Take(duration: 10, readFraction: 0.2, isStarred: true)
        let better = Take(duration: 10, readFraction: 1)
        #expect(Script(takes: [starred, better]).bestTake == starred)
        let starredMore = Take(duration: 10, readFraction: 0.8, isStarred: true)
        #expect(Script(takes: [starred, starredMore, better]).bestTake == starredMore)
    }
}
