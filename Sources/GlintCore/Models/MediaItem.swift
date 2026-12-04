import Foundation

/// Immutable representation of a single multimedia file in the active directory.
public struct MediaItem: Identifiable, Hashable, Sendable {
    public let url: URL
    public let name: String
    public let fileExtension: String
    public let kind: MediaKind
    public let fileSize: Int64
    public let modifiedDate: Date

    public var id: URL { url }

    public init(
        url: URL,
        kind: MediaKind,
        fileSize: Int64 = 0,
        modifiedDate: Date = .distantPast
    ) {
        self.url = url.standardizedFileURL
        self.name = url.lastPathComponent
        self.fileExtension = url.pathExtension.lowercased()
        self.kind = kind
        self.fileSize = max(0, fileSize)
        self.modifiedDate = modifiedDate
    }

    public var isAnimatedCandidate: Bool {
        fileExtension == "gif" || fileExtension == "webp" || fileExtension == "apng"
    }

    public var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
}
