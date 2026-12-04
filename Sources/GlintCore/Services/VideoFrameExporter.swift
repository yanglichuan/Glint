import AppKit
import AVFoundation
import Foundation

/// Captures the exact current frame of a video URL as an NSImage for clipboard copy or export.
public enum VideoFrameExporter {
    public static func captureFrame(from url: URL, at time: CMTime) async -> NSImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        if let result = try? await generator.image(at: time) {
            return NSImage(
                cgImage: result.image,
                size: NSSize(width: result.image.width, height: result.image.height)
            )
        }
        return nil
    }
}
