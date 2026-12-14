import Foundation

/// A transcription update: volatile results replace the current tail, final ones commit it.
public struct TranscriptEvent: Sendable, Equatable {
    public var words: [String]
    public var isFinal: Bool
    /// Audio time of the event's first and last word, seconds from the start of the stream.
    public var start: TimeInterval
    public var end: TimeInterval

    public init(words: [String], isFinal: Bool, start: TimeInterval = 0, end: TimeInterval = 0) {
        self.words = words
        self.isFinal = isFinal
        self.start = start
        self.end = end
    }
}

/// Follows a reader through a script from a stream of recognised words.
///
/// Rules: small steps forward need little evidence, jumps and going back need more, volatile
/// results only ever move forward, and unmatched speech (an ad-lib) leaves the cursor in place.
public struct Aligner: Sendable {
    public enum Status: Sendable, Equatable {
        case waiting
        case following
        case adLib
    }

    public struct Update: Sendable, Equatable {
        public var cursor: Int
        public var status: Status
        public var moved: Bool
    }

    public let script: ScriptText
    private let normalizer: Normalizer
    /// Index of the last word read with confidence; -1 before the first one.
    public private(set) var cursor = -1
    public private(set) var status = Status.waiting
    private var committed: [String] = []
    private var tail: [String] = []
    private var staleUntil: TimeInterval?

    static let hypothesisLength = 8
    static let windowBack = 10
    static let windowAhead = 80
    /// Matched words needed to relocate the cursor anywhere in the script, outside the window.
    static let relocationMatches = 5

    public init(script: ScriptText, normalizer: Normalizer) {
        self.script = script
        self.normalizer = normalizer
    }

    /// Places the cursor just before `word`, after a tap on a line or a swipe back.
    ///
    /// `audioTime` is how far the recogniser's audio had got at the tap. Results for speech before
    /// it keep arriving for a moment and would carry the cursor back to where the reader was.
    public mutating func jump(to word: Int, audioTime: TimeInterval? = nil) {
        cursor = min(max(-1, word - 1), script.words.count - 1)
        committed.removeAll()
        tail.removeAll()
        status = .waiting
        staleUntil = audioTime
    }

    @discardableResult
    public mutating func ingest(_ event: TranscriptEvent) -> Update {
        if let staleUntil, event.end <= staleUntil {
            return Update(cursor: cursor, status: status, moved: false)
        }
        let keys = event.words.map(normalizer.key).filter { !$0.isEmpty }
        if event.isFinal {
            committed.append(contentsOf: keys)
            if committed.count > Self.hypothesisLength * 2 {
                committed.removeFirst(committed.count - Self.hypothesisLength * 2)
            }
            tail.removeAll()
        } else {
            tail = keys
        }
        let hypothesis = Array((committed + tail).suffix(Self.hypothesisLength))
        guard !hypothesis.isEmpty, !script.words.isEmpty else {
            return Update(cursor: cursor, status: status, moved: false)
        }

        let before = cursor
        // A result that began before the tap holds the words read up to it: they may confirm the
        // target or move on from it, never lead back to where the reader was.
        let spansTap = staleUntil.map { event.start < $0 } ?? false
        let window = max(0, cursor - Self.windowBack)..<min(script.words.count, cursor + 1 + Self.windowAhead)
        let local = bestMatch(of: hypothesis, in: window)
        if let local, !(spansTap && local.end < cursor), accepts(local, isFinal: event.isFinal) {
            cursor = local.end
            // Two or more unmatched words after the last match means the reader is off script.
            status = local.trailingMisses < 2 ? .following : .adLib
        } else if event.isFinal, !spansTap, let far = relocation(of: hypothesis) {
            cursor = far.end
            status = .following
        } else if local != nil || !keys.isEmpty {
            status = .adLib
        }
        return Update(cursor: cursor, status: status, moved: cursor != before)
    }

    struct Match: Equatable {
        /// Script index of the word aligned to the newest matched hypothesis word.
        var end: Int
        var matches: Int
        /// Matched script words after the current cursor.
        var newMatches: Int
        /// How many of the newest hypothesis words came after the last matched one.
        var trailingMisses: Int
    }

    private func accepts(_ match: Match, isFinal: Bool) -> Bool {
        switch match.end - cursor {
        case 0:
            true
        case 1...2:
            match.newMatches >= 1
        // Three matches, not two: a common pair like "at the" in an ad-lib would otherwise jump.
        case 3...15:
            match.newMatches >= 1 && match.matches >= 3
        case 16...:
            match.newMatches >= 4
        default:
            isFinal && match.matches >= 4
        }
    }

    /// A reader who went back to the top or skipped a page is outside the window: a longer run
    /// of matched words, searched over the whole script, brings the cursor to them. A phrase the
    /// script repeats (a chorus, a tagline) says nothing about which copy is read, so it stays put.
    private func relocation(of hypothesis: [String]) -> Match? {
        let count = script.words.count
        guard hypothesis.count >= Self.relocationMatches,
              let match = bestMatch(of: hypothesis, in: 0..<count),
              match.matches >= Self.relocationMatches, match.trailingMisses == 0 else { return nil }
        // The matched run, gaps included, lies within twice the hypothesis length before its end.
        let span = max(0, match.end - 2 * hypothesis.count)...match.end
        for rest in [0..<span.lowerBound, (match.end + 1)..<count] {
            if let other = bestMatch(of: hypothesis, in: rest), other.matches >= match.matches, other.trailingMisses == 0 {
                return nil
            }
        }
        return match
    }

    private typealias Cell = (i: Int, j: Int, value: Int)
    private static let matchScore = 2, gapScore = -1, mismatchScore = -1

    /// Local alignment (Smith–Waterman) of the hypothesis against `range` of the script.
    func bestMatch(of hypothesis: [String], in range: Range<Int>) -> Match? {
        guard !range.isEmpty else { return nil }
        let window = script.words[range]
        let score = Self.scores(of: hypothesis, against: window)
        guard let best = bestEnd(in: score, lower: range.lowerBound), best.value >= Self.matchScore else { return nil }
        return traceBack(score, from: best, hypothesis: hypothesis, window: window)
    }

    private static func scores(of hypothesis: [String], against window: ArraySlice<ScriptText.Word>) -> [[Int]] {
        let m = hypothesis.count, n = window.count, lower = window.startIndex
        var score = [[Int]](repeating: [Int](repeating: 0, count: n + 1), count: m + 1)
        for i in 1...m {
            for j in 1...n {
                let same = Normalizer.similar(hypothesis[i - 1], window[lower + j - 1].key)
                score[i][j] = max(0,
                                  score[i - 1][j - 1] + (same ? matchScore : mismatchScore),
                                  score[i - 1][j] + gapScore,
                                  score[i][j - 1] + gapScore)
            }
        }
        return score
    }

    /// Prefers alignments that reach the newest words: each unmatched trailing word costs a match.
    private func bestEnd(in score: [[Int]], lower: Int) -> Cell? {
        let m = score.count - 1, n = score[0].count - 1
        var best: Cell?
        for i in 1...m {
            for j in 1...n where score[i][j] > 0 {
                let value = score[i][j] - (m - i) * Self.matchScore
                guard let current = best else {
                    best = (i, j, value)
                    continue
                }
                // Ties go to the position nearest the cursor, so repeated phrases don't jump ahead.
                if value > current.value
                    || (value == current.value && abs(lower + j - 1 - cursor) < abs(lower + current.j - 1 - cursor)) {
                    best = (i, j, value)
                }
            }
        }
        return best
    }

    private func traceBack(_ score: [[Int]], from best: Cell, hypothesis: [String], window: ArraySlice<ScriptText.Word>) -> Match? {
        let lower = window.startIndex
        var i = best.i, j = best.j
        var matches = 0, newMatches = 0
        var end: Int?
        while i > 0, j > 0, score[i][j] > 0 {
            let same = Normalizer.similar(hypothesis[i - 1], window[lower + j - 1].key)
            if same, score[i][j] == score[i - 1][j - 1] + Self.matchScore {
                matches += 1
                let index = lower + j - 1
                if end == nil { end = index }
                if index > cursor { newMatches += 1 }
                i -= 1; j -= 1
            } else if score[i][j] == score[i - 1][j] + Self.gapScore {
                i -= 1
            } else if score[i][j] == score[i][j - 1] + Self.gapScore {
                j -= 1
            } else {
                i -= 1; j -= 1
            }
        }
        guard let end else { return nil }
        return Match(end: end, matches: matches, newMatches: newMatches, trailingMisses: hypothesis.count - best.i)
    }
}
