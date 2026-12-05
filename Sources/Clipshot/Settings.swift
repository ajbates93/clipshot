import Foundation

/// User preferences, persisted in UserDefaults.
enum Settings {
    private static let defaults = UserDefaults.standard

    private enum Key {
        static let includeWindowShadow = "includeWindowShadow"
        static let copyFileReference = "copyFileReference"
        static let previewSeconds = "previewSeconds"
    }

    static func registerDefaults() {
        defaults.register(defaults: [
            Key.includeWindowShadow: false,
            Key.copyFileReference: true,
            Key.previewSeconds: 8.0,
        ])
    }

    /// Keep the drop shadow around window captures.
    static var includeWindowShadow: Bool {
        get { defaults.bool(forKey: Key.includeWindowShadow) }
        set { defaults.set(newValue, forKey: Key.includeWindowShadow) }
    }

    /// Also put the saved file's URL on the clipboard alongside the image data.
    /// Needed for ⌘V in terminals like Ghostty, which only paste text/file paths and
    /// ignore image data. Claude Code turns a pasted image path into an attachment.
    static var copyFileReference: Bool {
        get { defaults.bool(forKey: Key.copyFileReference) }
        set { defaults.set(newValue, forKey: Key.copyFileReference) }
    }

    /// How long the preview stays up when the pointer isn't over it.
    static var previewSeconds: Double {
        defaults.double(forKey: Key.previewSeconds)
    }

    /// Where captures are written.
    static var capturesFolder: URL {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
        return pictures.appendingPathComponent("Clipshot", isDirectory: true)
    }

    /// A fresh, timestamped file URL in the captures folder, e.g. "Screenshot 2026-12-05 at 21.12.35.png".
    static func newCaptureURL(prefix: String, ext: String) -> URL {
        let folder = capturesFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return folder.appendingPathComponent("\(prefix) \(formatter.string(from: Date())).\(ext)")
    }
}
