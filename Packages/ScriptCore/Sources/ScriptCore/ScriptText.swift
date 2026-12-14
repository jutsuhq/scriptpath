import Foundation

/// A script body split into spoken words, section headings, pause marks, bracketed notes and emphasis.
///
/// Ranges are UTF-16 offsets into the body so the prompter can style them in `NSTextStorage` directly.
public struct ScriptText: Sendable, Equatable {
    public struct Word: Sendable, Equatable {
        public let range: NSRange
        public let key: String
        /// Index of the first word of the sentence this word belongs to.
        public let sentenceStart: Int
    }

    public struct Section: Sendable, Equatable {
        public let title: String
        /// Range of the whole heading line, marker included.
        public let range: NSRange
        public let firstWord: Int
    }

    /// Lines starting with this and a space are section headings: shown, never spoken.
    public static let sectionMarker = "#"
    /// A hold in Speed mode and a visual breath mark in every mode.
    public static let pauseMarker = "||"
    /// Text between these on one line is a note to the reader: shown, never spoken.
    public static let noteMarkers = ("[", "]")
    /// Text between two of these on one line is stressed: spoken as usual, shown stronger.
    public static let emphasisMarker = "*"

    public let body: String
    public let words: [Word]
    public let sections: [Section]
    public let pauseRanges: [NSRange]
    public let noteRanges: [NSRange]
    /// Emphasised runs, both markers included.
    public let emphasisRanges: [NSRange]
    /// Word indices followed by a pause mark.
    public let pausesAfter: Set<Int>

    public init(_ body: String, normalizer: Normalizer) {
        var parser = Parser(text: body as NSString, normalizer: normalizer)
        parser.parse()
        self.body = body
        words = parser.words
        sections = parser.sections
        pauseRanges = parser.pauses
        noteRanges = parser.notes
        emphasisRanges = parser.emphasis
        pausesAfter = parser.pausesAfter
    }

    /// Reads the body line by line. Sentences come from the whole body, so one can run across lines.
    private struct Parser {
        let text: NSString
        let normalizer: Normalizer
        var words: [Word] = []
        var sections: [Section] = []
        var pauses: [NSRange] = []
        var notes: [NSRange] = []
        var emphasis: [NSRange] = []
        var pausesAfter = Set<Int>()
        private var sentences: [NSRange] = []
        private var sentenceIndex = 0
        private var sentenceFirstWord = 0

        init(text: NSString, normalizer: Normalizer) {
            self.text = text
            self.normalizer = normalizer
        }

        mutating func parse() {
            sentences = ranges(.bySentences)
            for line in ranges(.byLines) { parse(line: line) }
        }

        private func ranges(_ unit: NSString.EnumerationOptions) -> [NSRange] {
            var ranges: [NSRange] = []
            text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: [unit, .substringNotRequired]) { _, range, _, _ in
                ranges.append(range)
            }
            return ranges
        }

        private mutating func parse(line: NSRange) {
            if let title = ScriptText.headingTitle(text.substring(with: line)) {
                sections.append(Section(title: title, range: line, firstWord: words.count))
                return
            }
            let markers = pauseMarkers(in: line)
            pauses.append(contentsOf: markers)
            let lineNotes = ScriptText.pairs(noteMarkers.0, noteMarkers.1, in: text, range: line)
            notes.append(contentsOf: lineNotes)
            emphasis.append(contentsOf: ScriptText.pairs(emphasisMarker, emphasisMarker, in: text, range: line).filter {
                $0.length > 2 && !ScriptText.isSpace(text.character(at: $0.location + 1)) && !ScriptText.isSpace(text.character(at: NSMaxRange($0) - 2))
            })

            var pending = markers[...]
            for (substring, range) in ScriptText.tokens(in: text, range: line) {
                while let marker = pending.first, marker.location < range.location {
                    pauseAfterLastWord()
                    pending.removeFirst()
                }
                if lineNotes.contains(where: { NSLocationInRange(range.location, $0) }) { continue }
                addWord(substring, at: range)
            }
            for _ in pending { pauseAfterLastWord() }
        }

        private func pauseMarkers(in line: NSRange) -> [NSRange] {
            var markers: [NSRange] = []
            var search = line
            while true {
                let found = text.range(of: pauseMarker, options: [], range: search)
                guard found.location != NSNotFound else { break }
                markers.append(found)
                search = NSRange(location: NSMaxRange(found), length: NSMaxRange(line) - NSMaxRange(found))
            }
            return markers
        }

        private mutating func pauseAfterLastWord() {
            if !words.isEmpty { pausesAfter.insert(words.count - 1) }
        }

        private mutating func addWord(_ substring: String, at range: NSRange) {
            let key = normalizer.key(substring)
            guard !key.isEmpty else { return }
            while sentenceIndex < sentences.count, NSMaxRange(sentences[sentenceIndex]) <= range.location {
                sentenceIndex += 1
                sentenceFirstWord = words.count
            }
            words.append(Word(range: range, key: key, sentenceStart: sentenceFirstWord))
        }
    }

    /// The title of a heading line, nil for any other line. Markdown's rule: the markers are followed
    /// by a space or end the line, so "#1 mistake" and "#hashtag" stay spoken text.
    public static func headingTitle(_ line: some StringProtocol) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let title = trimmed.drop { String($0) == sectionMarker }
        guard title.count < trimmed.count, title.first?.isWhitespace ?? true else { return nil }
        return title.trimmingCharacters(in: .whitespaces)
    }

    /// Marker pairs on one line, markers included; an unclosed marker is ordinary text.
    private static func pairs(_ opening: String, _ closing: String, in text: NSString, range: NSRange) -> [NSRange] {
        var pairs: [NSRange] = []
        var search = range
        while true {
            let open = text.range(of: opening, options: [], range: search)
            guard open.location != NSNotFound else { break }
            let rest = NSRange(location: NSMaxRange(open), length: NSMaxRange(range) - NSMaxRange(open))
            let close = text.range(of: closing, options: [], range: rest)
            guard close.location != NSNotFound else { break }
            pairs.append(NSRange(location: open.location, length: NSMaxRange(close) - open.location))
            search = NSRange(location: NSMaxRange(close), length: NSMaxRange(range) - NSMaxRange(close))
        }
        return pairs
    }

    /// Markdown's rule, so "5 * 3 * 2" is not emphasis: the text inside must touch both markers.
    private static func isSpace(_ unit: unichar) -> Bool {
        unit == 0x20 || unit == 0x09 || unit == 0xA0
    }

    /// The word as written in the body.
    public func surface(of word: Word) -> String {
        (body as NSString).substring(with: word.range)
    }

    /// Words of recognised speech, cut the same way as the script so the two compare.
    public static func spokenWords(_ string: String) -> [String] {
        let text = string as NSString
        return tokens(in: text, range: NSRange(location: 0, length: text.length)).map(\.0)
    }

    /// Word boundaries from ICU, with Chinese and Japanese runs cut into single characters:
    /// their word boundaries depend on the surrounding text, so a script line and a recognised
    /// fragment of it would otherwise be segmented differently and never match.
    static func tokens(in text: NSString, range: NSRange) -> [(String, NSRange)] {
        var tokens: [(String, NSRange)] = []
        text.enumerateSubstrings(in: range, options: .byWords) { substring, wordRange, _, _ in
            guard let substring else { return }
            guard substring.unicodeScalars.contains(where: isCJK) else {
                tokens.append((substring, wordRange))
                return
            }
            var run = "", runStart = wordRange.location, offset = wordRange.location
            for character in substring {
                let length = character.utf16.count
                if character.unicodeScalars.contains(where: isCJK) {
                    if !run.isEmpty { tokens.append((run, NSRange(location: runStart, length: offset - runStart))) }
                    tokens.append((String(character), NSRange(location: offset, length: length)))
                    run = ""
                    runStart = offset + length
                } else {
                    run.append(character)
                }
                offset += length
            }
            if !run.isEmpty { tokens.append((run, NSRange(location: runStart, length: offset - runStart))) }
        }
        return tokens
    }

    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F: true // kana
        default: scalar.properties.isIdeographic
        }
    }

    /// Index of the word whose range contains or follows a UTF-16 offset.
    public func wordIndex(atOffset offset: Int) -> Int? {
        guard !words.isEmpty else { return nil }
        var low = 0, high = words.count - 1
        while low < high {
            let mid = (low + high) / 2
            if NSMaxRange(words[mid].range) <= offset { low = mid + 1 } else { high = mid }
        }
        return low
    }

    /// Words from the start of section `index` to the start of the next one.
    public func words(inSection index: Int) -> Range<Int> {
        let end = index + 1 < sections.count ? sections[index + 1].firstWord : words.count
        return sections[index].firstWord..<max(sections[index].firstWord, end)
    }

    /// First word of the section before the one containing `word`, or of the current one when
    /// the reader is already past its first few words.
    public func previousSectionStart(from word: Int) -> Int {
        let starts = sections.map(\.firstWord).filter { $0 < words.count }
        let currentStart = starts.last { $0 <= word } ?? 0
        if word - currentStart > 3 { return currentStart }
        return starts.last { $0 < currentStart } ?? 0
    }
}
