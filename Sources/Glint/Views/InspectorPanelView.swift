import GlintCore
import SwiftUI

/// Translucent glass Inspector drawer displaying quick copy actions, RGB histogram, and EXIF/codec metadata.
struct InspectorPanelView: View {
    @EnvironmentObject private var store: ViewerStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerRow

                if let item = store.currentItem {
                    quickCopySection(for: item)

                    if let histogram = store.currentMetadata?.histogram {
                        histogramSection(histogram)
                    }

                    fileInfoSection(for: item)
                    technicalSection(for: item)
                }
            }
            .padding(16)
        }
        .frame(width: 286)
        .background(.ultraThinMaterial)
        .overlay(alignment: .leading) {
            Rectangle().fill(store.palette.borderStroke).frame(width: 1)
        }
    }

    private var headerRow: some View {
        let p = store.palette
        return HStack {
            Label("Inspector", systemImage: "info.circle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(p.primaryText)
            Spacer()
            Button(action: { store.isInspectorVisible = false }) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(p.secondaryText)
                    .frame(width: 22, height: 22)
                    .background(p.surfaceFill, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 36)
    }

    private func quickCopySection(for item: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Quick Copy")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                copyTile(
                    icon: item.kind == .video ? "camera.viewfinder" : "doc.on.clipboard",
                    label: item.kind == .video ? "Frame" : (item.kind == .image ? "Image" : "File"),
                    shortcut: "⌘C"
                ) { store.copyPrimaryToClipboard() }

                copyTile(icon: "link", label: "Path", shortcut: "⇧⌘C") { store.copyPath() }
                copyTile(icon: "terminal", label: "Shell Path", shortcut: nil) { store.copyQuotedPath() }
                copyTile(icon: "textformat", label: "Filename", shortcut: "⌥⌘C") { store.copyFilename() }
                copyTile(icon: "curlybraces", label: "Markdown", shortcut: nil) { store.copyMarkdown() }
                if item.kind == .image {
                    copyTile(icon: "chevron.left.forwardslash.chevron.right", label: "Base64", shortcut: nil) { store.copyBase64() }
                } else {
                    copyTile(icon: "folder", label: "Finder", shortcut: "⌘R") { store.revealInFinder() }
                }
            }
        }
    }

    private func copyTile(icon: String, label: String, shortcut: String?, action: @escaping () -> Void) -> some View {
        let p = store.palette
        return Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .foregroundStyle(p.accent)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(p.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(p.mutedText)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(p.surfaceFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(p.borderStroke, lineWidth: 0.75))
        }
        .buttonStyle(.plain)
    }

    private func histogramSection(_ histogram: MediaMetadata.Histogram) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("RGB Histogram")
            Canvas { ctx, size in
                drawHistogramChannel(ctx: ctx, size: size, values: histogram.red, color: .red.opacity(0.42))
                drawHistogramChannel(ctx: ctx, size: size, values: histogram.green, color: .green.opacity(0.42))
                drawHistogramChannel(ctx: ctx, size: size, values: histogram.blue, color: .blue.opacity(0.45))
                drawHistogramChannel(ctx: ctx, size: size, values: histogram.luminance, color: .white.opacity(0.28))
            }
            .frame(height: 68)
            .padding(6)
            .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 0.75))
        }
    }

    private func drawHistogramChannel(ctx: GraphicsContext, size: CGSize, values: [Float], color: Color) {
        guard values.count > 1 else { return }
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        let step = size.width / CGFloat(values.count - 1)
        for (idx, val) in values.enumerated() {
            let x = CGFloat(idx) * step
            let y = size.height - CGFloat(val) * size.height
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
    }

    private func fileInfoSection(for item: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("File")
            infoRow("Name", item.name)
            infoRow("Type", "\(item.kind.displayName) (\(item.fileExtension.uppercased()))")
            infoRow("Size", item.formattedFileSize)
            infoRow("Modified", item.modifiedDate.formatted(date: .abbreviated, time: .shortened))
            infoRow("Path", item.url.deletingLastPathComponent().path)
        }
    }

    @ViewBuilder
    private func technicalSection(for item: MediaItem) -> some View {
        if let meta = store.currentMetadata {
            VStack(alignment: .leading, spacing: 6) {
                sectionTitle(item.kind == .image ? "Image & EXIF" : "Media Specs")
                if let res = meta.resolutionText {
                    infoRow("Dimensions", meta.megapixelsText.map { "\(res) (\($0))" } ?? res)
                }
                if let depth = meta.bitDepth { infoRow("Bit Depth", "\(depth)-bit") }
                if let profile = meta.colorProfile { infoRow("Color Profile", profile) }
                if let frames = meta.frameCount, frames > 1 { infoRow("Frames", "\(frames) (Animated)") }
                if let dur = meta.formattedDuration { infoRow("Duration", dur) }
                if let codec = meta.codecName { infoRow("Codec", codec) }
                if let fps = meta.frameRate { infoRow("Frame Rate", String(format: "%.2f fps", fps)) }
                if let bitrate = meta.bitrateKbps { infoRow("Bitrate", "\(bitrate) kbps") }
                if let sr = meta.sampleRateHz { infoRow("Sample Rate", String(format: "%.1f kHz", Double(sr) / 1000)) }
                if let ch = meta.channelCount { infoRow("Channels", ch == 2 ? "Stereo (2)" : "\(ch)") }
                if let cam = meta.cameraModel { infoRow("Camera", cam) }
                if let lens = meta.lensModel { infoRow("Lens", lens) }
                let exposure = [meta.focalLength, meta.aperture, meta.shutterSpeed, meta.iso]
                    .compactMap { $0 }
                    .joined(separator: "  ")
                if !exposure.isEmpty { infoRow("Exposure", exposure) }
                if let taken = meta.captureDate { infoRow("Captured", taken) }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(store.palette.mutedText)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        let p = store.palette
        return HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(p.secondaryText)
                .frame(width: 76, alignment: .leading)
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(p.primaryText)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
