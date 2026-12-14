import Foundation
import os

extension Logger {
    nonisolated static func scriptpath(_ category: String) -> Logger {
        Logger(subsystem: Bundle.main.bundleIdentifier ?? "app.scriptpath", category: category)
    }
}
