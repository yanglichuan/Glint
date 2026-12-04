import AppKit
import GlintCore
import SwiftUI
import UniformTypeIdentifiers

/// Root window orchestrating floating glass HUD, media stage, filmstrip, inspector, drag-and-drop, and key routing.
struct MainWindowView: View {
    @EnvironmentObject private var store: ViewerStore
    @State private var isDropTargeted = false

    var body: some View {
        let p = store.palette
        ZStack {
            p.canvasBackground
                .ignoresSafeArea()

            HStack(spacing: 0) {
                stageContainer
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if store.isInspectorVisible, store.currentItem != nil {
                    InspectorPanelView()
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.26, dampingFraction: 0.88), value: store.isInspectorVisible)

            if store.isShortcutsHelpVisible {
                ShortcutsOverlayView()
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            if let toast = store.toast {
                VStack {
                    Spacer()
                    toastPill(toast)
                        .padding(.bottom, store.isFilmstripVisible && store.viewMode == .single ? 96 : 28)
                }
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: store.theme)
        .preferredColorScheme(store.palette.colorScheme)
        .frame(minWidth: 760, minHeight: 500)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: handleDrop)
        .onAppear {
            store.pokeHUD()
        }
    }

    private var stageContainer: some View {
        ZStack {
            if store.items.isEmpty && store.currentDirectory == nil {
                EmptyDropView(isDropTargeted: isDropTargeted)
            } else if store.viewMode == .grid {
                ContactSheetGridView()
            } else if let item = store.currentItem {
                switch item.kind {
                case .image:
                    ImageStageView()
                case .video:
                    VideoStageView()
                case .audio:
                    AudioStageView()
                }
            } else {
                EmptyDropView(isDropTargeted: isDropTargeted)
            }

            if store.viewMode == .single, store.items.count > 1, store.isHUDVisible {
                edgeNavigationArrows
                    .zIndex(10)
            }

            if store.currentDirectory != nil {
                VStack(spacing: 0) {
                    if store.isHUDVisible || store.viewMode == .grid {
                        floatingTopBar
                            .padding(.top, 10)
                            .padding(.horizontal, 14)
                            .onHover { store.setHUDHover($0) }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    Spacer()
                    if store.viewMode == .single, store.isFilmstripVisible, store.items.count > 1, store.isHUDVisible {
                        FilmstripView()
                            .padding(.horizontal, 20)
                            .padding(.bottom, 14)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .zIndex(20)
            }
        }
        .onContinuousHover { phase in
            if case .active = phase {
                store.pokeHUD()
            }
        }
    }

    private var floatingTopBar: some View {
        let p = store.palette
        return HStack(spacing: 10) {
            // Space for macOS traffic lights
            Spacer().frame(width: 64)

            if let item = store.currentItem {
                HStack(spacing: 7) {
                    Image(systemName: item.kind.symbolName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(p.accent)

                    Text(item.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.primaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text("\(store.selectedIndex + 1) / \(store.items.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(p.secondaryText)

                    if let res = store.currentMetadata?.resolutionText {
                        Text("• \(res)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(p.mutedText)
                    }

                    if item.kind == .image, store.viewMode == .single {
                        Button {
                            switch store.transform.fitMode {
                            case .fitWindow: store.perform(.fitWidth)
                            case .fitWidth: store.perform(.actualSize)
                            case .manual: store.perform(.fitWindow)
                            }
                        } label: {
                            let label: String = switch store.transform.fitMode {
                            case .fitWindow: "Fit"
                            case .fitWidth: "Fit Width"
                            case .manual: "\(Int((store.transform.scale * 100).rounded()))%"
                            }
                            Text(label)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(p.accent.opacity(0.22), in: Capsule())
                                .foregroundStyle(p.accent)
                        }
                        .buttonStyle(.plain)
                        .help("Click to cycle Fit / Fit Width (W) / 100% (1)")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(p.borderStroke, lineWidth: 0.75))
            }

            Spacer()

            HStack(spacing: 4) {
                hudButton(icon: "folder", help: "Open File or Folder (⌘O)") {
                    store.presentOpenPanel()
                }

                Menu {
                    Button("Copy Image / Frame (⌘C)") { store.copyPrimaryToClipboard() }
                    Button("Copy File Reference") { store.copyFileReference() }
                    Divider()
                    Button("Copy Path (⇧⌘C)") { store.copyPath() }
                    Button("Copy Shell Quoted Path") { store.copyQuotedPath() }
                    Button("Copy Filename (⌥⌘C)") { store.copyFilename() }
                    Button("Copy Markdown Link") { store.copyMarkdown() }
                    if store.currentItem?.kind == .image {
                        Button("Copy Base64 Data URI") { store.copyBase64() }
                    }
                    Divider()
                    Button("Reveal in Finder (⌘R)") { store.revealInFinder() }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(p.primaryText.opacity(0.85))
                        .frame(width: 28, height: 26)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Copy Path / Clipboard Actions")

                if store.currentItem?.kind == .image, store.viewMode == .single {
                    hudButton(
                        icon: "eyedropper.halffull",
                        isActive: store.isColorLoupeActive,
                        help: "Color Loupe (P)"
                    ) {
                        store.isColorLoupeActive.toggle()
                    }

                    hudButton(icon: "rotate.right", help: "Rotate 90° (R)") {
                        store.transform.rotateClockwise()
                    }
                }

                hudButton(
                    icon: store.viewMode == .grid ? "rectangle.inset.filled" : "square.grid.2x2",
                    isActive: store.viewMode == .grid,
                    help: "Toggle Grid View (G / Esc)"
                ) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        store.viewMode = store.viewMode == .grid ? .single : .grid
                    }
                }

                hudButton(
                    icon: "film.stack",
                    isActive: store.isFilmstripVisible,
                    help: "Toggle Filmstrip (F)"
                ) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        store.isFilmstripVisible.toggle()
                    }
                }

                Menu {
                    ForEach(AppTheme.allCases) { theme in
                        Button {
                            store.setTheme(theme)
                        } label: {
                            HStack {
                                Label(theme.displayName, systemImage: theme.symbolName)
                                if store.theme == theme {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: store.theme.symbolName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(p.primaryText.opacity(0.85))
                        .frame(width: 28, height: 26)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Switch Theme (C)")

                hudButton(
                    icon: store.isAlwaysOnTop ? "pin.fill" : "pin",
                    isActive: store.isAlwaysOnTop,
                    help: "Pin Window on Top (T)"
                ) {
                    store.toggleAlwaysOnTop()
                }

                hudButton(
                    icon: "info.circle",
                    isActive: store.isInspectorVisible,
                    help: "Inspector & Histogram (I)"
                ) {
                    store.isInspectorVisible.toggle()
                }

                hudButton(
                    icon: "questionmark.circle",
                    isActive: store.isShortcutsHelpVisible,
                    help: "Keyboard Shortcuts (?)"
                ) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        store.isShortcutsHelpVisible.toggle()
                    }
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(p.borderStroke, lineWidth: 0.75))
        }
    }

    private func hudButton(icon: String, isActive: Bool = false, help: String, action: @escaping () -> Void) -> some View {
        let p = store.palette
        return Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isActive ? p.accent : p.primaryText.opacity(0.85))
                .frame(width: 28, height: 26)
                .background(isActive ? p.accent.opacity(0.18) : .clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var edgeNavigationArrows: some View {
        HStack {
            edgeArrowButton(icon: "chevron.left") { store.selectPrevious() }
                .padding(.leading, 14)
            Spacer()
            edgeArrowButton(icon: "chevron.right") { store.selectNext() }
                .padding(.trailing, 14)
        }
        .allowsHitTesting(true)
    }

    private func edgeArrowButton(icon: String, action: @escaping () -> Void) -> some View {
        let p = store.palette
        return Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(p.primaryText.opacity(0.9))
                .frame(width: 38, height: 38)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(p.borderStroke, lineWidth: 0.75))
                .contentShape(Circle())
                .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
    }

    private func toastPill(_ toast: ToastMessage) -> some View {
        let p = store.palette
        return HStack(spacing: 8) {
            Image(systemName: toast.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(p.accent)
            Text(toast.text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(p.primaryText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(p.borderStroke, lineWidth: 0.75))
        .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
    }

    // MARK: - Drag & Drop

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            var droppedURL: URL?
            if let data = item as? Data {
                droppedURL = URL(dataRepresentation: data, relativeTo: nil)
            } else if let url = item as? URL {
                droppedURL = url
            }
            if let droppedURL {
                Task { @MainActor in
                    store.open(url: droppedURL)
                }
            }
        }
        return true
    }
}
