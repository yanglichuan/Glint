import AppKit
import GlintCore
import SwiftUI
import UniformTypeIdentifiers

/// Root window orchestrating floating glass HUD, media stage, filmstrip, inspector, drag-and-drop, and key routing.
struct MainWindowView: View {
    @EnvironmentObject private var store: ViewerStore
    @State private var isDropTargeted = false
    @State private var keyMonitor: Any?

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
        .frame(minWidth: 760, minHeight: 500)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: handleDrop)
        .onAppear {
            installKeyMonitor()
            store.pokeHUD()
        }
        .onDisappear {
            removeKeyMonitor()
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

            if store.currentDirectory != nil {
                VStack(spacing: 0) {
                    if store.isHUDVisible || store.viewMode == .grid {
                        floatingTopBar
                            .padding(.top, 10)
                            .padding(.horizontal, 14)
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
            }

            if store.viewMode == .single, store.items.count > 1, store.isHUDVisible {
                edgeNavigationArrows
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

                    if item.kind == .image, !store.transform.isFitToWindow {
                        Text("\(Int((store.transform.scale * 100).rounded()))%")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(p.accent.opacity(0.22), in: Capsule())
                            .foregroundStyle(p.accent)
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

    // MARK: - Zero-Latency Keyboard Router

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Do not hijack typing inside a focused TextField
            if let firstResponder = NSApp.keyWindow?.firstResponder, firstResponder is NSTextView {
                if event.keyCode == 53 { // Escape exits search
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    return nil
                }
                return event
            }
            return handleKeyEvent(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let rawChars = event.characters ?? ""

        if mods == .command {
            return handleCommandKey(chars: chars, keyCode: event.keyCode)
        }
        if mods == [.command, .shift], chars == "c" {
            store.copyPath()
            return true
        }
        if mods == [.command, .option], chars == "c" {
            store.copyFilename()
            return true
        }
        if mods == .option {
            return handleOptionKey(chars: chars)
        }
        guard mods.isEmpty || mods == .shift else { return false }
        return handlePlainKey(chars: chars, rawChars: rawChars, isShift: mods == .shift, keyCode: event.keyCode)
    }

    private func handleOptionKey(chars: String) -> Bool {
        switch chars {
        case "1": store.setFilter(.all); store.showToast(icon: "square.grid.2x2", text: "Filter: All"); return true
        case "2": store.setFilter(.image); store.showToast(icon: "photo", text: "Filter: Images"); return true
        case "3": store.setFilter(.video); store.showToast(icon: "film", text: "Filter: Videos"); return true
        case "4": store.setFilter(.audio); store.showToast(icon: "music.note", text: "Filter: Audio"); return true
        default: return false
        }
    }

    private func handleCommandKey(chars: String, keyCode: UInt16) -> Bool {
        switch chars {
        case "c":
            store.copyPrimaryToClipboard()
            return true
        case "f":
            withAnimation(.easeInOut(duration: 0.18)) { store.viewMode = .grid }
            store.isSearchFocused = true
            return true
        case "r":
            store.revealInFinder()
            return true
        case "0":
            store.transform.fitToWindow()
            return true
        case "1":
            store.transform.setActualSize()
            return true
        case "2":
            store.transform.isFitToWindow = false
            store.transform.scale = 2.0
            return true
        case "=", "+":
            store.transform.zoom(by: 1.25, currentEffectiveScale: 1.0)
            return true
        case "-":
            store.transform.zoom(by: 0.8, currentEffectiveScale: 1.0)
            return true
        default:
            if keyCode == 51 { // Cmd + Backspace -> Move to Trash
                store.moveCurrentToTrash()
                return true
            }
            if keyCode == 36 { // Cmd + Return -> Toggle Fullscreen
                NSApp.keyWindow?.toggleFullScreen(nil)
                return true
            }
            return false
        }
    }

    private func handlePlainKey(chars: String, rawChars: String, isShift: Bool, keyCode: UInt16) -> Bool {
        if rawChars == "?" {
            withAnimation(.easeOut(duration: 0.16)) {
                store.isShortcutsHelpVisible.toggle()
            }
            return true
        }
        switch keyCode {
        case 123: // Left arrow
            store.selectPrevious()
            return true
        case 124: // Right arrow
            store.selectNext()
            return true
        case 126: // Up arrow
            if store.viewMode == .grid {
                store.selectByOffset(-4)
                return true
            }
            store.selectPrevious()
            return true
        case 125: // Down arrow
            if store.viewMode == .grid {
                store.selectByOffset(4)
                return true
            }
            store.selectNext()
            return true
        case 115: // Home
            store.selectFirst()
            return true
        case 119: // End
            store.selectLast()
            return true
        case 116: // Page Up
            store.selectByOffset(-5)
            return true
        case 121: // Page Down
            store.selectByOffset(5)
            return true
        case 36, 76: // Return / Enter
            if store.viewMode == .grid {
                store.openSelectedFromGrid()
                return true
            }
            return false
        case 49: // Space
            if store.currentItem?.kind == .video || store.currentItem?.kind == .audio {
                store.togglePlayPause()
            } else {
                withAnimation(.easeInOut(duration: 0.18)) {
                    store.viewMode = store.viewMode == .grid ? .single : .grid
                }
            }
            return true
        case 53: // Escape -> Smart cascading back
            store.handleEscape()
            return true
        default:
            return handleLetterShortcut(chars, isShift: isShift)
        }
    }

    private func handleLetterShortcut(_ chars: String, isShift: Bool) -> Bool {
        switch chars {
        case "a":
            store.selectPrevious()
            return true
        case "d":
            store.selectNext()
            return true
        case "[":
            store.selectFirst()
            return true
        case "]":
            store.selectLast()
            return true
        case "/":
            withAnimation(.easeInOut(duration: 0.18)) { store.viewMode = .grid }
            store.isSearchFocused = true
            return true
        case "c":
            store.cycleTheme()
            return true
        case "g":
            withAnimation(.easeInOut(duration: 0.18)) {
                store.viewMode = store.viewMode == .grid ? .single : .grid
            }
            return true
        case "i":
            store.isInspectorVisible.toggle()
            return true
        case "f":
            withAnimation(.easeInOut(duration: 0.18)) {
                store.isFilmstripVisible.toggle()
            }
            return true
        case "p":
            if store.currentItem?.kind == .image {
                store.isColorLoupeActive.toggle()
                store.showToast(
                    icon: "eyedropper.halffull",
                    text: store.isColorLoupeActive ? "Color Loupe Active (Click to Copy Hex)" : "Color Loupe Off"
                )
                return true
            }
            return false
        case "t":
            store.toggleAlwaysOnTop()
            return true
        case "s":
            store.toggleSlideshow()
            return true
        case "r":
            if isShift {
                store.transform.rotateCounterClockwise()
            } else {
                store.transform.rotateClockwise()
            }
            return true
        case "h":
            store.transform.toggleFlipHorizontal()
            return true
        case "v":
            store.transform.toggleFlipVertical()
            return true
        case "0":
            store.transform.fitToWindow()
            return true
        case "1":
            store.transform.setActualSize()
            return true
        case "2":
            store.transform.isFitToWindow = false
            store.transform.scale = 2.0
            return true
        case "=", "+":
            store.transform.zoom(by: 1.25, currentEffectiveScale: 1.0)
            return true
        case "-":
            store.transform.zoom(by: 0.8, currentEffectiveScale: 1.0)
            return true
        case ",":
            store.stepFrame(forward: false)
            return true
        case ".":
            store.stepFrame(forward: true)
            return true
        case "j":
            store.seekRelative(seconds: -5)
            return true
        case "k":
            store.togglePlayPause()
            return true
        case "l":
            store.seekRelative(seconds: 5)
            return true
        case "m":
            store.toggleMute()
            return true
        default:
            return false
        }
    }
}
