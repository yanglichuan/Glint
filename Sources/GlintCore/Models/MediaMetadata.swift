import CoreGraphics
import Foundation

/// Technical metadata and optional RGB histogram for any supported media file.
public struct MediaMetadata: Equatable, Sendable {
    public struct Histogram: Equatable, Sendable {
        public let red: [Float]
        public let green: [Float]
        public let blue: [Float]
        public let luminance: [Float]

        public init(red: [Float], green: [Float], blue: [Float], luminance: [Float]) {
            self.red = red
            self.green = green
            self.blue = blue
            self.luminance = luminance
        }
    }

    public let pixelWidth: Int?
    public let pixelHeight: Int?
    public let colorProfile: String?
    public let bitDepth: Int?
    public let frameCount: Int?
    public let durationSeconds: Double?
    public let frameRate: Double?
    public let bitrateKbps: Int?
    public let codecName: String?
    public let sampleRateHz: Int?
    public let channelCount: Int?
    public let cameraModel: String?
    public let lensModel: String?
    public let aperture: String?
    public let shutterSpeed: String?
    public let iso: String?
    public let focalLength: String?
    public let captureDate: String?
    public let title: String?
    public let artist: String?
    public let album: String?
    public let histogram: Histogram?

    public init(
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        colorProfile: String? = nil,
        bitDepth: Int? = nil,
        frameCount: Int? = nil,
        durationSeconds: Double? = nil,
        frameRate: Double? = nil,
        bitrateKbps: Int? = nil,
        codecName: String? = nil,
        sampleRateHz: Int? = nil,
        channelCount: Int? = nil,
        cameraModel: String? = nil,
        lensModel: String? = nil,
        aperture: String? = nil,
        shutterSpeed: String? = nil,
        iso: String? = nil,
        focalLength: String? = nil,
        captureDate: String? = nil,
        title: String? = nil,
        artist: String? = nil,
        album: String? = nil,
        histogram: Histogram? = nil
    ) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.colorProfile = colorProfile
        self.bitDepth = bitDepth
        self.frameCount = frameCount
        self.durationSeconds = durationSeconds
        self.frameRate = frameRate
        self.bitrateKbps = bitrateKbps
        self.codecName = codecName
        self.sampleRateHz = sampleRateHz
        self.channelCount = channelCount
        self.cameraModel = cameraModel
        self.lensModel = lensModel
        self.aperture = aperture
        self.shutterSpeed = shutterSpeed
        self.iso = iso
        self.focalLength = focalLength
        self.captureDate = captureDate
        self.title = title
        self.artist = artist
        self.album = album
        self.histogram = histogram
    }

    public var resolutionText: String? {
        guard let width = pixelWidth, let height = pixelHeight, width > 0, height > 0 else {
            return nil
        }
        return "\(width) × \(height)"
    }

    public var megapixelsText: String? {
        guard let width = pixelWidth, let height = pixelHeight, width > 0, height > 0 else {
            return nil
        }
        let mp = Double(width * height) / 1_000_000.0
        return String(format: "%.1f MP", mp)
    }

    public var formattedDuration: String? {
        guard let seconds = durationSeconds, seconds.isFinite, seconds >= 0 else { return nil }
        return Self.formatTime(seconds)
    }

    public static func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}
