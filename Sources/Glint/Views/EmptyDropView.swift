import SwiftUI

/// Clean welcome dropzone shown when Glint launches without an initial file or folder.
struct EmptyDropView: View {
    @EnvironmentObject private var store: ViewerStore
    let isDropTargeted: Bool

    var body: some View {
        let p = store.palette
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                p.accent.opacity(0.35),
                                Color(red: 0.51, green: 0.55, blue: 0.97).opacity(0.12),
                                .clear
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: 80
                        )
                    )
                    .frame(width: 140, height: 140)

                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 46, weight: .ultraLight))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [p.accent, Color(red: 0.51, green: 0.55, blue: 0.97), Color(red: 0.98, green: 0.57, blue: 0.24)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }

            VStack(spacing: 6) {
                Text("Glint")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(p.primaryText)
                Text("Drop any image, video, audio file, or folder here")
                    .font(.system(size: 13))
                    .foregroundStyle(p.secondaryText)
            }

            HStack(spacing: 10) {
                formatPill(icon: "photo", label: "Images & GIF")
                formatPill(icon: "film", label: "Video")
                formatPill(icon: "waveform", label: "Audio")
            }

            Button(action: { store.presentOpenPanel() }) {
                Label("Open File or Folder", systemImage: "folder.badge.plus")
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(p.accent, in: Capsule())
                    .foregroundStyle(p.accentForeground)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("o", modifiers: .command)

            Text("⌘O Open  •  G Grid  •  Esc Back  •  C Theme  •  ? Shortcuts")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(p.mutedText)
                .padding(.top, 6)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? p.accent : p.borderStroke,
                    style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1, dash: [8, 6])
                )
                .padding(24)
        )
        .animation(.easeOut(duration: 0.18), value: isDropTargeted)
    }

    private func formatPill(icon: String, label: String) -> some View {
        let p = store.palette
        return HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(p.accent)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(p.secondaryText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(p.surfaceFill, in: Capsule())
    }
}
