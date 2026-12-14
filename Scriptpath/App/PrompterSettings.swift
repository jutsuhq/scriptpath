import Foundation
import ScriptCore

enum ScrollMode: String, Codable, CaseIterable, Identifiable {
    case voice, speed, manual

    var id: Self { self }

    var title: String {
        switch self {
        case .voice: String(localized: "Voice")
        case .speed: String(localized: "Speed")
        case .manual: String(localized: "Manual")
        }
    }

    var detail: String {
        switch self {
        case .voice: String(localized: "Follows your voice and stops when you go off-script.")
        case .speed: String(localized: "Scrolls at a fixed speed you choose.")
        case .manual: String(localized: "Scrolls only when you swipe.")
        }
    }

    var symbol: String {
        switch self {
        case .voice: "waveform"
        case .speed: "gauge.with.dots.needle.50percent"
        case .manual: "hand.draw"
        }
    }
}

enum VideoQuality: String, Codable, CaseIterable, Identifiable {
    case hd1080, uhd4K

    var id: Self { self }

    var title: String {
        switch self {
        case .hd1080: String(localized: "1080p · smaller files")
        case .uhd4K: String(localized: "4K · sharper, larger files")
        }
    }
}

struct PrompterSettings: Codable, Equatable {
    /// Point size before Dynamic Type scaling.
    var textSize: Double = 30
    /// Share of the screen width the text column takes.
    var columnWidth: Double = 0.86
    /// Share of the screen height the column takes, from the top, so the eyes stay near the lens.
    var columnHeight: Double = 0.42
    var backdropOpacity: Double = 0.55
    var mirrored = false
    var mode: ScrollMode = .voice
    var wordsPerMinute = PaceModel.defaultWordsPerMinute
    var countdown = true
    var autoTrim = true
    var quality: VideoQuality = .hd1080

    private static let key = "prompterSettings"

    static func load() -> PrompterSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let settings = try? JSONDecoder().decode(PrompterSettings.self, from: data) else { return PrompterSettings() }
        return settings
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}
