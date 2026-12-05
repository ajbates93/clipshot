import AppKit
import ScreenCaptureKit

/// Records the screen (or part of it) to an MP4 with ScreenCaptureKit.
/// Clipshot's own windows are excluded, so toasts and the area outline never appear in the video.
final class Recorder: NSObject, SCStreamDelegate, SCRecordingOutputDelegate {
    enum RecorderError: LocalizedError {
        case displayNotFound
        var errorDescription: String? { "Couldn't find that display to record." }
    }

    /// Called on the main thread with the finished file, or nil if recording failed.
    var onFinish: ((URL?) -> Void)?

    private(set) var isRecording = false
    private(set) var startDate: Date?
    private var stream: SCStream?
    private var fileURL: URL?
    private var frameWindow: NSWindow?
    private var didFinish = false

    /// Starts recording `screen`, or just `rect` (global AppKit coordinates) if given.
    func start(screen: NSScreen, rect: NSRect?) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == screen.displayID }) else {
            throw RecorderError.displayNotFound
        }
        let ownApps = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])

        let config = SCStreamConfiguration()
        var pointSize = screen.frame.size
        if let rect {
            config.sourceRect = screen.topLeftLocalRect(fromGlobal: rect)
            pointSize = rect.size
        }
        let pixels = Self.outputSize(points: pointSize, scale: screen.backingScaleFactor)
        config.width = pixels.width
        config.height = pixels.height
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.showsCursor = true
        config.queueDepth = 6

        let url = Settings.newCaptureURL(prefix: "Recording", ext: "mp4")
        let outputConfig = SCRecordingOutputConfiguration()
        outputConfig.outputURL = url
        outputConfig.outputFileType = .mp4
        outputConfig.videoCodecType = .h264
        let output = SCRecordingOutput(configuration: outputConfig, delegate: self)

        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addRecordingOutput(output)
        try await stream.startCapture()

        self.stream = stream
        self.fileURL = url
        self.didFinish = false
        await MainActor.run {
            self.isRecording = true
            self.startDate = Date()
            if let rect { self.showFrame(around: rect) }
        }
    }

    func stop() {
        guard let stream else { return }
        Task {
            try? await stream.stopCapture()
            // The recording output's didFinish callback normally fires; this is a safety net.
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            self.finish(success: true)
        }
    }

    // MARK: - SCRecordingOutputDelegate / SCStreamDelegate

    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        finish(success: true)
    }

    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: any Error) {
        NSLog("Clipshot: recording failed: \(error)")
        finish(success: false)
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        NSLog("Clipshot: stream stopped: \(error)")
        finish(success: false)
    }

    // MARK: - Helpers

    private func finish(success: Bool) {
        DispatchQueue.main.async {
            guard !self.didFinish, self.stream != nil else { return }
            self.didFinish = true
            let url = self.fileURL
            self.stream = nil
            self.fileURL = nil
            self.isRecording = false
            self.startDate = nil
            self.frameWindow?.orderOut(nil)
            self.frameWindow = nil

            let exists = url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            self.onFinish?(success && exists ? url : nil)
        }
    }

    /// Pixel size for the video: native resolution, capped at 4K for broad H.264 playback,
    /// rounded down to even numbers as the encoder requires.
    private static func outputSize(points: CGSize, scale: CGFloat) -> (width: Int, height: Int) {
        var w = points.width * scale
        var h = points.height * scale
        let fit = min(1, 3840 / max(w, 1), 2160 / max(h, 1))
        w *= fit
        h *= fit
        return (max(Int(w) & ~1, 2), max(Int(h) & ~1, 2))
    }

    /// Dashed outline around the recorded area. It belongs to Clipshot, so it isn't recorded.
    private func showFrame(around rect: NSRect) {
        let window = NSWindow(contentRect: rect.insetBy(dx: -4, dy: -4), styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.contentView = FrameView()
        window.orderFrontRegardless()
        frameWindow = window
    }
}

private final class FrameView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(rect: bounds.insetBy(dx: 1.5, dy: 1.5))
        path.lineWidth = 2
        path.setLineDash([6, 4], count: 2, phase: 0)
        NSColor.systemRed.setStroke()
        path.stroke()
    }
}
