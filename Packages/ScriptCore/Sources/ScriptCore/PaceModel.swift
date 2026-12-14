import Foundation

/// Reading pace: estimates words per minute from cursor progress and derives the look-ahead.
public struct PaceModel: Sendable {
    public static let defaultWordsPerMinute = 150.0
    public static let wordsPerMinuteRange = 70.0...260.0

    private var samples: [(time: TimeInterval, cursor: Int)] = []
    public private(set) var wordsPerMinute: Double

    public init(wordsPerMinute: Double = PaceModel.defaultWordsPerMinute) {
        self.wordsPerMinute = wordsPerMinute
    }

    /// Feeds a confirmed cursor position; uses the last ~6 s so the estimate follows the reader.
    public mutating func record(cursor: Int, at time: TimeInterval) {
        samples.append((time, cursor))
        samples.removeAll { time - $0.time > 6 }
        guard let first = samples.first, time - first.time > 1.5, cursor > first.cursor else { return }
        let measured = Double(cursor - first.cursor) / (time - first.time) * 60
        wordsPerMinute = (wordsPerMinute * 0.7 + measured * 0.3).clamped(to: Self.wordsPerMinuteRange)
    }

    public mutating func reset() { samples.removeAll() }

    /// Readers look 3–6 words ahead of what they say; faster readers look further.
    public var leadWords: Int {
        Int((wordsPerMinute / Self.defaultWordsPerMinute * 4).rounded()).clamped(to: 2...6)
    }

    /// Spoken length of a script, or of a run of its words, at a pace, with one second per pause mark.
    public static func duration(of script: ScriptText, words: Range<Int>? = nil, wordsPerMinute: Double) -> TimeInterval {
        let words = words ?? 0..<script.words.count
        return Double(words.count) / wordsPerMinute * 60 + Double(script.pausesAfter.count { words.contains($0) })
    }
}

extension Comparable {
    public func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
