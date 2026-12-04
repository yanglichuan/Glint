import GlintCore
import SwiftUI

/// Smooth horizontal thumbnail filmstrip at the bottom of the single-item stage.
struct FilmstripView: View {
    @EnvironmentObject private var store: ViewerStore

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(Array(store.items.enumerated()), id: \.element.id) { index, item in
                        Button {
                            store.select(index: index)
                        } label: {
                            FilmstripThumbCell(item: item, isSelected: index == store.selectedIndex)
                        }
                        .buttonStyle(.plain)
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .frame(height: 68)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(store.palette.borderStroke, lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
            .onHover { hovering in
                store.setHUDHover(hovering)
            }
            .onChange(of: store.selectedIndex) { _, _ in
                if let activeID = store.currentItem?.id {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(activeID, anchor: .center)
                    }
                }
            }
        }
    }
}

private struct FilmstripThumbCell: View {
    @EnvironmentObject private var store: ViewerStore
    let item: MediaItem
    let isSelected: Bool
    @State private var thumb: CGImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.white.opacity(0.08))

            if let resolved = thumb ?? store.cache.cachedThumbnail(for: item.url) {
                Image(decorative: resolved, scale: 1.0)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: item.kind.symbolName)
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .frame(width: isSelected ? 60 : 50, height: 50)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isSelected ? store.palette.accent : store.palette.borderStroke, lineWidth: isSelected ? 2 : 0.75)
        )
        .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isSelected)
        .task(id: item.url) {
            thumb = await store.cache.thumbnail(for: item, maxPixelSize: 160)
        }
    }
}
