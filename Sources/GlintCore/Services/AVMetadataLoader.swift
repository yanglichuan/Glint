import AppKit
import AVFoundation
import CoreGraphics
import Foundation

/// Extracted audio artwork and ambient accent color for the Audio Studio stage.
public struct AudioArtworkInfo: @unchecked Sendable {
    public let artwork: CGImage?
    public let accentRGB: (r: Double, g: Double, b: Double)

    public init(artwork: CGImage?, accentRGB: (r: Double, g: Double, b: Double)) {
        self.artwork = artwork
        self.accentRGB = accentRGB
    }
}

/// Async AVFoundation metadata loader for video and audio assets.
public enum AVMetadataLoader {
    public static func loadMetadata(for item: MediaItem) async -> MediaMetadata {
        let asset = AVURLAsset(url: item.url)
        let duration = (try? await asset.load(.duration)).map { CMTimeGetSeconds($0) }
        let validDuration = (duration?.isFinite == true && (duration ?? -1) >= 0) ? duration : nil

        switch item.kind {
        case .video:
            return await loadVideoMetadata(asset: asset, duration: validDuration)
        case .audio:
            return await loadAudioMetadata(asset: asset, duration: validDuration)
        case .image:
            return ImageDecoder.extractImageMetadata(from: item.url, decodedImage: nil)
        }
    }

    public static func loadAudioArtwork(for url: URL) async -> AudioArtworkInfo {
        let asset = AVURLAsset(url: url)
        guard let metadata = try? await asset.load(.commonMetadata) else {
            return AudioArtworkInfo(artwork: nil, accentRGB: (0.22, 0.74, 0.97))
        }
        for entry in metadata where entry.commonKey == .commonKeyArtwork {
            if let data = try? await entry.load(.dataValue),
               let source = CGImageSourceCreateWithData(data as CFData, nil),
               let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                let rgb = dominantColor(of: image)
                return AudioArtworkInfo(artwork: image, accentRGB: rgb)
            }
        }
        return AudioArtworkInfo(artwork: nil, accentRGB: (0.22, 0.74, 0.97))
    }

    private static func loadVideoMetadata(asset: AVURLAsset, duration: Double?) async -> MediaMetadata {
        let tracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        guard let videoTrack = tracks.first else {
            return MediaMetadata(durationSeconds: duration)
        }

        let naturalSize = (try? await videoTrack.load(.naturalSize)) ?? .zero
        let preferredTransform = (try? await videoTrack.load(.preferredTransform)) ?? .identity
        let transformed = naturalSize.applying(preferredTransform)
        let width = Int(abs(transformed.width).rounded())
        let height = Int(abs(transformed.height).rounded())

        let fps = (try? await videoTrack.load(.nominalFrameRate)).map(Double.init)
        let rate = (try? await videoTrack.load(.estimatedDataRate)).map { Int($0 / 1000.0) }
        let descriptions = (try? await videoTrack.load(.formatDescriptions)) ?? []
        let codec = descriptions.first.map(fourCCName)

        return MediaMetadata(
            pixelWidth: width > 0 ? width : nil,
            pixelHeight: height > 0 ? height : nil,
            durationSeconds: duration,
            frameRate: (fps ?? 0) > 0 ? fps : nil,
            bitrateKbps: (rate ?? 0) > 0 ? rate : nil,
            codecName: codec
        )
    }

    private static func loadAudioMetadata(asset: AVURLAsset, duration: Double?) async -> MediaMetadata {
        let tracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        let common = (try? await asset.load(.commonMetadata)) ?? []

        var sampleRate: Int?
        var channels: Int?
        var codec: String?
        var bitrate: Int?

        if let audioTrack = tracks.first {
            if let rate = try? await audioTrack.load(.estimatedDataRate), rate > 0 {
                bitrate = Int(rate / 1000.0)
            }
            if let desc = (try? await audioTrack.load(.formatDescriptions))?.first {
                codec = fourCCName(desc)
                if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee {
                    sampleRate = Int(asbd.mSampleRate)
                    channels = Int(asbd.mChannelsPerFrame)
                }
            }
        }

        let title = await commonString(in: common, key: .commonKeyTitle)
        let artist = await commonString(in: common, key: .commonKeyArtist)
        let album = await commonString(in: common, key: .commonKeyAlbumName)

        return MediaMetadata(
            durationSeconds: duration,
            bitrateKbps: bitrate,
            codecName: codec,
            sampleRateHz: sampleRate,
            channelCount: channels,
            title: title,
            artist: artist,
            album: album
        )
    }

    private static func commonString(in items: [AVMetadataItem], key: AVMetadataKey) async -> String? {
        guard let item = items.first(where: { $0.commonKey == key }) else { return nil }
        return try? await item.load(.stringValue)
    }

    private static func fourCCName(_ description: CMFormatDescription) -> String {
        let code = CMFormatDescriptionGetMediaSubType(description)
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ]
        let raw = String(bytes: bytes, encoding: .ascii)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown"
        switch raw.lowercased() {
        case "avc1": return "H.264 (AVC)"
        case "hvc1", "hev1": return "H.265 (HEVC)"
        case "vp09": return "VP9"
        case "av01": return "AV1"
        case "aac ": return "AAC"
        case ".mp3": return "MP3"
        case "flac": return "FLAC"
        case "alac": return "ALAC"
        case "lpcm": return "PCM"
        default: return raw.uppercased()
        }
    }

    private static func dominantColor(of image: CGImage) -> (r: Double, g: Double, b: Double) {
        let size = 16
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let ctx = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (0.22, 0.74, 0.97)
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))

        var rSum = 0.0
        var gSum = 0.0
        var bSum = 0.0
        var count = 0.0
        for idx in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[idx]) / 255.0
            let g = Double(pixels[idx + 1]) / 255.0
            let b = Double(pixels[idx + 2]) / 255.0
            let saturation = max(r, g, b) - min(r, g, b)
            let weight = 0.25 + saturation * 2.0
            rSum += r * weight
            gSum += g * weight
            bSum += b * weight
            count += weight
        }
        guard count > 0 else { return (0.22, 0.74, 0.97) }
        return (min(1, rSum / count), min(1, gSum / count), min(1, bSum / count))
    }
}
