import Foundation

/// When to show the system rating prompt: after a few successes, at most once per app version.
/// The system still decides whether it appears and caps it at three times a year.
enum ReviewPrompt {
    private static let successesKey = "reviewSuccesses"
    private static let versionKey = "reviewPromptedVersion"
    private static let successesNeeded = 3

    /// A fully read take, or a take saved to Photos.
    static func recordSuccess() {
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: successesKey) + 1, forKey: successesKey)
    }

    /// True once the user has enough successes this version; marks the version as asked.
    static func shouldAsk() -> Bool {
        let defaults = UserDefaults.standard
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard defaults.integer(forKey: successesKey) >= successesNeeded,
              defaults.string(forKey: versionKey) != version else { return false }
        defaults.set(version, forKey: versionKey)
        defaults.set(0, forKey: successesKey)
        return true
    }
}
