import Foundation

/// High-speed non-recursive directory scanner with URL resource prefetching and natural sorting.
public struct DirectoryScanner: Sendable {
    private static let prefetchedKeys: Set<URLResourceKey> = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isHiddenKey,
        .fileSizeKey,
        .contentModificationDateKey
    ]

    public init() {}

    /// Scans all supported multimedia files directly inside `directoryURL`.
    public func scan(directoryURL: URL, includeHidden: Bool = false) throws -> [MediaItem] {
        let fileManager = FileManager.default
        let options: FileManager.DirectoryEnumerationOptions = includeHidden ? [] : [.skipsHiddenFiles]
        let urls = try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: Array(Self.prefetchedKeys),
            options: options
        )

        var items: [MediaItem] = []
        items.reserveCapacity(urls.count)

        for fileURL in urls {
            guard let kind = MediaKind.classify(url: fileURL) else { continue }
            let resourceValues = try? fileURL.resourceValues(forKeys: Self.prefetchedKeys)
            if resourceValues?.isDirectory == true { continue }
            if !includeHidden, resourceValues?.isHidden == true { continue }

            let size = Int64(resourceValues?.fileSize ?? 0)
            let modified = resourceValues?.contentModificationDate ?? .distantPast
            items.append(MediaItem(url: fileURL, kind: kind, fileSize: size, modifiedDate: modified))
        }

        return items
    }

    /// Applies filter, fuzzy/substring search, and natural Finder-style sorting to media items.
    public func apply(query: MediaQuery, to items: [MediaItem]) -> [MediaItem] {
        let trimmedSearch = query.searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        let filtered = items.filter { item in
            guard query.filter.matches(item.kind) else { return false }
            if trimmedSearch.isEmpty { return true }
            return item.name.localizedCaseInsensitiveContains(trimmedSearch)
                || item.fileExtension.localizedCaseInsensitiveContains(trimmedSearch)
        }

        return filtered.sorted { lhs, rhs in
            compare(lhs, rhs, by: query.sortKey, direction: query.sortDirection)
        }
    }

    private func compare(
        _ lhs: MediaItem,
        _ rhs: MediaItem,
        by key: MediaSortKey,
        direction: SortDirection
    ) -> Bool {
        let orderedAscending: Bool
        switch key {
        case .name:
            orderedAscending = compareNaturalName(lhs.name, rhs.name)
        case .dateModified:
            if lhs.modifiedDate != rhs.modifiedDate {
                orderedAscending = lhs.modifiedDate < rhs.modifiedDate
            } else {
                orderedAscending = compareNaturalName(lhs.name, rhs.name)
            }
        case .fileSize:
            if lhs.fileSize != rhs.fileSize {
                orderedAscending = lhs.fileSize < rhs.fileSize
            } else {
                orderedAscending = compareNaturalName(lhs.name, rhs.name)
            }
        case .kind:
            if lhs.kind != rhs.kind {
                orderedAscending = lhs.kind < rhs.kind
            } else {
                orderedAscending = compareNaturalName(lhs.name, rhs.name)
            }
        }
        return direction == .ascending ? orderedAscending : !orderedAscending
    }

    private func compareNaturalName(_ lhs: String, _ rhs: String) -> Bool {
        let result = lhs.localizedStandardCompare(rhs)
        if result == .orderedSame {
            return lhs < rhs
        }
        return result == .orderedAscending
    }
}
