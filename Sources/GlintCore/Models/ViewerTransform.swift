import CoreGraphics
import Foundation

/// Pure value model for image viewport transform state (zoom, pan, rotation, flip).
public struct ViewerTransform: Equatable, Sendable {
    public static let minScale: CGFloat = 0.05
    public static let maxScale: CGFloat = 32.0
    public static let pixelGridThreshold: CGFloat = 8.0

    public var isFitToWindow: Bool
    public var scale: CGFloat
    public var offset: CGSize
    public var rotationDegrees: Int
    public var isFlippedHorizontal: Bool
    public var isFlippedVertical: Bool

    public init(
        isFitToWindow: Bool = true,
        scale: CGFloat = 1.0,
        offset: CGSize = .zero,
        rotationDegrees: Int = 0,
        isFlippedHorizontal: Bool = false,
        isFlippedVertical: Bool = false
    ) {
        self.isFitToWindow = isFitToWindow
        self.scale = Self.clampScale(scale)
        self.offset = offset
        self.rotationDegrees = Self.normalizeDegrees(rotationDegrees)
        self.isFlippedHorizontal = isFlippedHorizontal
        self.isFlippedVertical = isFlippedVertical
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
        !isFitToWindow && scale >= Self.pixelGridThreshold
    }

    public mutating func zoom(by factor: CGFloat, currentEffectiveScale: CGFloat) {
        guard factor.isFinite, factor > 0 else { return }
        let base = isFitToWindow ? currentEffectiveScale : scale
        let target = Self.clampScale(base * factor)
        isFitToWindow = false
        scale = target
    }

    public mutating func setActualSize() {
        isFitToWindow = false
        scale = 1.0
        offset = .zero
    }

    public mutating func fitToWindow() {
        isFitToWindow = true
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
