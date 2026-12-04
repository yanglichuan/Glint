import SwiftUI

/// Clean welcome dropzone shown when Glint launches without an initial file or folder.
struct EmptyDropView: View {
    @EnvironmentObject private var store: ViewerStore
    let isDropTargeted: Bool

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.22, green: 0.74, blue: 0.97).opacity(0.35),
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
                            colors: [Color(red: 0.22, green: 0.74, blue: 0.97), Color(red: 0.51, green: 0.55, blue: 0.97), Color(red: 0.98, green: 0.57, blue: 0.24)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }

            VStack(spacing: 6) {
                Text("Glint")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Drop any image, video, audio file, or folder here")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.62))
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
                    .background(Color(red: 0.22, green: 0.74, blue: 0.97), in: Capsule())
                    .foregroundStyle(.black.opacity(0.9))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("o", modifiers: .command)

            Text("⌘O to Open  •  G Grid  •  I Inspector  •  ⌘C Copy  •  ⇧⌘C Copy Path")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.38))
                .padding(.top, 6)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? Color(red: 0.22, green: 0.74, blue: 0.97) : .white.opacity(0.08),
                    style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1, dash: [8, 6])
                )
                .padding(24)
        )
        .animation(.easeOut(duration: 0.18), value: isDropTargeted)
    }

    private func formatPill(icon: String, label: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.white.opacity(0.06), in: Capsule())
    }
}
