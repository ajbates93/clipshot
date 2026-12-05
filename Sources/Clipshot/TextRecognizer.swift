import AppKit
import Vision

/// On-device OCR with Apple's Vision framework.
enum TextRecognizer {
    /// Recognises text in the image at `url`. Calls `completion` on the main thread
    /// with the text (lines joined by newlines), or an empty string if none was found.
    static func recognize(imageAt url: URL, completion: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let text = recognizeSync(url)
            DispatchQueue.main.async { completion(text) }
        }
    }

    static func recognizeSync(_ url: URL) -> String {
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return "" }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Off: "correction" mangles code and terminal output (e.g. "-framework" → "- framework").
        request.usesLanguageCorrection = false
        // Use the user's system languages rather than auto-detection, which misreads
        // symbol-heavy lines as Chinese or Cyrillic (e.g. "⌘⇧2" → "38个2", "ж12").
        request.automaticallyDetectsLanguage = false
        request.recognitionLanguages = preferredRecognitionLanguages(for: request)

        do {
            try VNImageRequestHandler(cgImage: cgImage).perform([request])
        } catch {
            NSLog("Clipshot: text recognition failed: \(error)")
            return ""
        }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }

    /// The user's preferred languages that Vision supports, falling back to English.
    private static func preferredRecognitionLanguages(for request: VNRecognizeTextRequest) -> [String] {
        let supported = (try? request.supportedRecognitionLanguages()) ?? []
        let preferred = Locale.preferredLanguages.compactMap { lang -> String? in
            if supported.contains(lang) { return lang }
            let base = String(lang.prefix(2))
            return supported.first { $0.hasPrefix(base) }
        }
        var seen = Set<String>()
        let unique = preferred.filter { seen.insert($0).inserted }
        return unique.isEmpty ? ["en-US"] : unique
    }
}
