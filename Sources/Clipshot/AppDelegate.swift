import AppKit
import Carbon.HIToolbox
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var menu: NSMenu!
    private var recentMenu: NSMenu!
    private var shadowItem: NSMenuItem!
    private var fileRefItem: NSMenuItem!
    private var loginItem: NSMenuItem!

    private var hotKeys: [HotKey] = []
    private let recorder = Recorder()
    private var recordingTimer: Timer?
    private var isStartingRecording = false

    /// A capture mode with its global hotkey (always ⌘⇧ + key, optionally ⌥).
    private struct Shortcut {
        let title: String
        let key: String
        let keyCode: Int
        let option: Bool
        let action: Selector
    }

    /// Menu groups, top to bottom.
    private lazy var shortcuts: [[Shortcut]] = [
        [
            Shortcut(title: "Capture Window", key: "4", keyCode: kVK_ANSI_4, option: false, action: #selector(captureWindow)),
            Shortcut(title: "Capture Area", key: "4", keyCode: kVK_ANSI_4, option: true, action: #selector(captureArea)),
            Shortcut(title: "Capture Screen", key: "3", keyCode: kVK_ANSI_3, option: false, action: #selector(captureScreen)),
            Shortcut(title: "Copy Text from Area", key: "2", keyCode: kVK_ANSI_2, option: false, action: #selector(copyTextFromArea)),
        ],
        [
            Shortcut(title: "Record Screen", key: "5", keyCode: kVK_ANSI_5, option: false, action: #selector(recordScreen)),
            Shortcut(title: "Record Area", key: "5", keyCode: kVK_ANSI_5, option: true, action: #selector(recordArea)),
        ],
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.registerDefaults()
        if SelfTest.runIfRequested(recorder: recorder) { return }

        recorder.onFinish = { [weak self] url in self?.recordingFinished(url) }
        setUpStatusItem()
        registerHotKeys()
        warnIfSystemShortcutsEnabled()

        // Ask for Screen Recording up front so the first capture isn't just the wallpaper.
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
        }
    }

    // MARK: - Screenshots

    @objc private func captureWindow() { screenshot(.window) }
    @objc private func captureArea() { screenshot(.area) }
    @objc private func captureScreen() { screenshot(.screen) }

    private func screenshot(_ mode: ScreenshotMode) {
        let url = Settings.newCaptureURL(prefix: "Screenshot", ext: "png")
        Screenshot.take(mode, to: url) { [weak self] url in
            guard let url else { return }
            self?.deliver(url)
        }
    }

    /// Copies a finished capture, remembers it, and shows the preview.
    private func deliver(_ url: URL, recordInRecents: Bool = true) {
        if recordInRecents { RecentCaptures.add(url) }
        let copied = Clipboard.copy(url)
        let status = copied ? "Copied to clipboard" : "Couldn't copy, try again"
        Thumbnail.preview(for: url) { thumbnail in
            PreviewPanel.show(for: url, thumbnail: thumbnail, status: status)
        }
    }

    // MARK: - Text (OCR)

    @objc private func copyTextFromArea() {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipshot-ocr-\(UUID().uuidString).png")
        Screenshot.take(.area, to: temp) { url in
            guard let url else { return }
            TextRecognizer.recognize(imageAt: url) { text in
                try? FileManager.default.removeItem(at: url)
                guard !text.isEmpty else {
                    Toast.show("No text found", symbol: "text.viewfinder")
                    return
                }
                Clipboard.copyText(text)
                let lines = text.components(separatedBy: "\n").count
                Toast.show("Copied \(lines) line\(lines == 1 ? "" : "s") of text", symbol: "doc.on.clipboard")
            }
        }
    }

    // MARK: - Recording

    @objc private func recordScreen() {
        if recorder.isRecording { stopRecording(); return }
        guard let screen = NSScreen.underPointer else { return }
        startRecording(screen: screen, rect: nil)
    }

    @objc private func recordArea() {
        if recorder.isRecording { stopRecording(); return }
        RegionSelector.select(hint: "Drag to choose the area to record · Esc to cancel") { [weak self] result in
            guard let result else { return }
            self?.startRecording(screen: result.screen, rect: result.rect)
        }
    }

    private func startRecording(screen: NSScreen, rect: NSRect?) {
        guard !isStartingRecording, !recorder.isRecording else { return }
        isStartingRecording = true
        Task { @MainActor in
            defer { self.isStartingRecording = false }
            do {
                try await self.recorder.start(screen: screen, rect: rect)
                self.showRecordingState()
            } catch {
                self.alert("Couldn't start recording", error.localizedDescription)
            }
        }
    }

    @objc private func stopRecording() {
        guard recorder.isRecording else { return }
        recordingTimer?.invalidate()
        statusItem.button?.title = " Saving…"
        statusItem.button?.action = nil
        recorder.stop()
    }

    private func recordingFinished(_ url: URL?) {
        restoreMenuState()
        guard let url else {
            alert("Recording failed", "The recording couldn't be saved.")
            return
        }
        deliver(url)
    }

    /// While recording, the menu-bar icon becomes a red stop button with a timer.
    private func showRecordingState() {
        guard let button = statusItem.button else { return }
        statusItem.menu = nil
        statusItem.length = NSStatusItem.variableLength
        button.image = NSImage(systemSymbolName: "stop.circle.fill", accessibilityDescription: "Stop recording")
        button.contentTintColor = .systemRed
        button.imagePosition = .imageLeading
        button.title = " 0:00"
        button.target = self
        button.action = #selector(stopRecording)

        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, let start = self.recorder.startDate else { return }
            let seconds = Int(Date().timeIntervalSince(start))
            self.statusItem.button?.title = String(format: " %d:%02d", seconds / 60, seconds % 60)
        }
        Toast.show("Recording · ⌘⇧5 or the menu-bar ■ to stop", symbol: "record.circle", duration: 2.5)
    }

    private func restoreMenuState() {
        recordingTimer?.invalidate()
        recordingTimer = nil
        guard let button = statusItem.button else { return }
        statusItem.length = NSStatusItem.squareLength
        button.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Clipshot")
        button.image?.isTemplate = true
        button.contentTintColor = nil
        button.title = ""
        button.action = nil
        statusItem.menu = menu
    }

    // MARK: - Menu

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        menu = NSMenu()
        menu.delegate = self

        for (index, group) in shortcuts.enumerated() {
            if index > 0 { menu.addItem(.separator()) }
            for shortcut in group {
                let item = NSMenuItem(title: shortcut.title, action: shortcut.action, keyEquivalent: shortcut.key)
                item.keyEquivalentModifierMask = shortcut.option ? [.command, .shift, .option] : [.command, .shift]
                item.target = self
                menu.addItem(item)
            }
        }
        menu.addItem(.separator())

        let recentItem = NSMenuItem(title: "Recent Captures", action: nil, keyEquivalent: "")
        recentMenu = NSMenu()
        recentItem.submenu = recentMenu
        menu.addItem(recentItem)
        menu.addItem(item("Open Captures Folder", #selector(openFolder)))
        menu.addItem(item("Close All Previews", #selector(closeAllPreviews)))
        menu.addItem(.separator())

        shadowItem = item("Include Window Shadow", #selector(toggleShadow))
        fileRefItem = item("Copy File Path Too (for ⌘V in terminals)", #selector(toggleFileRef))
        loginItem = item("Launch at Login", #selector(toggleLaunchAtLogin))
        [shadowItem, fileRefItem, loginItem].forEach(menu.addItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Clipshot", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        restoreMenuState()
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        shadowItem.state = Settings.includeWindowShadow ? .on : .off
        fileRefItem.state = Settings.copyFileReference ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        rebuildRecentMenu()
    }

    private func rebuildRecentMenu() {
        recentMenu.removeAllItems()
        let recents = RecentCaptures.all
        guard !recents.isEmpty else {
            let empty = NSMenuItem(title: "No captures yet", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            recentMenu.addItem(empty)
            return
        }
        for url in recents {
            let item = NSMenuItem(title: url.deletingPathExtension().lastPathComponent, action: #selector(recentClicked(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = url
            if url.pathExtension.lowercased() == "mp4" {
                item.image = NSImage(systemSymbolName: "video", accessibilityDescription: nil)
            } else if let thumb = Thumbnail.image(at: url, maxPixelSize: 96) {
                let height: CGFloat = 32
                thumb.size = NSSize(width: height * thumb.size.width / max(thumb.size.height, 1), height: height)
                item.image = thumb
            }
            recentMenu.addItem(item)
        }
        recentMenu.addItem(.separator())
        recentMenu.addItem(item("Clear Recents", #selector(clearRecents)))
    }

    @objc private func recentClicked(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        deliver(url, recordInRecents: false)
    }

    @objc private func clearRecents() { RecentCaptures.clear() }
    @objc private func closeAllPreviews() { PreviewPanel.dismissAll() }
    @objc private func toggleShadow() { Settings.includeWindowShadow.toggle() }
    @objc private func toggleFileRef() { Settings.copyFileReference.toggle() }

    @objc private func openFolder() {
        let folder = Settings.capturesFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            alert("Couldn't change Launch at Login", error.localizedDescription)
        }
    }

    // MARK: - Hotkeys

    private func registerHotKeys() {
        var failed: [String] = []
        for shortcut in shortcuts.joined() {
            let modifiers = cmdKey | shiftKey | (shortcut.option ? optionKey : 0)
            let action = shortcut.action
            if let hotKey = HotKey(keyCode: shortcut.keyCode, modifiers: modifiers, action: { [weak self] in
                _ = self?.perform(action)
            }) {
                hotKeys.append(hotKey)
            } else {
                failed.append("\(shortcut.option ? "⌥" : "")⌘⇧\(shortcut.key) (\(shortcut.title))")
            }
        }
        if !failed.isEmpty {
            alert(
                "Some shortcuts couldn't be registered",
                "Another app has already claimed: \(failed.joined(separator: ", ")). They still work from the menu-bar icon."
            )
        }
    }

    /// macOS's own screenshot shortcuts win over ours unless they're switched off.
    private func warnIfSystemShortcutsEnabled() {
        // Symbolic hotkey IDs for the system screenshot shortcuts we reuse.
        let systemShortcuts: [(id: String, name: String)] = [
            ("28", "Save picture of screen as a file (⌘⇧3)"),
            ("30", "Save picture of selected area as a file (⌘⇧4)"),
            ("184", "Screenshot and recording options (⌘⇧5)"),
        ]
        let prefs = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString)
        let hotkeys = prefs as? [String: Any]
        let enabled = systemShortcuts.filter { shortcut in
            let entry = hotkeys?[shortcut.id] as? [String: Any]
            return (entry?["enabled"] as? Bool) ?? true // missing entry = system default (on)
        }
        guard !enabled.isEmpty else { return }

        let response = alert(
            "Turn off the system screenshot shortcuts",
            "macOS is still using these shortcuts, so they take priority over Clipshot:\n\n"
                + enabled.map { "• \($0.name)" }.joined(separator: "\n")
                + "\n\nUntick them in System Settings → Keyboard → Keyboard Shortcuts… → Screenshots.",
            buttons: ["Open Keyboard Settings", "Later"]
        )
        if response == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Helpers

    @discardableResult
    private func alert(_ title: String, _ message: String, buttons: [String] = ["OK"]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        buttons.forEach { alert.addButton(withTitle: $0) }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}
