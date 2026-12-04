import GlintCore
import SwiftUI

/// Instant Contact-Sheet Grid view for browsing all images, videos, and audio in the active folder.
struct ContactSheetGridView: View {
    @EnvironmentObject private var store: ViewerStore
    private let columns = [GridItem(.adaptive(minimum: 156, maximum: 220), spacing: 14)]

    var body: some View {
        VStack(spacing: 0) {
            filterHeaderBar
                .padding(.top, 52)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)

            if store.items.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("No matching media files")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(Array(store.items.enumerated()), id: \.element.id) { index, item in
                            GridMediaCard(
                                item: item,
                                isSelected: index == store.selectedIndex
                            )
                            .onTapGesture(count: 2) {
                                store.select(index: index, switchToSingle: true)
                            }
                            .onTapGesture {
                                store.select(index: index, switchToSingle: false)
                            }
                            .contextMenu {
                                mediaContextMenu(for: item, index: index)
                            }
                        }
                    }
                    .padding(20)
                }
            }
        }
    }

    private var filterHeaderBar: some View {
        let counts = store.countsByKind
        return HStack(spacing: 10) {
            HStack(spacing: 4) {
                filterPill(.all, count: counts.all)
                filterPill(.image, count: counts.image)
                filterPill(.video, count: counts.video)
                filterPill(.audio, count: counts.audio)
            }
            .padding(4)
            .background(.white.opacity(0.06), in: Capsule())

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField("Filter filename...", text: Binding(
                    get: { store.query.searchText },
                    set: { store.updateSearchText($0) }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .frame(width: 150)

                if !store.query.searchText.isEmpty {
                    Button(action: { store.updateSearchText("") }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.08), in: Capsule())

            Menu {
                ForEach(MediaSortKey.allCases, id: \.self) { key in
                    Button {
                        store.setSort(key: key)
                    } label: {
                        HStack {
                            Text(key.title)
                            if store.query.sortKey == key {
                                Image(systemName: store.query.sortDirection == .ascending ? "chevron.up" : "chevron.down")
                            }
                        }
                    }
                }
            } label: {
                Label(store.query.sortKey.title, systemImage: "arrow.up.arrow.down")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.08), in: Capsule())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private func filterPill(_ kind: MediaFilterKind, count: Int) -> some View {
        let isActive = store.query.filter == kind
        return Button {
            store.setFilter(kind)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: kind.symbolName)
                    .font(.system(size: 11))
                Text(kind.title)
                    .font(.system(size: 12, weight: .medium))
                Text("\(count)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(isActive ? .black.opacity(0.65) : .white.opacity(0.5))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(isActive ? Color(red: 0.22, green: 0.74, blue: 0.97) : .clear, in: Capsule())
            .foregroundStyle(isActive ? .black : .white.opacity(0.85))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func mediaContextMenu(for item: MediaItem, index: Int) -> some View {
        Button("Open") { store.select(index: index, switchToSingle: true) }
        Divider()
        Button("Copy Path") { ClipboardService.copyPath(of: item); store.showToast(icon: "link", text: "Copied Path") }
        Button("Copy Shell Quoted Path") { ClipboardService.copyQuotedPath(of: item); store.showToast(icon: "terminal", text: "Copied Shell Path") }
        Button("Copy Filename") { ClipboardService.copyFilename(of: item); store.showToast(icon: "textformat", text: "Copied Filename") }
        Button("Copy File Reference") { ClipboardService.copyFileURL(of: item); store.showToast(icon: "doc.on.clipboard", text: "Copied File") }
        Button("Copy Markdown Link") { ClipboardService.copyText(ClipboardService.markdownSnippet(for: item)); store.showToast(icon: "curlybraces", text: "Copied Markdown") }
        Divider()
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
    }
}

private struct GridMediaCard: View {
    @EnvironmentObject private var store: ViewerStore
    let item: MediaItem
    let isSelected: Bool
    @State private var thumbnail: CGImage?
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.white.opacity(0.06))
                    .frame(height: 126)
                    .overlay {
                        if let thumbnail {
                            Image(decorative: thumbnail, scale: 1.0)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Image(systemName: item.kind.symbolName)
                                .font(.system(size: 28, weight: .light))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                kindBadge
                    .padding(7)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(item.formattedFileSize)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 4)
        }
        .padding(7)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(isSelected ? Color(red: 0.22, green: 0.74, blue: 0.97).opacity(0.18) : (isHovered ? .white.opacity(0.07) : .white.opacity(0.03)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(isSelected ? Color(red: 0.22, green: 0.74, blue: 0.97) : .white.opacity(0.08), lineWidth: isSelected ? 1.5 : 0.75)
        )
        .onHover { isHovered = $0 }
        .task(id: item.url) {
            thumbnail = await store.cache.thumbnail(for: item, maxPixelSize: 320)
        }
    }

    private var kindBadge: some View {
        let label = item.isAnimatedCandidate ? "GIF" : item.fileExtension.uppercased()
        return HStack(spacing: 3) {
            Image(systemName: item.kind.symbolName)
                .font(.system(size: 8, weight: .bold))
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.black.opacity(0.65), in: Capsule())
    }
}
