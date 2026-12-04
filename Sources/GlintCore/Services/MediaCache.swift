import CoreGraphics
import Dispatch
import Foundation

/// Thread-safe LRU cache with automatic neighbor prefetching and macOS memory pressure eviction.
public actor MediaCache {
    private final class DecodedImageBox: @unchecked Sendable {
        let value: DecodedImage
        init(_ value: DecodedImage) { self.value = value }
    }

    private final class ThumbnailBox: @unchecked Sendable {
        let value: CGImage
        init(_ value: CGImage) { self.value = value }
    }

    private let fullImageCache = NSCache<NSURL, DecodedImageBox>()
    private let thumbnailCache = NSCache<NSURL, ThumbnailBox>()
    private var inFlightFullTasks: [URL: Task<DecodedImage?, Never>] = [:]
    private var inFlightThumbTasks: [URL: Task<CGImage?, Never>] = [:]
    private var prefetchTasks: [URL: Task<Void, Never>] = [:]
    private let memoryPressureSource: DispatchSourceMemoryPressure

    public init(fullMemoryLimitBytes: Int = 256 * 1024 * 1024, thumbnailCountLimit: Int = 500) {
        fullImageCache.totalCostLimit = fullMemoryLimitBytes
        fullImageCache.countLimit = 24
        thumbnailCache.countLimit = thumbnailCountLimit

        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: DispatchQueue.global(qos: .utility)
        )
        self.memoryPressureSource = source
        source.setEventHandler { [weak fullImageCache, weak thumbnailCache] in
            fullImageCache?.removeAllObjects()
            thumbnailCache?.removeAllObjects()
        }
        source.resume()
    }

    deinit {
        memoryPressureSource.cancel()
    }

    public func fullImage(for url: URL) async -> DecodedImage? {
        let key = url as NSURL
        if let cached = fullImageCache.object(forKey: key) {
            return cached.value
        }

        if let existing = inFlightFullTasks[url] {
            return await existing.value
        }

        let task = Task.detached(priority: .userInitiated) {
            ImageDecoder.decodeFullImage(from: url)
        }
        inFlightFullTasks[url] = task
        let decoded = await task.value
        inFlightFullTasks[url] = nil

        if let decoded {
            let cost = Int(decoded.pixelSize.width * decoded.pixelSize.height * 4)
            fullImageCache.setObject(DecodedImageBox(decoded), forKey: key, cost: max(cost, 1))
        }
        return decoded
    }

    public func thumbnail(for item: MediaItem, maxPixelSize: Int = 320) async -> CGImage? {
        let key = item.url as NSURL
        if let cached = thumbnailCache.object(forKey: key) {
            return cached.value
        }

        if let existing = inFlightThumbTasks[item.url] {
            return await existing.value
        }

        let task = Task.detached(priority: .utility) {
            await ImageDecoder.decodeThumbnail(from: item.url, kind: item.kind, maxPixelSize: maxPixelSize)
        }
        inFlightThumbTasks[item.url] = task
        let thumb = await task.value
        inFlightThumbTasks[item.url] = nil

        if let thumb {
            thumbnailCache.setObject(ThumbnailBox(thumb), forKey: key)
        }
        return thumb
    }

    /// Prefetches images around `currentIndex` (N-2...N+3) so arrow-key flicking is instantaneous.
    public func prefetchNeighbors(around currentIndex: Int, in items: [MediaItem]) {
        guard !items.isEmpty else { return }
        let offsets = [1, 2, -1, 3, -2]
        var targetURLs = Set<URL>()

        for offset in offsets {
            let idx = currentIndex + offset
            guard items.indices.contains(idx) else { continue }
            let item = items[idx]
            guard item.kind == .image else { continue }
            targetURLs.insert(item.url)
        }

        for (url, task) in prefetchTasks where !targetURLs.contains(url) {
            task.cancel()
            prefetchTasks[url] = nil
        }

        for url in targetURLs {
            if fullImageCache.object(forKey: url as NSURL) != nil || prefetchTasks[url] != nil {
                continue
            }
            prefetchTasks[url] = Task(priority: .low) { [weak self] in
                guard !Task.isCancelled, let self else { return }
                _ = await self.fullImage(for: url)
                await self.clearPrefetchRecord(for: url)
            }
        }
    }

    public func evictAll() {
        fullImageCache.removeAllObjects()
        thumbnailCache.removeAllObjects()
        for task in prefetchTasks.values { task.cancel() }
        prefetchTasks.removeAll()
    }

    private func clearPrefetchRecord(for url: URL) {
        prefetchTasks[url] = nil
    }
}
