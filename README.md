# Clipshot

Clipshot is a small menu-bar app for macOS that replaces the "screenshot, then copy it" part of CleanShot X. Press ⌘⇧4, pick a window (or press Space to drag out an area), and the image goes straight onto the clipboard. A small preview then floats in the bottom-left corner with Copy, Show in Finder and Close buttons. You can click the thumbnail to open it in Preview, or drag it into any app as a file. Each capture is also saved as a PNG in `~/Pictures/Clipshot`.

The image goes on the clipboard as real PNG data, plus a TIFF copy for older apps, so it pastes inline into Slack, WhatsApp, Mail, Notes and so on. Terminals are different: ⌘V in Ghostty pastes only text and file paths, never image data. So Clipshot also puts the saved file's path on the clipboard. ⌘V in Ghostty pastes that path, and Claude Code turns it into an image attachment, just as it does when you drag a file in from Finder. Claude Code's own Ctrl+V image paste reads the image data directly, so it works too.

## Building and installing

```bash
./build.sh            # builds build/Clipshot.app
./build.sh --install  # also copies it to ~/Applications and relaunches it
```

The build needs nothing beyond the Xcode command-line tools.

## First-run setup

macOS's own ⌘⇧4 shortcut always wins over third-party apps. Switch it off under System Settings → Keyboard → Keyboard Shortcuts… → Screenshots by unticking "Save picture of selected area as a file". Clipshot warns you at launch if that shortcut is still on.

The first capture asks for Screen Recording permission. Allow it in System Settings → Privacy & Security → Screen & System Audio Recording, then quit and reopen Clipshot from the menu-bar icon. macOS ties this permission to the app's code signature. Run `./scripts/make-signing-cert.sh` once to create a local self-signed certificate, which `build.sh` then signs with. Without it the build is ad-hoc signed, and every rebuild loses the permission. Settings will still show Clipshot as allowed, but it keeps prompting. If that happens, run `tccutil reset ScreenCapture local.clipshot.app` and grant access again.

To start Clipshot automatically, tick "Launch at Login" in the menu-bar menu.

## Menu options

| Option | Default | Effect |
|---|---|---|
| Start in Window Mode | On | The selector opens on window picking; Space switches to area selection |
| Include Window Shadow | Off | Keeps the macOS drop shadow on window captures |
| Copy File Path Too | On | Adds the file path alongside the image, so ⌘V works in terminals like Ghostty |
