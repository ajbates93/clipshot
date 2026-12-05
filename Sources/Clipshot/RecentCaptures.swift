import Foundation

/// The most recent captures (screenshots and recordings), newest first.
enum RecentCaptures {
    private static let key = "recentCaptures"
    private static let limit = 10

    static func add(_ url: URL) {
        var paths = UserDefaults.standard.stringArray(forKey: key) ?? []
        paths.removeAll { $0 == url.path }
        paths.insert(url.path, at: 0)
        UserDefaults.standard.set(Array(paths.prefix(limit)), forKey: key)
    }

    /// Entries whose files still exist.
    static var all: [URL] {
        (UserDefaults.standard.stringArray(forKey: key) ?? [])
            .filter { FileManager.default.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
