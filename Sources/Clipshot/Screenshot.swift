import AppKit

enum ScreenshotMode {
    /// Pick a window (Space switches to area selection, as with the system tool).
    case window
    /// Drag out an area.
    case area
    /// The whole screen the pointer is on.
    case screen
}

/// Takes screenshots with the built-in `screencapture` tool.
enum Screenshot {
    private static var isRunning = false

    /// Calls `completion` on the main thread with `url`, or nil if the user cancelled.
    static func take(_ mode: ScreenshotMode, to url: URL, completion: @escaping (URL?) -> Void) {
        guard !isRunning else { return }

        var args = ["-x", "-t", "png"]          // silent, PNG
        switch mode {
        case .window:
            args += ["-i", "-W"]
            if !Settings.includeWindowShadow { args.append("-o") }
        case .area:
            args += ["-i", "-s"]
        case .screen:
            guard let screen = NSScreen.underPointer else { completion(nil); return }
            let r = CGDisplayBounds(screen.displayID) // global, top-left origin, points
            args += ["-R", "\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height))"]
        }
        args.append(url.path)

        isRunning = true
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
}
