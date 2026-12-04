import AppKit
import CoreGraphics
import GlintCore
import SwiftUI

/// High-performance AppKit-backed image stage with native trackpad pinch, scroll pan/zoom,
/// animated GIF/WebP playback, rotation/flip, pixel grid, and interactive color loupe.
struct ImageStageView: View {
    @EnvironmentObject private var store: ViewerStore
    @State private var sampledHex: String?
    @State private var sampledRGB: (r: Int, g: Int, b: Int)?
    @State private var loupePoint: CGPoint = .zero
    @State private var isHoveringCanvas = false

    var body: some View {
        ZStack {
            if let decoded = store.currentDecodedImage {
                InteractiveImageCanvas(
                    decodedImage: decoded,
                    transform: $store.transform,
                    isColorLoupeActive: store.isColorLoupeActive,
                    onHoverMove: { point, hex, rgb in
                        loupePoint = point
                        sampledHex = hex
                        sampledRGB = rgb
                        isHoveringCanvas = true
                        store.pokeHUD()
                    },
                    onHoverExit: {
                        isHoveringCanvas = false
                    },
                    onPickColor: { hex in
                        ClipboardService.copyText(hex)
                        store.showToast(icon: "eyedropper.halffull", text: "Copied Color \(hex)")
                    }
                )
                .ignoresSafeArea()

                if store.isColorLoupeActive, isHoveringCanvas, let hex = sampledHex, let rgb = sampledRGB {
                    colorLoupeBadge(hex: hex, rgb: rgb)
                        .position(x: loupePoint.x + 76, y: max(56, loupePoint.y - 36))
                        .allowsHitTesting(false)
                }
            } else if store.isLoadingCurrent {
                ProgressView()
                    .controlSize(.regular)
                    .tint(.white.opacity(0.8))
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("Unable to decode image")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func colorLoupeBadge(hex: String, rgb: (r: Int, g: Int, b: Int)) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255))
                .frame(width: 18, height: 18)
                .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 1))
            VStack(alignment: .leading, spacing: 1) {
                Text(hex)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                Text("RGB \(rgb.r), \(rgb.g), \(rgb.b)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 0.75))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
    }
}

private struct InteractiveImageCanvas: NSViewRepresentable {
    let decodedImage: DecodedImage
    @Binding var transform: ViewerTransform
    let isColorLoupeActive: Bool
    let onHoverMove: (CGPoint, String?, (r: Int, g: Int, b: Int)?) -> Void
    let onHoverExit: () -> Void
    let onPickColor: (String) -> Void

    func makeNSView(context: Context) -> ImageCanvasNSView {
        let view = ImageCanvasNSView()
        view.onTransformChange = { newTransform in
            DispatchQueue.main.async {
                transform = newTransform
            }
        }
        view.onHoverMove = onHoverMove
        view.onHoverExit = onHoverExit
        view.onPickColor = onPickColor
        view.update(decodedImage: decodedImage, transform: transform, loupeActive: isColorLoupeActive)
        return view
    }

    func updateNSView(_ nsView: ImageCanvasNSView, context: Context) {
        nsView.onHoverMove = onHoverMove
        nsView.onHoverExit = onHoverExit
        nsView.onPickColor = onPickColor
        nsView.update(decodedImage: decodedImage, transform: transform, loupeActive: isColorLoupeActive)
    }
}

/// CoreGraphics-rendered NSView with 120Hz trackpad gestures, GIF animation, and pixel inspection.
final class ImageCanvasNSView: NSView {
    var onTransformChange: ((ViewerTransform) -> Void)?
    var onHoverMove: ((CGPoint, String?, (r: Int, g: Int, b: Int)?) -> Void)?
    var onHoverExit: (() -> Void)?
    var onPickColor: ((String) -> Void)?

    private var decodedImage: DecodedImage?
    private var currentCGImage: CGImage?
    private var transform = ViewerTransform()
    private var isLoupeActive = false
    private var isDragging = false
    private var lastDragPoint: CGPoint = .zero
    private var animationTask: Task<Void, Never>?
    private var trackingAreaRef: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        animationTask?.cancel()
    }

    func update(decodedImage: DecodedImage, transform: ViewerTransform, loupeActive: Bool) {
        let isNewImage = self.decodedImage?.cgImage !== decodedImage.cgImage
        self.decodedImage = decodedImage
        self.transform = transform
        self.isLoupeActive = loupeActive

        if isNewImage {
            currentCGImage = decodedImage.cgImage
            restartAnimationIfNeeded(decodedImage)
        }
        needsDisplay = true
    }

    private func restartAnimationIfNeeded(_ decoded: DecodedImage) {
        animationTask?.cancel()
        animationTask = nil
        guard let frames = decoded.animatedFrames, frames.count > 1 else { return }
        animationTask = Task { @MainActor [weak self] in
            var idx = 0
            while !Task.isCancelled, let self {
                let frame = frames[idx % frames.count]
                self.currentCGImage = frame.image
                self.needsDisplay = true
                let nanos = UInt64(max(0.016, frame.duration) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
                idx = (idx + 1) % frames.count
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    private func effectiveScale(for image: CGImage) -> CGFloat {
        guard bounds.width > 1, bounds.height > 1 else { return 1.0 }
        let imgW = CGFloat(transform.isQuarterTurn ? image.height : image.width)
        let imgH = CGFloat(transform.isQuarterTurn ? image.width : image.height)
        guard imgW > 0, imgH > 0 else { return 1.0 }
        let padding: CGFloat = 24
        let availW = max(1, bounds.width - padding * 2)
        let availH = max(1, bounds.height - padding * 2)
        let fit = min(availW / imgW, availH / imgH, 1.0)
        return transform.isFitToWindow ? fit : transform.scale
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let image = currentCGImage else { return }

        let scale = effectiveScale(for: image)
        let drawW = CGFloat(image.width) * scale
        let drawH = CGFloat(image.height) * scale

        ctx.saveGState()
        ctx.interpolationQuality = scale >= 4.0 ? .none : .high

        let centerX = bounds.midX + transform.offset.width
        let centerY = bounds.midY + transform.offset.height
        ctx.translateBy(x: centerX, y: centerY)
        ctx.rotate(by: CGFloat(transform.rotationDegrees) * .pi / 180.0)
        ctx.scaleBy(
            x: transform.isFlippedHorizontal ? -1.0 : 1.0,
            y: transform.isFlippedVertical ? 1.0 : -1.0
        )

        let targetRect = CGRect(x: -drawW / 2, y: -drawH / 2, width: drawW, height: drawH)
        ctx.draw(image, in: targetRect)

        if transform.shouldShowPixelGrid {
            drawPixelGrid(in: ctx, rect: targetRect, scale: scale, cols: image.width, rows: image.height)
        }
        ctx.restoreGState()
    }

    private func drawPixelGrid(in ctx: CGContext, rect: CGRect, scale: CGFloat, cols: Int, rows: Int) {
        guard scale >= 8.0, cols <= 2048, rows <= 2048 else { return }
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
        ctx.setLineWidth(0.5)
        for col in 0...cols {
            let x = rect.minX + CGFloat(col) * scale
            ctx.move(to: CGPoint(x: x, y: rect.minY))
            ctx.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        for row in 0...rows {
            let y = rect.minY + CGFloat(row) * scale
            ctx.move(to: CGPoint(x: rect.minX, y: y))
            ctx.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        ctx.strokePath()
    }

    // MARK: - Gestures & Mouse Events

    override func magnify(with event: NSEvent) {
        guard let image = currentCGImage else { return }
        let current = effectiveScale(for: image)
        var next = transform
        next.zoom(by: 1.0 + event.magnification, currentEffectiveScale: current)
        transform = next
        needsDisplay = true
        onTransformChange?(next)
    }

    override func scrollWheel(with event: NSEvent) {
        guard let image = currentCGImage else { return }
        var next = transform
        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option) || !event.hasPreciseScrollingDeltas {
            let factor = event.scrollingDeltaY > 0 ? 1.12 : 0.89
            next.zoom(by: factor, currentEffectiveScale: effectiveScale(for: image))
        } else if !next.isFitToWindow {
            next.offset.width += event.scrollingDeltaX
            next.offset.height += event.scrollingDeltaY
        }
        transform = next
        needsDisplay = true
        onTransformChange?(next)
    }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        if isLoupeActive, let sampled = samplePixel(at: local) {
            onPickColor?(sampled.hex)
            return
        }
        if event.clickCount == 2 {
            var next = transform
            if next.isFitToWindow {
                next.setActualSize()
            } else {
                next.fitToWindow()
            }
            transform = next
            needsDisplay = true
            onTransformChange?(next)
            return
        }
        isDragging = true
        lastDragPoint = local
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging, !transform.isFitToWindow else { return }
        let local = convert(event.locationInWindow, from: nil)
        var next = transform
        next.offset.width += local.x - lastDragPoint.x
        next.offset.height += local.y - lastDragPoint.y
        lastDragPoint = local
        transform = next
        needsDisplay = true
        onTransformChange?(next)
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
    }

    override func mouseMoved(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        if isLoupeActive, let sampled = samplePixel(at: local) {
            onHoverMove?(local, sampled.hex, (sampled.r, sampled.g, sampled.b))
        } else {
            onHoverMove?(local, nil, nil)
        }
    }

    override func mouseExited(with event: NSEvent) {
        onHoverExit?()
    }

    private func samplePixel(at viewPoint: CGPoint) -> (hex: String, r: Int, g: Int, b: Int)? {
        guard let image = currentCGImage else { return nil }
        let scale = effectiveScale(for: image)
        guard scale > 0 else { return nil }

        let centerX = bounds.midX + transform.offset.width
        let centerY = bounds.midY + transform.offset.height
        let dx = (viewPoint.x - centerX) / scale
        let dy = (viewPoint.y - centerY) / scale

        let px = Int((dx + CGFloat(image.width) / 2.0).rounded(.down))
        let py = Int((dy + CGFloat(image.height) / 2.0).rounded(.down))
        guard px >= 0, py >= 0, px < image.width, py < image.height else { return nil }

        guard let cropped = image.cropping(to: CGRect(x: px, y: py, width: 1, height: 1)) else { return nil }
        var rgba: [UInt8] = [0, 0, 0, 0]
        guard let ctx = CGContext(
            data: &rgba,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let hex = String(format: "#%02X%02X%02X", rgba[0], rgba[1], rgba[2])
        return (hex, Int(rgba[0]), Int(rgba[1]), Int(rgba[2]))
    }
}
