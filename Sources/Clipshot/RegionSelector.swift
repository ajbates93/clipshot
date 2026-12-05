import AppKit

/// Full-screen overlay for dragging out a rectangle (used to pick a recording area).
/// The built-in selector can't hand back a bare rectangle, so this is our own.
final class RegionSelector {
    typealias Result = (rect: NSRect, screen: NSScreen)

    private static var active: RegionSelector?

    private var windows: [NSWindow] = []
    private let completion: (Result?) -> Void

    /// Calls `completion` with the chosen rect in global AppKit coordinates, or nil on Esc.
    static func select(hint: String, completion: @escaping (Result?) -> Void) {
        guard active == nil else { return }
        let selector = RegionSelector(completion: completion)
        active = selector
        selector.begin(hint: hint)
    }

    private init(completion: @escaping (Result?) -> Void) {
        self.completion = completion
    }

    private func begin(hint: String) {
        NSApp.activate(ignoringOtherApps: true)
        let pointerScreen = NSScreen.underPointer

        for screen in NSScreen.screens {
            let window = OverlayWindow(screen: screen)
            let view = SelectionView(frame: NSRect(origin: .zero, size: screen.frame.size), hint: hint)
            view.onFinish = { [weak self] local in
                let global = local.map { $0.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY) }
                self?.finish(global.map { ($0, screen) })
            }
            window.contentView = view
            window.orderFrontRegardless()
            windows.append(window)
            if screen == pointerScreen {
                window.makeKeyAndOrderFront(nil)
                window.makeFirstResponder(view)
            }
        }
    }

    private func finish(_ result: Result?) {
        windows.forEach { $0.orderOut(nil) }
        windows = []
        RegionSelector.active = nil
        completion(result)
    }
}

private final class OverlayWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }
}

private final class SelectionView: NSView {
    var onFinish: ((NSRect?) -> Void)?

    private let hint: String
    private var start: NSPoint?
    private var current: NSPoint?

    init(frame: NSRect, hint: String) {
        self.hint = hint
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var selection: NSRect? {
        guard let start, let current else { return nil }
        return NSRect(
            x: min(start.x, current.x), y: min(start.y, current.y),
            width: abs(start.x - current.x), height: abs(start.y - current.y)
        ).integral
    }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    override func draw(_ dirtyRect: NSRect) {
        // Dim everything except the selection.
        let dim = NSBezierPath(rect: bounds)
        if let selection {
            dim.append(NSBezierPath(rect: selection))
            dim.windingRule = .evenOdd
        }
        NSColor.black.withAlphaComponent(0.35).setFill()
        dim.fill()

        if let selection {
            NSColor.white.setStroke()
            let border = NSBezierPath(rect: selection.insetBy(dx: -0.5, dy: -0.5))
            border.lineWidth = 1
            border.stroke()
            drawLabel("\(Int(selection.width)) × \(Int(selection.height))",
                      at: NSPoint(x: selection.minX, y: selection.minY - 24))
        } else {
            let size = (hint as NSString).size(withAttributes: Self.labelAttributes)
            drawLabel(hint, at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY))
        }
    }

    private static let labelAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 13, weight: .medium),
        .foregroundColor: NSColor.white,
    ]

    private func drawLabel(_ text: String, at point: NSPoint) {
        let string = text as NSString
        let size = string.size(withAttributes: Self.labelAttributes)
        let origin = NSPoint(x: max(point.x, 4), y: max(point.y, 4))
        let box = NSRect(x: origin.x, y: origin.y, width: size.width + 12, height: size.height + 6)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5).fill()
        string.draw(at: NSPoint(x: box.minX + 6, y: box.minY + 3), withAttributes: Self.labelAttributes)
    }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        current = start
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        current = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        current = convert(event.locationInWindow, from: nil)
        if let selection, selection.width >= 8, selection.height >= 8 {
            onFinish?(selection)
        } else {
            start = nil
            current = nil
            needsDisplay = true
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onFinish?(nil) } // Esc
    }
}
