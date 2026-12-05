import AppKit
import AVFoundation
import ImageIO

enum Thumbnail {
    /// A small, cheaply decoded thumbnail of an image file.
    static func image(at url: URL, maxPixelSize: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cgImage, size: .zero)
    }

    /// First frame of a video, delivered on the main thread (nil if it can't be read).
    static func videoFrame(at url: URL, completion: @escaping (NSImage?) -> Void) {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 800, height: 800)
        generator.generateCGImageAsynchronously(for: .zero) { cgImage, _, _ in
            let image = cgImage.map { NSImage(cgImage: $0, size: .zero) }
            DispatchQueue.main.async { completion(image) }
        }
    }

    /// Thumbnail suitable for the preview panel: the image itself, or a video's first frame.
    static func preview(for url: URL, completion: @escaping (NSImage?) -> Void) {
        if url.pathExtension.lowercased() == "mp4" {
            videoFrame(at: url) { frame in
                completion(frame ?? NSImage(systemSymbolName: "video", accessibilityDescription: nil))
            }
        } else {
            completion(NSImage(contentsOf: url))
        }
    }
}
