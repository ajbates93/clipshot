import AppKit

enum Clipboard {
    /// Copies a capture: images as image data (+ optional file URL), anything else as a file.
    @discardableResult
    static func copy(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "png" ? copyImage(at: url) : copyFile(at: url)
    }

    /// Puts the screenshot on the general pasteboard as PNG and TIFF image data,
    /// which is what Slack, WhatsApp and Claude Code's Ctrl+V image paste read.
    /// Optionally also adds the file URL (so ⌘V in a terminal pastes the path).
    @discardableResult
    static func copyImage(at url: URL) -> Bool {
        guard let png = try? Data(contentsOf: url) else { return false }

        let item = NSPasteboardItem()
        item.setData(png, forType: .png)
        if let rep = NSBitmapImageRep(data: png),
           let tiff = rep.tiffRepresentation(using: .lzw, factor: 0) {
            item.setData(tiff, forType: .tiff)
        }
        if Settings.copyFileReference {
            item.setString(url.absoluteString, forType: .fileURL)
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }

    /// Copies the file itself, as Finder's ⌘C does: Slack and WhatsApp attach it,
    /// terminals paste its path.
    @discardableResult
    static func copyFile(at url: URL) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.writeObjects([url as NSURL])
    }

    @discardableResult
    static func copyText(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}
