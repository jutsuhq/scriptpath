import Foundation
import Testing
@testable import ScriptCore

private func aligner(_ text: String = sample) -> Aligner {
    Aligner(script: ScriptText(text, normalizer: english), normalizer: english)
}

/// Feeds words in chunks as a recogniser would: a volatile update per word, a final per chunk.
private func read(_ phrase: String, into aligner: inout Aligner, chunk: Int = 3) {
    let words = phrase.split(separator: " ").map(String.init)
    for start in stride(from: 0, to: words.count, by: chunk) {
        let part = Array(words[start..<min(words.count, start + chunk)])
        for n in 1...part.count {
            aligner.ingest(TranscriptEvent(words: Array(part.prefix(n)), isFinal: false))
        }
        aligner.ingest(TranscriptEvent(words: part, isFinal: true))
    }
}

@Suite struct AlignerTests {
    @Test func followsVerbatimReading() {
        var a = aligner()
        read("most people quit filming because reading a script", into: &a)
        #expect(a.script.words[a.cursor].key == "script")
        #expect(a.status == .following)

        var whole = aligner("short and sweet")
        read("short and sweet", into: &whole)
        #expect(whole.cursor == 2)
    }

    @Test func staysOnAdLibAndResumes() {
        var a = aligner()
        read("most people quit filming", into: &a)
        let before = a.cursor
        read("honestly this happened to me so many times", into: &a)
        #expect(a.cursor == before)
        #expect(a.status == .adLib)
        read("because reading a script makes them", into: &a)
        #expect(a.script.words[a.cursor].key == "them")
        #expect(a.status == .following)
    }

    @Test func toleratesSkippedWords() {
        var a = aligner()
        read("most people quit filming because", into: &a)
        read("a script makes them sound like robots", into: &a)
        #expect(a.script.words[a.cursor].key == "robots")
    }

    @Test func singleStrayWordDoesNotJumpFar() {
        var a = aligner()
        read("most people quit", into: &a)
        let before = a.cursor
        a.ingest(TranscriptEvent(words: ["second"], isFinal: true))
        #expect(a.cursor == before)
    }

    @Test func jumpsAheadWithEnoughEvidence() {
        var a = aligner()
        read("most people quit", into: &a)
        read("second look at the lens", into: &a, chunk: 5)
        #expect(a.script.words[a.cursor].key == "lens")
    }

    @Test func volatileResultsNeverMoveBack() {
        var a = aligner()
        read("most people quit filming because reading", into: &a)
        let before = a.cursor
        a.ingest(TranscriptEvent(words: ["most", "people", "quit", "filming"], isFinal: false))
        #expect(a.cursor == before)
    }

    @Test func rereadingGoesBackOnFinalResults() {
        var a = aligner()
        read("most people quit filming because reading a script makes them sound like robots today i will", into: &a)
        let ahead = a.cursor
        read("reading a script makes them", into: &a, chunk: 5)
        #expect(a.cursor < ahead)
        #expect(a.script.words[a.cursor].key == "them")
    }

    @Test func handlesRepeatedPhrasesNearCursor() {
        var a = aligner("go team go. go team go. we win now and forever.")
        read("go team go", into: &a)
        #expect(a.cursor == 2)
        read("go team go", into: &a)
        #expect(a.cursor == 5)
    }

    @Test func russianWordForms() {
        let russian = Normalizer(locale: Locale(identifier: "ru_RU"))
        var a = Aligner(script: ScriptText("Сегодня я расскажу про три способа снимать видео без страха.", normalizer: russian), normalizer: russian)
        for chunk in [["сегодня", "я", "расскажу"], ["про", "3", "способа"], ["снимать", "видео"]] {
            a.ingest(TranscriptEvent(words: chunk, isFinal: true))
        }
        #expect(a.script.words[a.cursor].key == "видео")
    }

    @Test func chineseAndJapaneseAreCutIntoCharactersOnBothSides() {
        let chinese = Normalizer(locale: Locale(identifier: "zh_CN"))
        let text = ScriptText("今天我们聊聊提词器。\n用iPhone录视频很简单。", normalizer: chinese)
        #expect(text.words.prefix(4).map(\.key) == ["今", "天", "我", "们"])
        #expect(text.words.contains { $0.key == "iphone" })
        #expect(ScriptText.spokenWords("我们聊聊") == ["我", "们", "聊", "聊"])

        var zh = Aligner(script: text, normalizer: chinese)
        let zhUpdate = zh.ingest(TranscriptEvent(words: ScriptText.spokenWords("今天我们聊聊提词器"), isFinal: true))
        #expect(zhUpdate.cursor == 8)

        let japanese = Normalizer(locale: Locale(identifier: "ja_JP"))
        let kana = ScriptText("こんにちは、カメラを見て話します。", normalizer: japanese)
        #expect(ScriptText.spokenWords("こんにちはカメラを見て").count == 11)
        var ja = Aligner(script: kana, normalizer: japanese)
        let jaUpdate = ja.ingest(TranscriptEvent(words: ScriptText.spokenWords("こんにちはカメラを見て"), isFinal: true))
        #expect(jaUpdate.cursor == 10)
    }

    @Test func resultsForSpeechBeforeATapAreIgnored() {
        var a = aligner()
        read("most people quit filming because reading a script makes them sound", into: &a)
        let target = a.script.words.firstIndex { $0.key == "because" }!
        a.jump(to: target, audioTime: 4.0)
        a.ingest(TranscriptEvent(words: ["makes", "them", "sound"], isFinal: true, start: 3.2, end: 4.0))
        #expect(a.cursor == target - 1)
        a.ingest(TranscriptEvent(words: ["because", "reading"], isFinal: true, start: 4.5, end: 5.1))
        #expect(a.script.words[a.cursor].key == "reading")
    }

    @Test func speechBeforeATapAheadDoesNotCarryTheCursorBack() {
        var a = aligner()
        read("most people quit filming because reading a script makes them sound", into: &a)
        let target = a.script.words.firstIndex { $0.key == "three" }!
        a.jump(to: target, audioTime: 4.0)
        a.ingest(TranscriptEvent(words: ["a", "script", "makes", "them", "sound", "like"], isFinal: true, start: 3.0, end: 4.3))
        #expect(a.cursor == target - 1)
        a.ingest(TranscriptEvent(words: ["three", "ways"], isFinal: true, start: 4.5, end: 5.1))
        #expect(a.script.words[a.cursor].key == "ways")
    }

    @Test func aRepeatedPhraseDoesNotRelocate() {
        // Three-letter words: no two of them count as similar.
        let letters = Array("abcdefghijklmnopqrstuvwxyz")
        let filler: [String] = (0..<300).map { (n: Int) -> String in String(["q", letters[n / 26], letters[n % 26]]) }
        let chorus = "we are the ones who stay"
        var a = aligner("\(chorus) \(filler.joined(separator: " ")) \(chorus) closing line")
        let start = a.script.words.firstIndex { $0.key == filler[150] }!
        a.jump(to: start)
        read(filler[150...153].joined(separator: " "), into: &a)
        #expect(a.script.words[a.cursor].key == filler[153])
        let before = a.cursor
        read(chorus, into: &a)
        #expect(a.cursor == before)
    }

    @Test func commonPairInAnAdLibDoesNotJump() {
        var a = aligner()
        read("most people quit filming because reading a script makes them sound like robots today i will show you three ways to fix that first write the way you talk", into: &a)
        let before = a.cursor
        read("honestly this is so true at the end of", into: &a)
        #expect(a.cursor == before)
        #expect(a.status == .adLib)
    }

    @Test func rereadingFromTheTopRelocatesOutsideTheWindow() {
        var a = aligner()
        read("most people quit filming because reading a script makes them sound like robots today i will show you three ways to fix that first write", into: &a)
        read("most people quit filming because reading a script", into: &a)
        #expect(a.script.words[a.cursor].key == "script")
        #expect(a.status == .following)
    }

    @Test func skippingAPageRelocatesOutsideTheWindow() {
        let filler = (1...120).map { "word\($0)" }.joined(separator: " ")
        var a = aligner("alpha beta gamma delta \(filler) the final sentence is right here now")
        read("alpha beta gamma delta", into: &a)
        read("the final sentence is right here now", into: &a)
        #expect(a.script.words[a.cursor].key == "now")
        #expect(a.status == .following)
    }

    @Test func hiraganaMatchesKatakana() {
        let japanese = Normalizer(locale: Locale(identifier: "ja_JP"))
        var a = Aligner(script: ScriptText("カメラを見て話します。", normalizer: japanese), normalizer: japanese)
        let update = a.ingest(TranscriptEvent(words: ScriptText.spokenWords("かめら"), isFinal: true))
        #expect(update.cursor == 2)
    }
}
