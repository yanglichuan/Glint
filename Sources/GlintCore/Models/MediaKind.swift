import Foundation
import UniformTypeIdentifiers

/// Supported multimedia categories handled by Glint.
public enum MediaKind: String, CaseIterable, Sendable, Hashable, Comparable {
    case image
    case video
    case audio

    public static func < (lhs: MediaKind, rhs: MediaKind) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    private var sortRank: Int {
        switch self {
        case .image: return 0
        case .video: return 1
        case .audio: return 2
        }
    }

    public var displayName: String {
        switch self {
        case .image: return "Image"
        case .video: return "Video"
        case .audio: return "Audio"
        }
    }

    public var symbolName: String {
        switch self {
        case .image: return "photo"
        case .video: return "film"
        case .audio: return "waveform"
        }
    }

    public static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "webp", "gif",
        "tiff", "tif", "bmp", "ico", "icns", "avif", "jxl",
        "svg", "raw", "dng", "cr2", "cr3", "nef", "arw", "orf", "rw2", "psd"
    ]

    public static let videoExtensions: Set<String> = [
        "mp4", "mov", "m4v", "mkv", "webm", "avi", "ts", "mts", "m2ts", "3gp", "ogv"
    ]

    public static let audioExtensions: Set<String> = [
        "mp3", "m4a", "flac", "wav", "aac", "aiff", "aif", "ogg", "opus", "alac", "caf", "wma"
    ]

    public static let allSupportedExtensions: Set<String> =
        imageExtensions.union(videoExtensions).union(audioExtensions)

    /// Classifies a file URL by extension first (fast path) and UTType fallback.
    public static func classify(url: URL) -> MediaKind? {
        let ext = url.pathExtension.lowercased()
        if !ext.isEmpty {
            if imageExtensions.contains(ext) { return .image }
            if videoExtensions.contains(ext) { return .video }
            if audioExtensions.contains(ext) { return .audio }
        }
        guard let utType = UTType(filenameExtension: ext) else { return nil }
        if utType.conforms(to: .image) { return .image }
        if utType.conforms(to: .movie) || utType.conforms(to: .video) { return .video }
        if utType.conforms(to: .audio) { return .audio }
        return nil
    }
}
