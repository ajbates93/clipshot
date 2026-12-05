# Clipshot

Clipshot is a small menu-bar app for macOS for taking screenshots and screen recordings you can paste straight away. Every screenshot or recording goes straight onto the clipboard, and a small preview appears in the bottom-left corner with Copy, Show in Finder and Close buttons. Previews stay until you act on them, and several captures stack up, newest at the bottom. You can click the thumbnail to open the capture, or drag it into any app as a file. Captures are saved in `~/Pictures/Clipshot`, and the last ten are listed under Recent Captures in the menu so you can copy them again.

## Shortcuts

| Shortcut | Action |
|---|---|
| ⌘⇧4 | Capture a window (press Space to switch to area selection) |
| ⌥⌘⇧4 | Capture an area |
| ⌘⇧3 | Capture the whole screen the pointer is on |
| ⌘⇧2 | Copy text from an area (on-device OCR) |
| ⌘⇧5 | Start or stop recording the screen the pointer is on |
| ⌥⌘⇧5 | Start or stop recording an area |

Everything is also available from the menu-bar icon. While a recording is running, the icon becomes a red stop button with a timer: click it, or press the recording shortcut again, to stop. Recordings are H.264 MP4s at native resolution, capped at 4K, with the pointer visible. Clipshot's own windows, such as the dashed outline around an area recording, never appear in the video.

## Pasting

Screenshots go on the clipboard as real PNG data, plus a TIFF copy for older apps, so they paste inline into Slack, WhatsApp, Mail, Notes and so on. Terminals are different: ⌘V in Ghostty pastes only text and file paths, never image data. So Clipshot also puts the saved file's path on the clipboard. ⌘V in Ghostty pastes that path, and Claude Code turns it into an image attachment, just as it does when you drag a file in from Finder. Claude Code's own Ctrl+V image paste reads the image data directly, so it works too.

Recordings are copied as files, the same way Finder's ⌘C copies them, so Slack and WhatsApp attach the video and terminals paste its path.

## Building and installing

```bash
./scripts/make-signing-cert.sh   # once: creates a local code-signing certificate
./build.sh                       # builds build/Clipshot.app
./build.sh --install             # also copies it to ~/Applications and relaunches it
```

The build needs only the Xcode command-line tools, and the app requires macOS 15 or later.

## First-run setup

macOS's own screenshot shortcuts always win over third-party apps. Switch them off under System Settings → Keyboard → Keyboard Shortcuts… → Screenshots. Clipshot warns you at launch if any shortcut it uses is still taken.

The first capture asks for Screen Recording permission. Allow it in System Settings → Privacy & Security → Screen & System Audio Recording, then quit and reopen Clipshot from the menu-bar icon. macOS ties this permission to the app's code signature, which is why `build.sh` signs with the certificate from `make-signing-cert.sh`. Without it the build is ad-hoc signed, and every rebuild loses the permission. Settings will still show Clipshot as allowed, but it keeps prompting. If that happens, run `tccutil reset ScreenCapture local.clipshot.app` and grant access again.

To start Clipshot automatically, tick "Launch at Login" in the menu.

## Menu options

| Option | Default | Effect |
|---|---|---|
| Include Window Shadow | Off | Keeps the macOS drop shadow on window captures |
| Copy File Path Too | On | Adds the file path alongside screenshot image data, so ⌘V works in terminals like Ghostty |
| Launch at Login | Off | Starts Clipshot when you log in |

## Testing

`open -n -W ~/Applications/Clipshot.app --args --selftest /tmp/clipshot-selftest.log` runs the non-interactive capture paths end to end: a whole-screen screenshot, a 2-second full-screen recording and a 2-second area recording. It logs the results and quits. Launch it with `open` so macOS checks Clipshot's Screen Recording permission rather than the terminal's.

## License

MIT. See [LICENSE](LICENSE).
