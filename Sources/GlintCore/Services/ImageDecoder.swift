import AppKit
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import QuickLookThumbnailing

/// Decoded image payload supporting both static images and animated GIF/WebP/APNG sequences.
public struct DecodedImage: @unchecked Sendable {
    public let cgImage: CGImage
    public let pixelSize: CGSize
    public let animatedFrames: [AnimatedFrame]?

    public struct AnimatedFrame: @unchecked Sendable {
        public let image: CGImage
        public let duration: TimeInterval
    }

    public init(cgImage: CGImage, animatedFrames: [AnimatedFrame]? = nil) {
        self.cgImage = cgImage
        self.pixelSize = CGSize(width: cgImage.width, height: cgImage.height)
        self.animatedFrames = animatedFrames
    }

    public var isAnimated: Bool {
        (animatedFrames?.count ?? 0) > 1
    }
}

/// Hardware-accelerated, non-blocking ImageIO + QuickLookThumbnailing decoder.
public enum ImageDecoder {
    private static let maxAnimatedFrames = 240

    /// Dedicated GCD queue so blocking C ImageIO calls NEVER starve Swift's cooperative thread pool.
    private static let decodeQueue = DispatchQueue(
        label: "com.yanglichuan.glint.decode",
        qos: .userInitiated,
        attributes: .concurrent
    )

    /// Decodes a full-resolution image off the cooperative pool with immediate decompression.
    public static func decodeFullImageAsync(from url: URL) async -> DecodedImage? {
        await withCheckedContinuation { continuation in
            decodeQueue.async {
                continuation.resume(returning: decodeFullImage(from: url))
            }
        }
    }

    /// Synchronous full-resolution decoder.
    public static func decodeFullImage(from url: URL) -> DecodedImage? {
        if url.pathExtension.lowercased() == "svg" {
            return decodeVectorFallback(from: url)
        }

        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return decodeVectorFallback(from: url)
        }

        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 0 else { return nil }

        let decodeOptions: [CFString: Any] = [
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceShouldCache: true
        ]

        guard let firstImage = CGImageSourceCreateImageAtIndex(source, 0, decodeOptions as CFDictionary) else {
            return nil
        }

        if frameCount > 1 {
            let frames = decodeAnimatedFrames(from: source, count: min(frameCount, maxAnimatedFrames))
            return DecodedImage(cgImage: firstImage, animatedFrames: frames)
        }

        return DecodedImage(cgImage: firstImage)
    }

    /// Ultra-fast thumbnail generator: uses macOS QuickLookThumbnailing (out-of-process, system-cached)
    /// first, with non-blocking ImageIO / AVFoundation fallback.
    public static func decodeThumbnail(from url: URL, kind: MediaKind, maxPixelSize: Int = 320) async -> CGImage? {
        // 1. Fast path: macOS QuickLookThumbnailing daemon (Finder-speed, out-of-process, handles huge PNG & MP4)
        if let qlImage = await quickLookThumbnail(for: url, maxPixelSize: maxPixelSize) {
            return qlImage
        }

        // 2. Fallback on dedicated GCD queue (never blocks Swift concurrency pool)
        switch kind {
        case .image:
            return await withCheckedContinuation { continuation in
                decodeQueue.async {
                    continuation.resume(returning: decodeImageThumbnail(from: url, maxPixelSize: maxPixelSize))
                }
            }
        case .video:
            return await decodeVideoThumbnail(from: url, maxPixelSize: maxPixelSize)
        case .audio:
            return await decodeAudioArtwork(from: url, maxPixelSize: maxPixelSize)
        }
    }

    private static func quickLookThumbnail(for url: URL, maxPixelSize: Int) async -> CGImage? {
        let size = CGSize(width: maxPixelSize, height: maxPixelSize)
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: 2.0,
            representationTypes: .thumbnail
        )
        return await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
                continuation.resume(returning: rep?.cgImage)
            }
        }
    }

    /// Extracts EXIF, color profile, and dimensions; histogram is optional so it is only computed lazily.
    public static func extractImageMetadata(
        from url: URL,
        decodedImage: CGImage?,
        includeHistogram: Bool = false
    ) -> MediaMetadata {
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        let properties = source.flatMap {
            CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any]
        } ?? [:]

        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]

        let width = (properties[kCGImagePropertyPixelWidth] as? Int) ?? decodedImage?.width
        let height = (properties[kCGImagePropertyPixelHeight] as? Int) ?? decodedImage?.height
        let bitDepth = properties[kCGImagePropertyDepth] as? Int
        let profileName = properties[kCGImagePropertyProfileName] as? String
        let frameCount = source.map { CGImageSourceGetCount($0) }

        let camera = [tiff[kCGImagePropertyTIFFMake] as? String, tiff[kCGImagePropertyTIFFModel] as? String]
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        let aperture = (exif[kCGImagePropertyExifFNumber] as? Double).map { String(format: "f/%.1f", $0) }
        let shutter = (exif[kCGImagePropertyExifExposureTime] as? Double).map(formatShutterSpeed)
        let isoList = exif[kCGImagePropertyExifISOSpeedRatings] as? [Int]
        let iso = isoList?.first.map { "ISO \($0)" }
        let focal = (exif[kCGImagePropertyExifFocalLength] as? Double).map { String(format: "%.0f mm", $0) }
        let lens = exif[kCGImagePropertyExifLensModel] as? String
        let dateTaken = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        let histogram = includeHistogram ? decodedImage.flatMap { computeHistogram(for: $0) } : nil

        return MediaMetadata(
            pixelWidth: width,
            pixelHeight: height,
            colorProfile: profileName,
            bitDepth: bitDepth,
            frameCount: frameCount,
            cameraModel: camera.isEmpty ? nil : camera,
            lensModel: lens,
            aperture: aperture,
            shutterSpeed: shutter,
            iso: iso,
            focalLength: focal,
            captureDate: dateTaken,
            histogram: histogram
        )
    }

    private static func decodeImageThumbnail(from url: URL, maxPixelSize: Int) -> CGImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return decodeVectorFallback(from: url)?.cgImage
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
    }

    private static func decodeVideoThumbnail(from url: URL, maxPixelSize: Int) async -> CGImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
        let targetTime = CMTime(seconds: 0.5, preferredTimescale: 600)
        if let result = try? await generator.image(at: targetTime) {
            return result.image
        }
        return try? await generator.image(at: .zero).image
    }

    private static func decodeAudioArtwork(from url: URL, maxPixelSize: Int) async -> CGImage? {
        let asset = AVURLAsset(url: url)
        guard let metadata = try? await asset.load(.commonMetadata) else { return nil }
        for item in metadata where item.commonKey == .commonKeyArtwork {
            guard let rawData = try? await item.load(.dataValue),
                  let source = CGImageSourceCreateWithData(rawData as CFData, nil) else {
                continue
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                kCGImageSourceShouldCacheImmediately: true
            ]
            if let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                return thumb
            }
        }
        return nil
    }

    private static func decodeAnimatedFrames(
        from source: CGImageSource,
        count: Int
    ) -> [DecodedImage.AnimatedFrame] {
        var frames: [DecodedImage.AnimatedFrame] = []
        frames.reserveCapacity(count)
        let options: [CFString: Any] = [kCGImageSourceShouldCacheImmediately: true]
        for idx in 0..<count {
            guard let img = CGImageSourceCreateImageAtIndex(source, idx, options as CFDictionary) else {
                continue
            }
            let delay = frameDuration(for: source, at: idx)
            frames.append(DecodedImage.AnimatedFrame(image: img, duration: delay))
        }
        return frames
    }

    private static func frameDuration(for source: CGImageSource, at index: Int) -> TimeInterval {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else {
            return 0.1
        }
        let gifDict = props[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let webpDict = props[kCGImagePropertyWebPDictionary] as? [CFString: Any]
        let pngDict = props[kCGImagePropertyPNGDictionary] as? [CFString: Any]

        let delay = (gifDict?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gifDict?[kCGImagePropertyGIFDelayTime] as? Double)
            ?? (webpDict?[kCGImagePropertyWebPUnclampedDelayTime] as? Double)
            ?? (webpDict?[kCGImagePropertyWebPDelayTime] as? Double)
            ?? (pngDict?[kCGImagePropertyAPNGUnclampedDelayTime] as? Double)
            ?? (pngDict?[kCGImagePropertyAPNGDelayTime] as? Double)
            ?? 0.1
        return delay < 0.016 ? 0.1 : delay
    }

    private static func decodeVectorFallback(from url: URL) -> DecodedImage? {
        guard let nsImage = NSImage(contentsOf: url) else { return nil }
        var rect = CGRect(origin: .zero, size: nsImage.size)
        guard let cg = nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
        return DecodedImage(cgImage: cg)
    }

    private static func formatShutterSpeed(_ seconds: Double) -> String {
        guard seconds > 0 else { return "—" }
        if seconds >= 1.0 {
            return String(format: "%.1fs", seconds)
        }
        let denominator = Int((1.0 / seconds).rounded())
        return "1/\(max(1, denominator))s"
    }

    /// Computes a fast 64-bin RGB + luminance histogram by downsampling to 128x128 (or cropped slice for huge images).
    public static func computeHistogram(for image: CGImage, bins: Int = 64) -> MediaMetadata.Histogram? {
        let sampleSize = 128
        let bytesPerPixel = 4
        let bytesPerRow = sampleSize * bytesPerPixel
        var buffer = [UInt8](repeating: 0, count: sampleSize * bytesPerRow)

        guard let context = CGContext(
            data: &buffer,
            width: sampleSize,
            height: sampleSize,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        // For extreme-aspect images (e.g. 610 x 78,189), sample the top 4096px to keep histogram <2ms.
        let sourceImage: CGImage
        if image.height > 4096 {
            sourceImage = image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: 4096)) ?? image
        } else {
            sourceImage = image
        }

        context.interpolationQuality = .low
        context.draw(sourceImage, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        var rBins = [Float](repeating: 0, count: bins)
        var gBins = [Float](repeating: 0, count: bins)
        var bBins = [Float](repeating: 0, count: bins)
        var lBins = [Float](repeating: 0, count: bins)

        let scale = Float(bins - 1) / 255.0
        for idx in stride(from: 0, to: buffer.count, by: 4) {
            let r = Float(buffer[idx])
            let g = Float(buffer[idx + 1])
            let b = Float(buffer[idx + 2])
            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            rBins[Int(r * scale)] += 1
            gBins[Int(g * scale)] += 1
            bBins[Int(b * scale)] += 1
            lBins[Int(lum * scale)] += 1
        }

        let peak = max(rBins.max() ?? 1, gBins.max() ?? 1, bBins.max() ?? 1, lBins.max() ?? 1, 1)
        return MediaMetadata.Histogram(
            red: rBins.map { $0 / peak },
            green: gBins.map { $0 / peak },
            blue: bBins.map { $0 / peak },
            luminance: lBins.map { $0 / peak }
        )
    }
}
