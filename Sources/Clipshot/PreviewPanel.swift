import AppKit

/// Floating thumbnail shown after a capture: Copy / Show in Finder / close,
/// click the image to open it, or drag it into any app as a file.
final class PreviewPanel: NSPanel {
    private static var current: PreviewPanel?

    private let fileURL: URL
    private let statusLabel = NSTextField(labelWithString: "")
    private var dismissTimer: Timer?
    private var isHovering = false

    /// Shows the preview for a capture. `thumbnail` defaults to the file itself (screenshots).
    static func show(for url: URL, thumbnail: NSImage? = nil, status: String) {
        current?.dismiss(animated: false)
        guard let image = thumbnail ?? NSImage(contentsOf: url) else { return }
        let panel = PreviewPanel(fileURL: url, image: image)
        panel.setStatus(status)
        current = panel
        panel.present()
    }

    private init(fileURL: URL, image: NSImage) {
        self.fileURL = fileURL
        super.init(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        becomesKeyOnlyIfNeeded = true

        buildContent(image: image)
    }

    // MARK: - Layout

    private func buildContent(image: NSImage) {
        let width: CGFloat = 280
        let padding: CGFloat = 12
        let thumbMaxWidth = width - padding * 2
        let thumbMaxHeight: CGFloat = 180

        // Fit the thumbnail inside the max box, keeping aspect ratio.
        let size = image.size
        let scale = min(thumbMaxWidth / max(size.width, 1), thumbMaxHeight / max(size.height, 1), 1)
        let thumbSize = NSSize(width: max(size.width * scale, 60), height: max(size.height * scale, 40))

        let background = HoverView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.masksToBounds = true
        background.onHoverChange = { [weak self] hovering in self?.hoverChanged(hovering) }

        let thumbnail = DraggableImageView(fileURL: fileURL, image: image)
        thumbnail.onClick = { [weak self] in self?.openInPreview() }
        thumbnail.onDragEnded = { [weak self] in self?.dismiss(animated: true) }
        thumbnail.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 11, weight: .medium)
        statusLabel.textColor = .secondaryLabelColor

        let copyButton = NSButton(title: "Copy", target: self, action: #selector(copyAgain))
        copyButton.bezelStyle = .rounded
        copyButton.keyEquivalent = "\r"
        let revealButton = NSButton(title: "Show in Finder", target: self, action: #selector(revealInFinder))
        revealButton.bezelStyle = .rounded
        let closeButton = NSButton(title: "Close", target: self, action: #selector(closeClicked))
        closeButton.bezelStyle = .rounded

        let buttons = NSStackView(views: [copyButton, revealButton, closeButton])
        buttons.orientation = .horizontal
        buttons.spacing = 6
        buttons.distribution = .fillEqually

        let stack = NSStackView(views: [thumbnail, statusLabel, buttons])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: padding, left: padding, bottom: padding, right: padding)
        stack.translatesAutoresizingMaskIntoConstraints = false

        background.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            stack.topAnchor.constraint(equalTo: background.topAnchor),
            stack.bottomAnchor.constraint(equalTo: background.bottomAnchor),
            thumbnail.widthAnchor.constraint(equalToConstant: thumbSize.width),
            thumbnail.heightAnchor.constraint(equalToConstant: thumbSize.height),
            buttons.widthAnchor.constraint(equalToConstant: thumbMaxWidth),
            background.widthAnchor.constraint(equalToConstant: width),
        ])

        contentView = background
        background.layoutSubtreeIfNeeded()
        setContentSize(background.fittingSize)
    }

    private func present() {
        // Bottom-left of whichever screen the pointer is on.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        setFrameOrigin(NSPoint(x: visible.minX + 20, y: visible.minY + 20))

        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            animator().alphaValue = 1
        }
        scheduleDismiss()
    }

    // MARK: - Dismissal

    private func scheduleDismiss() {
        dismissTimer?.invalidate()
        dismissTimer = Timer.scheduledTimer(withTimeInterval: Settings.previewSeconds, repeats: false) { [weak self] _ in
            guard let self, !self.isHovering else { return }
            self.dismiss(animated: true)
        }
    }

    private func hoverChanged(_ hovering: Bool) {
        isHovering = hovering
        if hovering {
            dismissTimer?.invalidate()
        } else {
            scheduleDismiss()
        }
    }

    func dismiss(animated: Bool) {
        dismissTimer?.invalidate()
        if PreviewPanel.current === self { PreviewPanel.current = nil }
        guard animated else { orderOut(nil); return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.orderOut(nil)
        })
    }

    // MARK: - Actions

    private func setStatus(_ text: String) {
        statusLabel.stringValue = text
    }

    @objc private func copyAgain() {
        setStatus(Clipboard.copy(fileURL) ? "Copied to clipboard ✓" : "Couldn't copy")
    }

    @objc private func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        dismiss(animated: true)
    }

    @objc private func closeClicked() {
        dismiss(animated: true)
    }

    private func openInPreview() {
        NSWorkspace.shared.open(fileURL)
        dismiss(animated: true)
    }
}

/// Visual-effect background that reports pointer enter/exit.
private final class HoverView: NSVisualEffectView {
    var onHoverChange: ((Bool) -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) { onHoverChange?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChange?(false) }
}

/// Thumbnail that opens on click and can be dragged out as a file.
private final class DraggableImageView: NSImageView, NSDraggingSource {
    var onClick: (() -> Void)?
    var onDragEnded: (() -> Void)?

    private let fileURL: URL
    private var mouseDownPoint: NSPoint?
    private var didDrag = false

    init(fileURL: URL, image: NSImage) {
        self.fileURL = fileURL
        super.init(frame: .zero)
        self.image = image
        imageScaling = .scaleProportionallyUpOrDown
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor
        toolTip = "Click to open · drag into any app"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = event.locationInWindow
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didDrag, let start = mouseDownPoint else { return }
        let p = event.locationInWindow
        guard hypot(p.x - start.x, p.y - start.y) > 4 else { return }
        didDrag = true

        let item = NSDraggingItem(pasteboardWriter: fileURL as NSURL)
        item.setDraggingFrame(bounds, contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        if !didDrag { onClick?() }
        mouseDownPoint = nil
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if operation != [] { onDragEnded?() }
    }
}
