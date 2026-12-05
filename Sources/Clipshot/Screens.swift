import AppKit

extension NSScreen {
    /// The screen the pointer is on (falls back to the main screen).
    static var underPointer: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? main
    }

    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// Converts a rect in global AppKit coordinates (bottom-left origin) into this screen's
    /// local coordinates with a top-left origin, as ScreenCaptureKit's `sourceRect` expects.
    func topLeftLocalRect(fromGlobal rect: NSRect) -> CGRect {
        CGRect(
            x: rect.minX - frame.minX,
            y: frame.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}
