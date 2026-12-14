import Foundation

public struct Script: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var body: String
    /// BCP-47 identifier of the language the script is read in; nil means detect from the text.
    public var languageIdentifier: String?
    public var createdAt: Date
    public var modifiedAt: Date
    /// Optional so scripts saved before pinning existed still decode.
    public var pinnedAt: Date?
    public var takes: [Take]

    public init(
        id: UUID = UUID(),
        title: String = "",
        body: String = "",
        languageIdentifier: String? = nil,
        createdAt: Date = .now,
        takes: [Take] = []
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.languageIdentifier = languageIdentifier
        self.createdAt = createdAt
        self.modifiedAt = createdAt
        self.takes = takes
    }

    public var isPinned: Bool { pinnedAt != nil }

    /// The title shown in lists: the explicit title, else the first line of the body.
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let firstLine = body.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return ScriptText.headingTitle(firstLine) ?? firstLine.trimmingCharacters(in: .whitespaces)
    }

    public var bestTake: Take? {
        takes.max { ($0.isStarred ? 1 : 0, $0.readFraction) < ($1.isStarred ? 1 : 0, $1.readFraction) }
    }
}

public struct Take: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var duration: TimeInterval
    /// Share of the script's words the reader got through, 0...1.
    public var readFraction: Double
    /// Trim derived from the first and last recognised words; the user can adjust it.
    /// With `savedSegments` set these are the outer edges of the first and last piece.
    public var trimStart: TimeInterval
    public var trimEnd: TimeInterval
    /// Kept pieces in source time, in play order, never overlapping; nil keeps `trimStart...trimEnd`.
    public var savedSegments: [ClipRange]?
    public var isStarred: Bool
    public var savedToPhotos: Bool
    /// True when the app found the file after a crash or an interruption.
    public var isRecovered: Bool

    public init(
        id: UUID = UUID(),
        createdAt: Date = .now,
        duration: TimeInterval,
        readFraction: Double,
        trimStart: TimeInterval = 0,
        trimEnd: TimeInterval? = nil,
        isStarred: Bool = false,
        savedToPhotos: Bool = false,
        isRecovered: Bool = false
    ) {
        self.id = id
        self.createdAt = createdAt
        self.duration = duration
        self.readFraction = readFraction
        self.trimStart = trimStart
        self.trimEnd = trimEnd ?? duration
        self.isStarred = isStarred
        self.savedToPhotos = savedToPhotos
        self.isRecovered = isRecovered
    }

    public var fileName: String { "\(id.uuidString).mov" }
    public var timingsFileName: String { "\(id.uuidString).json" }
    public var trimmedDuration: TimeInterval { keptRanges.reduce(0) { $0 + $1.length } }

    public var segments: [ClipRange] {
        get { savedSegments ?? [ClipRange(start: trimStart, end: max(trimStart, trimEnd))] }
        set {
            savedSegments = newValue.count > 1 ? newValue : nil
            trimStart = newValue.first?.start ?? 0
            trimEnd = newValue.last?.end ?? duration
        }
    }

    /// The source spans that play and export, in order, with touching pieces merged.
    public var keptRanges: [ClipRange] { segments.merged }

    /// Cuts the piece under `time` in two; both halves keep at least `minimum` seconds.
    public mutating func splitSegment(at time: TimeInterval, minimum: TimeInterval) {
        var list = segments
        guard let index = list.firstIndex(where: { time - $0.start >= minimum && $0.end - time >= minimum }) else { return }
        let piece = list[index]
        list.replaceSubrange(index...index, with: [ClipRange(start: piece.start, end: time), ClipRange(start: time, end: piece.end)])
        segments = list
    }

    public mutating func removeSegment(at index: Int) {
        var list = segments
        guard list.count > 1, list.indices.contains(index) else { return }
        list.remove(at: index)
        segments = list
    }

    /// Trims to the speech between the first and last recognised words, with a breath before
    /// and a beat after so the cut doesn't clip them.
    public mutating func trimToSpeech(from first: TimeInterval, to last: TimeInterval) {
        segments = [ClipRange(start: max(0, first - 0.4), end: min(duration, last + 0.6))]
    }
}

/// A span of a take's source video, in seconds.
public struct ClipRange: Codable, Hashable, Sendable {
    public var start: TimeInterval
    public var end: TimeInterval

    public init(start: TimeInterval, end: TimeInterval) {
        self.start = start
        self.end = end
    }

    public var length: TimeInterval { end - start }
    public func contains(_ time: TimeInterval) -> Bool { time >= start && time < end }
}

extension [ClipRange] {
    /// Ordered pieces with touching ones joined and empty ones dropped.
    public var merged: [ClipRange] {
        var ranges: [ClipRange] = []
        for range in self where range.length > 0 {
            if let last = ranges.last, range.start - last.end < 0.001 {
                ranges[ranges.count - 1].end = range.end
            } else {
                ranges.append(range)
            }
        }
        return ranges
    }
}

/// A recognised word with its time in the take, kept for subtitles.
public struct TimedWord: Codable, Hashable, Sendable {
    public var text: String
    public var start: TimeInterval
    public var end: TimeInterval

    public init(text: String, start: TimeInterval, end: TimeInterval) {
        self.text = text
        self.start = start
        self.end = end
    }
}
