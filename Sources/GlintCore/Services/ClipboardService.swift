import AppKit
import Foundation

/// Pure formatting helpers and NSPasteboard actions for copying paths, files, images, and snippets.
public enum ClipboardService {
    /// Escapes a file path safely for POSIX shells (zsh/bash).
    public static func shellQuotedPath(_ path: String) -> String {
        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)'"
    }

    /// Formats a Markdown image or file link for the given media item.
    public static func markdownSnippet(for item: MediaItem) -> String {
        let cleanName = item.name
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        let encodedPath = item.url.path.replacingOccurrences(of: " ", with: "%20")
        if item.kind == .image {
            return "![\(cleanName)](\(encodedPath))"
        }
        return "[\(cleanName)](\(encodedPath))"
    }

    /// Encodes image data as a Base64 Data URI string.
    public static func base64DataURI(for data: Data, fileExtension: String) -> String {
        let mime: String
        switch fileExtension.lowercased() {
        case "png": mime = "image/png"
        case "jpg", "jpeg": mime = "image/jpeg"
        case "webp": mime = "image/webp"
        case "gif": mime = "image/gif"
        case "svg": mime = "image/svg+xml"
        case "heic": mime = "image/heic"
        default: mime = "application/octet-stream"
        }
        return "data:\(mime);base64,\(data.base64EncodedString())"
    }

    @MainActor
    public static func copyText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    @MainActor
    public static func copyPath(of item: MediaItem) {
        copyText(item.url.path)
    }

    @MainActor
    public static func copyQuotedPath(of item: MediaItem) {
        copyText(shellQuotedPath(item.url.path))
    }

    @MainActor
    public static func copyFilename(of item: MediaItem) {
        copyText(item.name)
    }

    @MainActor
    public static func copyFileURL(of item: MediaItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([item.url as NSURL])
    }

    /// Copies an image as PNG + TIFF + optional source File URL for maximum macOS app compatibility.
    @MainActor
    public static func copyImage(_ image: NSImage, sourceURL: URL? = nil) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        let pbItem = NSPasteboardItem()
        if let tiffData = image.tiffRepresentation {
            pbItem.setData(tiffData, forType: .tiff)
            if let rep = NSBitmapImageRep(data: tiffData),
               let pngData = rep.representation(using: .png, properties: [:]) {
                pbItem.setData(pngData, forType: .png)
            }
        }
        if let sourceURL {
            pbItem.setString(sourceURL.absoluteString, forType: .fileURL)
        }
        pasteboard.writeObjects([pbItem])
    }

    @MainActor
    public static func copyBase64DataURI(of item: MediaItem, maxBytes: Int = 8_000_000) -> Bool {
        guard item.kind == .image, item.fileSize <= Int64(maxBytes) else { return false }
        guard let rawData = try? Data(contentsOf: item.url) else { return false }
        copyText(base64DataURI(for: rawData, fileExtension: item.fileExtension))
        return true
    }
}
