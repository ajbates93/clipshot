import AppKit
import QuartzCore

/// Floating thumbnail shown after a capture: Copy / Show in Finder / Close,
/// click the image to open it, or drag it into any app as a file.
///
/// Previews stay on screen until acted on. Several captures stack in the bottom-left
/// corner, newest at the bottom; older ones are pushed up and slide back down when
/// one below them is dismissed.
final class PreviewPanel: NSPanel {
    // MARK: - Stack

    /// On-screen previews, newest first (index 0 sits in the corner).
    private static var stack: [PreviewPanel] = []

    private static let margin: CGFloat = 20
    private static let spacing: CGFloat = 10
    private static let slideDistance: CGFloat = 40
    /// Fast start, long gentle settle.
    private static let easeOut = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)

    /// Shows the preview for a capture. `thumbnail` defaults to the file itself (screenshots).
    static func show(for url: URL, thumbnail: NSImage? = nil, status: String) {
        guard let image = thumbnail ?? NSImage(contentsOf: url) else { return }
        let panel = PreviewPanel(fileURL: url, image: image)
        panel.setStatus(status)

        let visible = (NSScreen.underPointer ?? NSScreen.main)?.visibleFrame ?? .zero
        anchor = visible
        stack.insert(panel, at: 0)
        dropOverflow(in: visible)

        // Enter from the left, fading in, while the rest of the stack moves up.
        let target = frames(in: visible)[0]
        panel.setFrame(target.offsetBy(dx: -slideDistance, dy: 0), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        layout(animated: true)
    }

    static func dismissAll() {
        stack.forEach { $0.dismiss() }
    }

    /// Used by SelfTest to exercise the gap-closing animation.
    static func dismissMiddleForTesting() {
        if stack.count >= 3 { stack[1].dismiss() }
    }

    /// The visible frame of the screen the stack lives on (the screen of the latest capture).
    private static var anchor: NSRect = .zero

    /// Target frames for the current stack, bottom-up from the corner.
    private static func frames(in visible: NSRect) -> [NSRect] {
        var y = visible.minY + margin
        return stack.map { panel in
            let frame = NSRect(x: visible.minX + margin, y: y, width: panel.frame.width, height: panel.frame.height)
            y += panel.frame.height + spacing
            return frame
        }
    }

    /// Dismisses the oldest previews that would no longer fit on screen.
    private static func dropOverflow(in visible: NSRect) {
        while stack.count > 1, let top = frames(in: visible).last, top.maxY > visible.maxY - margin {
            stack.last?.dismiss(relayout: false) // show() lays out the stack right after
        }
    }

    private static func layout(animated: Bool) {
        let targets = frames(in: anchor)
        guard animated else {
            zip(stack, targets).forEach { $0.setFrame($1, display: true); $0.alphaValue = 1 }
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.45
            context.timingFunction = easeOut
            context.allowsImplicitAnimation = true
            for (panel, target) in zip(stack, targets) {
                panel.animator().setFrame(target, display: true)
                panel.animator().alphaValue = 1
            }
        }
    }

    // MARK: - Panel

    private let fileURL: URL
    private let statusLabel = NSTextField(labelWithString: "")
    private var isDismissing = false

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
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        becomesKeyOnlyIfNeeded = true

        buildContent(image: image)
    }

    private func buildContent(image: NSImage) {
        let width: CGFloat = 280
        let padding: CGFloat = 12
        let thumbMaxWidth = width - padding * 2
        let thumbMaxHeight: CGFloat = 160

        // Fit the thumbnail inside the max box, keeping aspect ratio.
        let size = image.size
        let scale = min(thumbMaxWidth / max(size.width, 1), thumbMaxHeight / max(size.height, 1), 1)
        let thumbSize = NSSize(width: max(size.width * scale, 60), height: max(size.height * scale, 40))

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.masksToBounds = true

        let thumbnail = DraggableImageView(fileURL: fileURL, image: image)
        thumbnail.onClick = { [weak self] in self?.openFile() }
        thumbnail.onDragEnded = { [weak self] in self?.dismiss() }
        thumbnail.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 11, weight: .medium)
        statusLabel.textColor = .secondaryLabelColor

        let copyButton = NSButton(title: "Copy", target: self, action: #selector(copyClicked))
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

    /// Slides this preview out to the left and closes the gap it leaves.
    func dismiss(relayout: Bool = true) {
        guard !isDismissing else { return }
        isDismissing = true
        PreviewPanel.stack.removeAll { $0 === self }

        let exit = frame.offsetBy(dx: -PreviewPanel.slideDistance, dy: 0)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().setFrame(exit, display: true)
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.orderOut(nil)
        })
        if relayout { PreviewPanel.layout(animated: true) }
    }

    // MARK: - Actions

    private func setStatus(_ text: String) {
        statusLabel.stringValue = text
    }

    @objc private func copyClicked() {
        if Clipboard.copy(fileURL) {
            dismiss()
        } else {
            setStatus("Couldn't copy, try again")
        }
    }

    @objc private func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        dismiss()
    }

    @objc private func closeClicked() {
        dismiss()
    }

    private func openFile() {
        NSWorkspace.shared.open(fileURL)
        dismiss()
    }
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
