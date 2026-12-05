import AppKit

/// Runs the built-in interactive selector (`screencapture -i`) and hands back the saved file.
enum Capture {
    private static var isRunning = false

    /// Calls `completion` on the main thread with the PNG's URL, or nil if the user cancelled.
    static func interactive(completion: @escaping (URL?) -> Void) {
        guard !isRunning else { return }
        isRunning = true

        let folder = Settings.screenshotsFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(fileName())

        var args = ["-i", "-x", "-t", "png"]          // interactive, silent, PNG
        if Settings.startInWindowMode { args.append("-W") }
        if !Settings.includeWindowShadow { args.append("-o") }
        args.append(url.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = args
        process.terminationHandler = { _ in
            DispatchQueue.main.async {
                isRunning = false
                // Esc cancels the selector and leaves no file behind.
                completion(FileManager.default.fileExists(atPath: url.path) ? url : nil)
            }
        }
        do {
            try process.run()
        } catch {
            isRunning = false
            NSLog("Clipshot: failed to launch screencapture: \(error)")
            completion(nil)
        }
    }

    private static func fileName() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "Screenshot \(formatter.string(from: Date())).png"
    }
}
