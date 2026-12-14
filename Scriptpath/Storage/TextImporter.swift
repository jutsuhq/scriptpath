import Foundation
import UniformTypeIdentifiers

enum TextImporter {
    // note: .docx needs an OOXML parser (NSAttributedString reads it only on macOS); add one if users ask.
    static let types: [UTType] = [.plainText, .rtf, .rtfd, UTType("net.daringfireball.markdown") ?? .plainText, .html]

    struct Imported {
        var title: String
        var body: String
    }

    nonisolated static func read(_ url: URL) throws -> Imported {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        let type = UTType(filenameExtension: url.pathExtension) ?? .plainText
        let body: String
        if type.conforms(to: .rtf) || type.conforms(to: .rtfd) || type.conforms(to: .html) {
            body = try NSAttributedString(url: url, options: [:], documentAttributes: nil).string
        } else {
            body = try String(contentsOf: url, encoding: .utf8)
        }
        return Imported(title: url.deletingPathExtension().lastPathComponent, body: body.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
