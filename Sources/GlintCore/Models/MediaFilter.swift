import Foundation

/// Filter category for the active directory's media list.
public enum MediaFilterKind: String, CaseIterable, Sendable, Hashable {
    case all
    case image
    case video
    case audio

    public var title: String {
        switch self {
        case .all: return "All"
        case .image: return "Images"
        case .video: return "Videos"
        case .audio: return "Audio"
        }
    }

    public var symbolName: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .image: return "photo"
        case .video: return "film"
        case .audio: return "music.note"
        }
    }

    public func matches(_ kind: MediaKind) -> Bool {
        switch self {
        case .all: return true
        case .image: return kind == .image
        case .video: return kind == .video
        case .audio: return kind == .audio
        }
    }
}

/// Supported sorting keys for directory media items.
public enum MediaSortKey: String, CaseIterable, Sendable, Hashable {
    case name
    case dateModified
    case fileSize
    case kind

    public var title: String {
        switch self {
        case .name: return "Name"
        case .dateModified: return "Date Modified"
        case .fileSize: return "File Size"
        case .kind: return "Media Type"
        }
    }
}

/// Direction for sorting media items.
public enum SortDirection: String, Sendable, Hashable {
    case ascending
    case descending

    public var toggled: SortDirection {
        self == .ascending ? .descending : .ascending
    }
}

/// Combined query state used to filter and sort directory items.
public struct MediaQuery: Equatable, Sendable {
    public var filter: MediaFilterKind
    public var sortKey: MediaSortKey
    public var sortDirection: SortDirection
    public var searchText: String
    public var includeHidden: Bool

    public init(
        filter: MediaFilterKind = .all,
        sortKey: MediaSortKey = .name,
        sortDirection: SortDirection = .ascending,
        searchText: String = "",
        includeHidden: Bool = false
    ) {
        self.filter = filter
        self.sortKey = sortKey
        self.sortDirection = sortDirection
        self.searchText = searchText
        self.includeHidden = includeHidden
    }
}
