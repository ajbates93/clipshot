import AppKit

/// Hidden end-to-end check of the non-interactive capture paths:
///   open -n Clipshot.app --args --selftest /path/to/log.txt
/// Takes a whole-screen screenshot, a 2 s full-screen recording and a 2 s area recording
/// of the main screen, logs the results, then quits. Launch it with `open` so macOS
/// checks Clipshot's own Screen Recording permission rather than the terminal's.
enum SelfTest {
    static func runIfRequested(recorder: Recorder) -> Bool {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--selftest-stack"), index + 2 < args.count {
            runStackTest(image: URL(fileURLWithPath: args[index + 1]), outputDir: URL(fileURLWithPath: args[index + 2]))
            return true
        }
        guard let index = args.firstIndex(of: "--selftest"), index + 1 < args.count else { return false }
        let logURL = URL(fileURLWithPath: args[index + 1])
        try? "".write(to: logURL, atomically: true, encoding: .utf8)

        func log(_ line: String) {
            guard let handle = try? FileHandle(forWritingTo: logURL) else { return }
            handle.seekToEndOfFile()
            handle.write(Data((line + "\n").utf8))
            try? handle.close()
        }

        Task { @MainActor in
            log("screen recording permission: \(CGPreflightScreenCaptureAccess())")
            guard let screen = NSScreen.main else { log("no main screen"); NSApp.terminate(nil); return }

            let shotURL = Settings.newCaptureURL(prefix: "SelfTest Screenshot", ext: "png")
            let shot: URL? = await withCheckedContinuation { cont in
                Screenshot.take(.screen, to: shotURL) { cont.resume(returning: $0) }
            }
            let rep = shot.flatMap { NSImageRep(contentsOf: $0) }
            log("screenshot: \(shot?.path ?? "FAILED") \(rep?.pixelsWide ?? 0)x\(rep?.pixelsHigh ?? 0)")

            let area = NSRect(x: screen.frame.midX - 200, y: screen.frame.midY - 150, width: 400, height: 300)
            for (name, rect) in [("full", nil), ("area", area)] as [(String, NSRect?)] {
                do {
                    let url: URL? = try await withCheckedThrowingContinuation { cont in
                        recorder.onFinish = { cont.resume(returning: $0) }
                        Task {
                            do {
                                try await recorder.start(screen: screen, rect: rect)
                                try await Task.sleep(nanoseconds: 2_000_000_000)
                                recorder.stop()
                            } catch {
                                cont.resume(throwing: error)
                            }
                        }
                    }
                    let size = url.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? Int } ?? 0
                    log("record \(name): \(url?.path ?? "FAILED") \(size) bytes")
                } catch {
                    log("record \(name): ERROR \(error)")
                }
            }
            log("done")
            NSApp.terminate(nil)
        }
        return true
    }

    /// `--selftest-stack <image> <output dir>`: shows three previews of `image`, screenshots
    /// the stack, dismisses the middle one, screenshots again, then quits.
    private static func runStackTest(image: URL, outputDir: URL) {
        func shoot(_ name: String) async {
            let url = outputDir.appendingPathComponent(name)
            _ = await withCheckedContinuation { cont in
                Screenshot.take(.screen, to: url) { cont.resume(returning: $0) }
            }
        }
        Task { @MainActor in
            for label in ["First (oldest)", "Second", "Third (newest)"] {
                PreviewPanel.show(for: image, status: label)
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
            try? await Task.sleep(nanoseconds: 600_000_000)
            await shoot("stack-3.png")
            PreviewPanel.dismissMiddleForTesting()
            try? await Task.sleep(nanoseconds: 900_000_000)
            await shoot("stack-2.png")
            NSApp.terminate(nil)
        }
    }
}
