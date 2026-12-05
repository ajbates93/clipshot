import AppKit

enum Clipboard {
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
}
