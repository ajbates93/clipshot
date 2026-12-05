import Foundation

/// User preferences, persisted in UserDefaults.
enum Settings {
    private static let defaults = UserDefaults.standard

    private enum Key {
        static let startInWindowMode = "startInWindowMode"
        static let includeWindowShadow = "includeWindowShadow"
        static let copyFileReference = "copyFileReference"
        static let previewSeconds = "previewSeconds"
    }

    static func registerDefaults() {
        defaults.register(defaults: [
            Key.startInWindowMode: true,
            Key.includeWindowShadow: false,
            Key.copyFileReference: true,
            Key.previewSeconds: 8.0,
        ])
    }

    /// Start the selector in window-picking mode (Space toggles to region, as with the system tool).
    static var startInWindowMode: Bool {
        get { defaults.bool(forKey: Key.startInWindowMode) }
        set { defaults.set(newValue, forKey: Key.startInWindowMode) }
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
    static var screenshotsFolder: URL {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
        return pictures.appendingPathComponent("Clipshot", isDirectory: true)
    }
}
