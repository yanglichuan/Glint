import AppKit
import CoreGraphics
import GlintCore
import SwiftUI

/// High-performance AppKit-backed image stage with native trackpad pinch, silky 120fps viewport-cropped
/// long-image scrolling (even for 78,000px screenshots), animated GIF/WebP, pixel grid, and color loupe.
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
                    .tint(store.palette.accent)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(store.palette.secondaryText)
                    Text("Unable to decode image")
                        .font(.subheadline)
                        .foregroundStyle(store.palette.secondaryText)
                }
            }
        }
    }

    private func colorLoupeBadge(hex: String, rgb: (r: Int, g: Int, b: Int)) -> some View {
        let p = store.palette
        return HStack(spacing: 8) {
            Circle()
                .fill(Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255))
                .frame(width: 18, height: 18)
                .overlay(Circle().stroke(p.borderStroke, lineWidth: 1))
            VStack(alignment: .leading, spacing: 1) {
                Text(hex)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(p.primaryText)
                Text("RGB \(rgb.r), \(rgb.g), \(rgb.b)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(p.secondaryText)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(p.borderStroke, lineWidth: 0.75))
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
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

/// CoreGraphics-rendered NSView with viewport-cropped extreme-height support, gestures, and GIF playback.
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
    private var syncDebounceTask: Task<Void, Never>?
    private var lastSyncedTransform: ViewerTransform?
    private var lastHoverPokeTime: CFAbsoluteTime = 0
    private var trackingAreaRef: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        animationTask?.cancel()
        syncDebounceTask?.cancel()
    }

    func update(decodedImage: DecodedImage, transform: ViewerTransform, loupeActive: Bool) {
        let isNewImage = self.decodedImage?.cgImage !== decodedImage.cgImage
        self.decodedImage = decodedImage
        self.isLoupeActive = loupeActive

        if isNewImage {
            currentCGImage = decodedImage.cgImage
            self.transform = clampedTransform(transform, for: decodedImage.cgImage)
            lastSyncedTransform = self.transform
            restartAnimationIfNeeded(decodedImage)
            needsDisplay = true
        } else if transform != lastSyncedTransform {
            // External change (e.g. keyboard shortcut 0/1/W/R/H/V/↑/↓)
            self.transform = clampedTransform(transform, for: currentCGImage ?? decodedImage.cgImage)
            lastSyncedTransform = self.transform
            needsDisplay = true
        }
    }

    private func emitTransformDebounced(_ next: ViewerTransform, immediate: Bool = false) {
        lastSyncedTransform = next
        syncDebounceTask?.cancel()
        if immediate {
            onTransformChange?(next)
            return
        }
        syncDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let self else { return }
            self.onTransformChange?(next)
        }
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

    private func effectiveScale(for image: CGImage, using t: ViewerTransform? = nil) -> CGFloat {
        let active = t ?? transform
        guard bounds.width > 1, bounds.height > 1 else { return 1.0 }
        let imgW = CGFloat(active.isQuarterTurn ? image.height : image.width)
        let imgH = CGFloat(active.isQuarterTurn ? image.width : image.height)
        guard imgW > 0, imgH > 0 else { return 1.0 }

        switch active.fitMode {
        case .fitWindow:
            let padding: CGFloat = 24
            let availW = max(1, bounds.width - padding * 2)
            let availH = max(1, bounds.height - padding * 2)
            return min(availW / imgW, availH / imgH, 1.0)
        case .fitWidth:
            let targetWidth = min(max(320, bounds.width * 0.78), imgW * 2.0)
            return min(targetWidth / imgW, 2.0)
        case .manual:
            return active.scale
        }
    }

    /// Computes image draw rect in view coordinates (flipped: y=0 at top).
    private func imageDisplayRect(for image: CGImage, using t: ViewerTransform? = nil) -> CGRect {
        let active = t ?? transform
        let scale = effectiveScale(for: image, using: active)
        let drawW = CGFloat(image.width) * scale
        let drawH = CGFloat(image.height) * scale

        if active.fitMode == .fitWidth {
            let originX = (bounds.width - drawW) / 2.0 + active.offset.width
            let topMargin: CGFloat = 56
            let originY = topMargin + active.offset.height
            return CGRect(x: originX, y: originY, width: drawW, height: drawH)
        }

        let originX = bounds.midX - drawW / 2.0 + active.offset.width
        let originY = bounds.midY - drawH / 2.0 + active.offset.height
        return CGRect(x: originX, y: originY, width: drawW, height: drawH)
    }

    private func clampedTransform(_ t: ViewerTransform, for image: CGImage?) -> ViewerTransform {
        guard let image, t.fitMode == .fitWidth, bounds.height > 1 else { return t }
        var copy = t
        let scale = effectiveScale(for: image, using: t)
        let drawH = CGFloat(image.height) * scale
        let topMargin: CGFloat = 56
        let bottomMargin: CGFloat = 100
        let minOffsetY = min(0, bounds.height - bottomMargin - topMargin - drawH)
        copy.offset.height = min(0, max(minOffsetY, copy.offset.height))
        return copy
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let image = currentCGImage else { return }

        let scale = effectiveScale(for: image)
        let hasOrientationTransform = transform.rotationDegrees != 0
            || transform.isFlippedHorizontal
            || transform.isFlippedVertical

        // Fast viewport-cropped path for huge / long images (e.g., 610 x 78,189 screenshots!)
        if !hasOrientationTransform && (image.height > 4096 || image.width > 4096) {
            drawViewportCropped(image: image, scale: scale, in: ctx)
            return
        }

        let displayRect = imageDisplayRect(for: image)
        ctx.saveGState()
        ctx.interpolationQuality = scale >= 4.0 ? .none : .high

        let centerX = displayRect.midX
        let centerY = displayRect.midY
        ctx.translateBy(x: centerX, y: centerY)
        ctx.rotate(by: CGFloat(transform.rotationDegrees) * .pi / 180.0)
        ctx.scaleBy(
            x: transform.isFlippedHorizontal ? -1.0 : 1.0,
            y: transform.isFlippedVertical ? 1.0 : -1.0
        )

        let localRect = CGRect(
            x: -displayRect.width / 2,
            y: -displayRect.height / 2,
            width: displayRect.width,
            height: displayRect.height
        )
        ctx.draw(image, in: localRect)

        if transform.shouldShowPixelGrid {
            drawPixelGrid(in: ctx, rect: localRect, scale: scale, cols: image.width, rows: image.height)
        }
        ctx.restoreGState()
    }

    /// Crops only the visible pixel slice of massive images so 78,000px screenshots scroll at 120fps.
    private func drawViewportCropped(image: CGImage, scale: CGFloat, in ctx: CGContext) {
        let displayRect = imageDisplayRect(for: image)
        let visibleViewRect = displayRect.intersection(bounds)
        guard !visibleViewRect.isNull, visibleViewRect.width > 0, visibleViewRect.height > 0, scale > 0 else {
            return
        }

        let srcX = max(0, Int(floor((visibleViewRect.minX - displayRect.minX) / scale)))
        let srcY = max(0, Int(floor((visibleViewRect.minY - displayRect.minY) / scale)))
        let srcMaxX = min(image.width, Int(ceil((visibleViewRect.maxX - displayRect.minX) / scale)))
        let srcMaxY = min(image.height, Int(ceil((visibleViewRect.maxY - displayRect.minY) / scale)))
        let srcW = max(1, srcMaxX - srcX)
        let srcH = max(1, srcMaxY - srcY)

        guard let slice = image.cropping(to: CGRect(x: srcX, y: srcY, width: srcW, height: srcH)) else {
            return
        }

        let destRect = CGRect(
            x: displayRect.minX + CGFloat(srcX) * scale,
            y: displayRect.minY + CGFloat(srcY) * scale,
            width: CGFloat(srcW) * scale,
            height: CGFloat(srcH) * scale
        )

        ctx.saveGState()
        ctx.interpolationQuality = scale >= 4.0 ? .none : .high
        // Flip Y locally because NSView isFlipped == true while CGContext.draw expects bottom-up
        ctx.translateBy(x: 0, y: destRect.minY + destRect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(slice, in: destRect)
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
        emitTransformDebounced(next)
    }

    override func scrollWheel(with event: NSEvent) {
        guard let image = currentCGImage else { return }
        var next = transform
        let isZoomGesture = event.modifierFlags.contains(.command)
            || event.modifierFlags.contains(.option)
            || (!event.hasPreciseScrollingDeltas && next.fitMode != .fitWidth)

        if isZoomGesture {
            let factor: CGFloat = event.scrollingDeltaY > 0 ? 1.12 : 0.89
            next.zoom(by: factor, currentEffectiveScale: effectiveScale(for: image))
        } else if next.fitMode == .fitWidth {
            let multiplier: CGFloat = event.hasPreciseScrollingDeltas ? 1.0 : 24.0
            next.offset.height += event.scrollingDeltaY * multiplier
            next = clampedTransform(next, for: image)
        } else if next.fitMode == .manual {
            next.offset.width += event.scrollingDeltaX
            next.offset.height += event.scrollingDeltaY
        }

        transform = next
        needsDisplay = true
        emitTransformDebounced(next)
    }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        if isLoupeActive, let sampled = samplePixel(at: local) {
            onPickColor?(sampled.hex)
            return
        }
        if event.clickCount == 2 {
            var next = transform
            if let img = currentCGImage, ViewerTransform.isLongVerticalImage(pixelSize: CGSize(width: img.width, height: img.height)) {
                if next.fitMode == .fitWidth {
                    next.setActualSize()
                } else {
                    next.fitToWidth()
                }
            } else if next.fitMode == .fitWindow {
                next.setActualSize()
            } else {
                next.fitToWindow()
            }
            transform = next
            needsDisplay = true
            emitTransformDebounced(next, immediate: true)
            return
        }
        isDragging = true
        lastDragPoint = local
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging, transform.fitMode != .fitWindow else { return }
        let local = convert(event.locationInWindow, from: nil)
        var next = transform
        if next.fitMode != .fitWidth {
            next.offset.width += local.x - lastDragPoint.x
        }
        next.offset.height += local.y - lastDragPoint.y
        next = clampedTransform(next, for: currentCGImage)
        lastDragPoint = local
        transform = next
        needsDisplay = true
        emitTransformDebounced(next)
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
    }

    override func mouseMoved(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        if isLoupeActive {
            if let sampled = samplePixel(at: local) {
                onHoverMove?(local, sampled.hex, (sampled.r, sampled.g, sampled.b))
            }
            return
        }
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastHoverPokeTime > 0.35 {
            lastHoverPokeTime = now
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

        let displayRect = imageDisplayRect(for: image)
        let px = Int(((viewPoint.x - displayRect.minX) / scale).rounded(.down))
        let py = Int(((viewPoint.y - displayRect.minY) / scale).rounded(.down))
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
