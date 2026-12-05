import AppKit
import Carbon.HIToolbox
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?

    private var windowModeItem: NSMenuItem!
    private var shadowItem: NSMenuItem!
    private var fileRefItem: NSMenuItem!
    private var loginItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.registerDefaults()
        setUpStatusItem()

        hotKey = HotKey(keyCode: kVK_ANSI_4, modifiers: cmdKey | shiftKey) { [weak self] in
            self?.takeScreenshot()
        }
        if hotKey == nil {
            alert(
                "Couldn't register ⌘⇧4",
                "Another app has already claimed this shortcut. You can still capture from the menu bar icon."
            )
        }

        warnIfSystemShortcutEnabled()

        // Ask for Screen Recording up front so the first capture isn't just the wallpaper.
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
        }
    }

    // MARK: - Capture

    @objc func takeScreenshot() {
        Capture.interactive { url in
            guard let url else { return }
            let copied = Clipboard.copyImage(at: url)
            PreviewPanel.show(for: url, copied: copied)
        }
    }

    // MARK: - Menu

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Clipshot")
            button.image?.isTemplate = true
        }

        let menu = NSMenu()
        menu.delegate = self

        let capture = NSMenuItem(title: "Take Screenshot", action: #selector(takeScreenshot), keyEquivalent: "4")
        capture.keyEquivalentModifierMask = [.command, .shift]
        capture.target = self
        menu.addItem(capture)
        menu.addItem(.separator())

        windowModeItem = item("Start in Window Mode", #selector(toggleWindowMode))
        shadowItem = item("Include Window Shadow", #selector(toggleShadow))
        fileRefItem = item("Copy File Path Too (for ⌘V in terminals)", #selector(toggleFileRef))
        [windowModeItem, shadowItem, fileRefItem].forEach(menu.addItem)
        menu.addItem(.separator())

        menu.addItem(item("Open Screenshots Folder", #selector(openFolder)))
        loginItem = item("Launch at Login", #selector(toggleLaunchAtLogin))
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Clipshot", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        windowModeItem.state = Settings.startInWindowMode ? .on : .off
        shadowItem.state = Settings.includeWindowShadow ? .on : .off
        fileRefItem.state = Settings.copyFileReference ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggleWindowMode() { Settings.startInWindowMode.toggle() }
    @objc private func toggleShadow() { Settings.includeWindowShadow.toggle() }
    @objc private func toggleFileRef() { Settings.copyFileReference.toggle() }

    @objc private func openFolder() {
        let folder = Settings.screenshotsFolder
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

    // MARK: - Helpers

    /// The system's own ⌘⇧4 (symbolic hotkey 30) wins over ours unless it's switched off.
    private func warnIfSystemShortcutEnabled() {
        let prefs = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString)
        let hotkeys = prefs as? [String: Any]
        let entry = hotkeys?["30"] as? [String: Any]
        let enabled = (entry?["enabled"] as? Bool) ?? true   // missing entry = system default (on)
        guard enabled else { return }

        let response = alert(
            "Turn off the system ⌘⇧4 shortcut",
            "macOS is still using ⌘⇧4 for its own screenshot tool, so it will take priority over Clipshot.\n\n"
                + "In System Settings → Keyboard → Keyboard Shortcuts… → Screenshots, untick "
                + "“Save picture of selected area as a file”.",
            buttons: ["Open Keyboard Settings", "Later"]
        )
        if response == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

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
