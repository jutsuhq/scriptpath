import Foundation

/// Turns script and recognised words into comparable keys.
public struct Normalizer: Sendable {
    public let locale: Locale

    public init(locale: Locale) {
        self.locale = locale
    }

    /// Lowercased, without diacritics and punctuation; numbers spelled out so "20" matches "twenty";
    /// hiragana as katakana, since a script and the recogniser may write the same word in either.
    public func key(_ word: some StringProtocol) -> String {
        var folded = String(word).folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale)
        if folded.unicodeScalars.contains(where: { (0x3041...0x3096).contains($0.value) }) {
            folded = folded.applyingTransform(.hiraganaToKatakana, reverse: false) ?? folded
        }
        let digits = folded.filter(\.isNumber)
        if !digits.isEmpty, digits.count == folded.filter({ $0.isLetter || $0.isNumber }).count,
           let value = Int(digits) {
            return spellOut(value)
        }
        return Self.alphanumericsOnly(folded)
    }

    private func spellOut(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .spellOut
        let spelled = formatter.string(from: NSNumber(value: value)) ?? String(value)
        return Self.alphanumericsOnly(spelled)
    }

    private static func alphanumericsOnly(_ string: String) -> String {
        String(string.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    /// Exact match; a shared stem of 4+ letters with endings of at most 3 (word forms, so "filming"
    /// and "filmed" match but "every" and "everything" don't); or for 5+ letters edit similarity ≥ 0.75.
    public static func similar(_ a: String, _ b: String) -> Bool {
        if a == b { return !a.isEmpty }
        let x = Array(a.unicodeScalars), y = Array(b.unicodeScalars)
        guard x.count >= 3, y.count >= 3 else { return false }
        var prefix = 0
        while prefix < min(x.count, y.count), x[prefix] == y[prefix] { prefix += 1 }
        if prefix >= 4, max(x.count, y.count) - prefix <= 3 { return true }
        // One edit in a 4-letter word is 0.75 too, and short words collide ("lens"/"less").
        guard x.count >= 5, y.count >= 5 else { return false }
        let longest = max(x.count, y.count)
        return 1 - Double(levenshtein(x, y)) / Double(longest) >= 0.75
    }

    static func levenshtein(_ x: [Unicode.Scalar], _ y: [Unicode.Scalar]) -> Int {
        var previous = Array(0...y.count)
        var current = [Int](repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            current[0] = i
            for j in 1...y.count {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[y.count]
    }
}
