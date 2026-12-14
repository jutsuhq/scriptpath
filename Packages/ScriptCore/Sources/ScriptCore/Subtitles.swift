import Foundation

/// SubRip subtitles from a take's recognised words, timed to the cut clip.
public enum Subtitles {
    public struct Cue: Equatable, Sendable {
        public var text: String
        public var start: TimeInterval
        public var end: TimeInterval
    }

    /// A cue ends at a sentence end, a pause, or when it would grow past one short line or a few seconds.
    public static func cues(from words: [TimedWord], start: TimeInterval = 0, end: TimeInterval = .infinity,
                            maxCharacters: Int = 32, maxDuration: TimeInterval = 3.5, pause: TimeInterval = 0.7) -> [Cue] {
        cues(from: words, keeping: [ClipRange(start: start, end: end)],
             maxCharacters: maxCharacters, maxDuration: maxDuration, pause: pause)
    }

    /// Words in the kept pieces, timed to the clip those pieces join into. A word cut by an edge
    /// belongs to the piece holding its middle, so it shows once.
    public static func cues(from words: [TimedWord], keeping ranges: [ClipRange],
                            maxCharacters: Int = 32, maxDuration: TimeInterval = 3.5, pause: TimeInterval = 0.7) -> [Cue] {
        var cues: [Cue] = []
        var current: Cue?
        var offsets: [TimeInterval] = []
        var elapsed: TimeInterval = 0
        for range in ranges {
            offsets.append(elapsed)
            elapsed += range.length
        }
        for word in words where !word.text.isEmpty {
            let middle = (word.start + word.end) / 2
            guard let index = ranges.firstIndex(where: { $0.contains(middle) }) else { continue }
            let range = ranges[index]
            let wordStart = max(word.start, range.start) - range.start + offsets[index]
            let wordEnd = min(word.end, range.end) - range.start + offsets[index]
            if var cue = current {
                let joined = cue.text + separator(cue.text, word.text) + word.text
                if wordStart - cue.end > pause || joined.count > maxCharacters || wordEnd - cue.start > maxDuration {
                    cues.append(cue)
                    current = Cue(text: word.text, start: wordStart, end: wordEnd)
                } else {
                    cue.text = joined
                    cue.end = wordEnd
                    current = cue
                }
            } else {
                current = Cue(text: word.text, start: wordStart, end: wordEnd)
            }
            if let last = word.text.last, sentenceEnds.contains(last), let cue = current {
                cues.append(cue)
                current = nil
            }
        }
        if let current { cues.append(current) }
        return cues
    }

    public static func srt(from words: [TimedWord], keeping ranges: [ClipRange] = [ClipRange(start: 0, end: .infinity)]) -> String {
        cues(from: words, keeping: ranges).enumerated().map { index, cue in
            "\(index + 1)\n\(timestamp(cue.start)) --> \(timestamp(cue.end))\n\(cue.text)\n"
        }.joined(separator: "\n")
    }

    /// `HH:MM:SS,mmm`, the SubRip time format.
    static func timestamp(_ seconds: TimeInterval) -> String {
        let millis = Int((max(0, seconds) * 1000).rounded())
        let hours = millis / 3_600_000, minutes = millis / 60_000 % 60, secs = millis / 1000 % 60
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, secs, millis % 1000)
    }

    private static let sentenceEnds: Set<Character> = [".", "!", "?", "…", "。", "！", "？"]

    /// Chinese, Japanese and Thai write words without spaces between them.
    private static func separator(_ left: String, _ right: String) -> String {
        guard let a = left.unicodeScalars.last, let b = right.unicodeScalars.first else { return " " }
        return isUnspaced(a) && isUnspaced(b) ? "" : " "
    }

    private static func isUnspaced(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0E00...0x0E7F, 0x3000...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xFF00...0xFFEF: true
        default: false
        }
    }
}
