import CoreGraphics
import Foundation

/// Viewport fitting strategy for images.
public enum ImageFitMode: String, Equatable, Sendable {
    case fitWindow
    case fitWidth
    case manual

    public var badgeTitle: String {
        switch self {
        case .fitWindow: return "Fit"
        case .fitWidth: return "Width"
        case .manual: return "Manual"
        }
    }
}

/// Pure value model for image viewport transform state (zoom, pan, rotation, flip, long-image fit).
public struct ViewerTransform: Equatable, Sendable {
    public static let minScale: CGFloat = 0.05
    public static let maxScale: CGFloat = 32.0
    public static let pixelGridThreshold: CGFloat = 8.0
    public static let longImageAspectThreshold: CGFloat = 2.6

    public var fitMode: ImageFitMode
    public var scale: CGFloat
    public var offset: CGSize
    public var rotationDegrees: Int
    public var isFlippedHorizontal: Bool
    public var isFlippedVertical: Bool

    public var isFitToWindow: Bool {
        get { fitMode == .fitWindow }
        set { fitMode = newValue ? .fitWindow : .manual }
    }

    public init(
        fitMode: ImageFitMode = .fitWindow,
        scale: CGFloat = 1.0,
        offset: CGSize = .zero,
        rotationDegrees: Int = 0,
        isFlippedHorizontal: Bool = false,
        isFlippedVertical: Bool = false
    ) {
        self.fitMode = fitMode
        self.scale = Self.clampScale(scale)
        self.offset = offset
        self.rotationDegrees = Self.normalizeDegrees(rotationDegrees)
        self.isFlippedHorizontal = isFlippedHorizontal
        self.isFlippedVertical = isFlippedVertical
    }

    /// Detects tall screenshots / comics that should default to top-aligned Fit-to-Width scrolling.
    public static func isLongVerticalImage(pixelSize: CGSize) -> Bool {
        guard pixelSize.width > 0, pixelSize.height > 0 else { return false }
        return (pixelSize.height / pixelSize.width) >= longImageAspectThreshold
    }

    /// Computes recommended initial transform for an image of `pixelSize`.
    public static func initial(for pixelSize: CGSize) -> ViewerTransform {
        if isLongVerticalImage(pixelSize: pixelSize) {
            return ViewerTransform(fitMode: .fitWidth, scale: 1.0, offset: .zero)
        }
        return ViewerTransform(fitMode: .fitWindow, scale: 1.0, offset: .zero)
    }

    public static func clampScale(_ proposed: CGFloat) -> CGFloat {
        min(max(proposed, minScale), maxScale)
    }

    public static func normalizeDegrees(_ degrees: Int) -> Int {
        let remainder = degrees % 360
        return remainder < 0 ? remainder + 360 : remainder
    }

    public var isQuarterTurn: Bool {
        rotationDegrees == 90 || rotationDegrees == 270
    }

    public var shouldShowPixelGrid: Bool {
        fitMode == .manual && scale >= Self.pixelGridThreshold
    }

    public mutating func zoom(by factor: CGFloat, currentEffectiveScale: CGFloat) {
        guard factor.isFinite, factor > 0 else { return }
        let base = (fitMode == .manual) ? scale : currentEffectiveScale
        let target = Self.clampScale(base * factor)
        fitMode = .manual
        scale = target
    }

    public mutating func setActualSize() {
        fitMode = .manual
        scale = 1.0
        offset = .zero
    }

    public mutating func fitToWindow() {
        fitMode = .fitWindow
        scale = 1.0
        offset = .zero
    }

    public mutating func fitToWidth() {
        fitMode = .fitWidth
        scale = 1.0
        offset = .zero
    }

    public mutating func rotateClockwise() {
        rotationDegrees = Self.normalizeDegrees(rotationDegrees + 90)
    }

    public mutating func rotateCounterClockwise() {
        rotationDegrees = Self.normalizeDegrees(rotationDegrees - 90)
    }

    public mutating func toggleFlipHorizontal() {
        isFlippedHorizontal.toggle()
    }

    public mutating func toggleFlipVertical() {
        isFlippedVertical.toggle()
    }

    public mutating func reset() {
        self = ViewerTransform()
    }
}
