import CoreGraphics
import Dispatch
import Foundation

/// Lock-free NSCache-backed media cache with synchronous fast-path reads, non-blocking decoding,
/// and automatic macOS memory pressure eviction.
public final class MediaCache: @unchecked Sendable {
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
    private let stateLock = NSLock()
    private var inFlightFullTasks: [URL: Task<DecodedImage?, Never>] = [:]
    private var inFlightThumbTasks: [URL: Task<CGImage?, Never>] = [:]
    private var prefetchTasks: [URL: Task<Void, Never>] = [:]
    private let memoryPressureSource: DispatchSourceMemoryPressure

    public init(fullMemoryLimitBytes: Int = 256 * 1024 * 1024, thumbnailCountLimit: Int = 600) {
        fullImageCache.totalCostLimit = fullMemoryLimitBytes
        fullImageCache.countLimit = 18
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

    /// Zero-latency synchronous cache lookup for Grid/Filmstrip cells (prevents placeholder flicker).
    public func cachedThumbnail(for url: URL) -> CGImage? {
        thumbnailCache.object(forKey: url as NSURL)?.value
    }

    /// Zero-latency synchronous full-image cache lookup for instant arrow-key flicking.
    public func cachedFullImage(for url: URL) -> DecodedImage? {
        fullImageCache.object(forKey: url as NSURL)?.value
    }

    public func fullImage(for url: URL) async -> DecodedImage? {
        if let cached = cachedFullImage(for: url) {
            return cached
        }

        let task: Task<DecodedImage?, Never> = stateLock.withLock {
            if let existing = inFlightFullTasks[url] {
                return existing
            }
            let created = Task<DecodedImage?, Never>(priority: .userInitiated) {
                await ImageDecoder.decodeFullImageAsync(from: url)
            }
            inFlightFullTasks[url] = created
            return created
        }

        let decoded = await task.value
        stateLock.withLock {
            inFlightFullTasks[url] = nil
        }

        if let decoded {
            let cost = Int(decoded.pixelSize.width * decoded.pixelSize.height * 4)
            fullImageCache.setObject(DecodedImageBox(decoded), forKey: url as NSURL, cost: max(cost, 1))
        }
        return decoded
    }

    public func thumbnail(for item: MediaItem, maxPixelSize: Int = 320) async -> CGImage? {
        if let cached = cachedThumbnail(for: item.url) {
            return cached
        }

        let task: Task<CGImage?, Never> = stateLock.withLock {
            if let existing = inFlightThumbTasks[item.url] {
                return existing
            }
            let created = Task<CGImage?, Never>(priority: .userInitiated) {
                await ImageDecoder.decodeThumbnail(from: item.url, kind: item.kind, maxPixelSize: maxPixelSize)
            }
            inFlightThumbTasks[item.url] = created
            return created
        }

        let thumb = await task.value
        stateLock.withLock {
            inFlightThumbTasks[item.url] = nil
        }

        if let thumb {
            thumbnailCache.setObject(ThumbnailBox(thumb), forKey: item.url as NSURL)
        }
        return thumb
    }

    /// Prefetches immediate neighbor images (N+1, N-1, N+2) while skipping huge >25MB files to avoid I/O stalls.
    public func prefetchNeighbors(around currentIndex: Int, in items: [MediaItem]) {
        guard !items.isEmpty else { return }
        let offsets = [1, -1, 2]
        var targetURLs = Set<URL>()

        for offset in offsets {
            let idx = currentIndex + offset
            guard items.indices.contains(idx) else { continue }
            let item = items[idx]
            guard item.kind == .image, item.fileSize < 25_000_000 else { continue }
            targetURLs.insert(item.url)
        }

        stateLock.withLock {
            for (url, task) in prefetchTasks where !targetURLs.contains(url) {
                task.cancel()
                prefetchTasks[url] = nil
            }

            for url in targetURLs {
                if fullImageCache.object(forKey: url as NSURL) != nil || prefetchTasks[url] != nil {
                    continue
                }
                prefetchTasks[url] = Task(priority: .background) { [weak self] in
                    guard !Task.isCancelled, let self else { return }
                    _ = await self.fullImage(for: url)
                    self.stateLock.withLock {
                        self.prefetchTasks[url] = nil
                    }
                }
            }
        }
    }

    public func cancelPrefetching() {
        stateLock.withLock {
            for task in prefetchTasks.values { task.cancel() }
            prefetchTasks.removeAll()
        }
    }

    public func evictAll() {
        fullImageCache.removeAllObjects()
        thumbnailCache.removeAllObjects()
        cancelPrefetching()
    }
}
