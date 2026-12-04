import AppKit
import AVFoundation
import Combine
import Foundation
import GlintCore
import SwiftUI

/// Toast feedback pill displayed transiently at the bottom-center of the stage.
struct ToastMessage: Equatable, Identifiable {
    let id = UUID()
    let icon: String
    let text: String
}

/// Primary viewer presentation mode.
enum ViewMode: Equatable {
    case single
    case grid
}

/// Central @MainActor state store coordinating directory scanning, caching, transforms, and playback.
@MainActor
final class ViewerStore: ObservableObject {
    @Published private(set) var currentDirectory: URL?
    @Published private(set) var allItems: [MediaItem] = []
    @Published private(set) var items: [MediaItem] = []
    @Published var selectedIndex: Int = 0
    @Published var query = MediaQuery()
    @Published var viewMode: ViewMode = .single

    @Published var transform = ViewerTransform()
    @Published private(set) var currentDecodedImage: DecodedImage?
    @Published private(set) var currentMetadata: MediaMetadata?
    @Published private(set) var isLoadingCurrent: Bool = false

    @Published var isInspectorVisible: Bool = false {
        didSet {
            if isInspectorVisible {
                loadHistogramIfNeeded()
            }
        }
    }
    @Published var isFilmstripVisible: Bool = true
    @Published var isHUDVisible: Bool = true
    private var hudHoverCount: Int = 0
    @Published var isAlwaysOnTop: Bool = false
    @Published var isColorLoupeActive: Bool = false
    @Published var isSlideshowRunning: Bool = false
    @Published var isSearchFocused: Bool = false
    @Published var isShortcutsHelpVisible: Bool = false
    @Published var theme: AppTheme = {
        let saved = UserDefaults.standard.string(forKey: "glint.theme") ?? ""
        return AppTheme(rawValue: saved) ?? .obsidian
    }()
    @Published var toast: ToastMessage?

    var palette: ThemePalette {
        ThemePalette.palette(for: theme)
    }

    /// Shared playback state so keyboard shortcuts (Space, J/K/L, arrows) work across video/audio.
    @Published var activePlayer: AVPlayer?
    @Published var isPlaying: Bool = false
    @Published var isLooping: Bool = true
    @Published var playbackRate: Float = 1.0
    @Published var isMuted: Bool = false
    @Published var volume: Float = 0.85

    let cache = MediaCache()
    private let scanner = DirectoryScanner()
    private var loadTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var hudHideTask: Task<Void, Never>?
    private var slideshowTask: Task<Void, Never>?
    private var endObserver: NSObjectProtocol?

    var currentItem: MediaItem? {
        guard items.indices.contains(selectedIndex) else { return nil }
        return items[selectedIndex]
    }

    var countsByKind: (all: Int, image: Int, video: Int, audio: Int) {
        var img = 0
        var vid = 0
        var aud = 0
        for item in allItems {
            switch item.kind {
            case .image: img += 1
            case .video: vid += 1
            case .audio: aud += 1
            }
        }
        return (allItems.count, img, vid, aud)
    }

    // MARK: - Opening Files & Folders

    func open(urls: [URL]) {
        guard let first = urls.first else { return }
        open(url: first)
    }

    func open(url: URL) {
        let standardized = url.standardizedFileURL
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: standardized.path, isDirectory: &isDir) else {
            showToast(icon: "exclamationmark.triangle", text: "File not found")
            return
        }

        let directoryURL = isDir.boolValue ? standardized : standardized.deletingLastPathComponent()
        let targetFileURL = isDir.boolValue ? nil : standardized

        do {
            let scanned = try scanner.scan(directoryURL: directoryURL, includeHidden: query.includeHidden)
            currentDirectory = directoryURL
            allItems = scanned
            query.filter = .all
            query.searchText = ""
            rebuildVisibleItems(selecting: targetFileURL)
            viewMode = (targetFileURL == nil && items.count > 1) ? .grid : .single
            if targetFileURL != nil {
                viewMode = .single
            }
            loadCurrentItem()
        } catch {
            showToast(icon: "exclamationmark.triangle", text: "Cannot read folder: \(error.localizedDescription)")
        }
    }

    func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Open"
        panel.message = "Select an image, video, audio file, or folder"
        if panel.runModal() == .OK, let url = panel.url {
            open(url: url)
        }
    }

    func refreshDirectory() {
        guard let dir = currentDirectory else { return }
        let previousURL = currentItem?.url
        if let scanned = try? scanner.scan(directoryURL: dir, includeHidden: query.includeHidden) {
            allItems = scanned
            rebuildVisibleItems(selecting: previousURL)
            loadCurrentItem()
            showToast(icon: "arrow.clockwise", text: "Refreshed (\(items.count) items)")
        }
    }

    // MARK: - Filtering & Sorting

    func setFilter(_ filter: MediaFilterKind) {
        let previousURL = currentItem?.url
        query.filter = filter
        rebuildVisibleItems(selecting: previousURL)
        loadCurrentItem()
    }

    func setSort(key: MediaSortKey) {
        let previousURL = currentItem?.url
        if query.sortKey == key {
            query.sortDirection = query.sortDirection.toggled
        } else {
            query.sortKey = key
            query.sortDirection = .ascending
        }
        rebuildVisibleItems(selecting: previousURL)
        loadCurrentItem()
    }

    func updateSearchText(_ text: String) {
        let previousURL = currentItem?.url
        query.searchText = text
        rebuildVisibleItems(selecting: previousURL)
        loadCurrentItem()
    }

    private func rebuildVisibleItems(selecting targetURL: URL?) {
        items = scanner.apply(query: query, to: allItems)
        if let targetURL, let idx = items.firstIndex(where: { $0.url == targetURL }) {
            selectedIndex = idx
        } else {
            selectedIndex = min(max(0, selectedIndex), max(0, items.count - 1))
        }
    }

    // MARK: - Navigation

    func select(index: Int, switchToSingle: Bool = false) {
        guard items.indices.contains(index) else { return }
        selectedIndex = index
        if switchToSingle {
            viewMode = .single
        }
        loadCurrentItem()
    }

    func selectNext() {
        guard !items.isEmpty else { return }
        selectedIndex = (selectedIndex + 1) % items.count
        loadCurrentItem()
    }

    func selectPrevious() {
        guard !items.isEmpty else { return }
        selectedIndex = (selectedIndex - 1 + items.count) % items.count
        loadCurrentItem()
    }

    func selectFirst() {
        guard !items.isEmpty else { return }
        selectedIndex = 0
        loadCurrentItem()
    }

    func selectLast() {
        guard !items.isEmpty else { return }
        selectedIndex = items.count - 1
        loadCurrentItem()
    }

    func selectByOffset(_ delta: Int) {
        guard !items.isEmpty else { return }
        let clamped = min(max(0, selectedIndex + delta), items.count - 1)
        if clamped != selectedIndex {
            selectedIndex = clamped
            loadCurrentItem()
        }
    }

    func openSelectedFromGrid() {
        guard viewMode == .grid, currentItem != nil else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            viewMode = .single
        }
        loadCurrentItem()
    }

    func perform(_ action: KeyAction) {
        pokeHUD()
        switch action {
        case .previousItem: selectPrevious()
        case .nextItem: selectNext()
        case .gridRowUp: selectByOffset(-4)
        case .gridRowDown: selectByOffset(4)
        case .scrollUp:
            transform.offset.height += 320
        case .scrollDown:
            transform.offset.height -= 320
        case .firstItem: selectFirst()
        case .lastItem: selectLast()
        case .jumpBackward: selectByOffset(-5)
        case .jumpForward: selectByOffset(5)
        case .openSelectedFromGrid: openSelectedFromGrid()
        case .smartEscape: handleEscape()
        case .toggleGrid:
            let enteringGrid = viewMode != .grid
            if enteringGrid { cache.cancelPrefetching() }
            withAnimation(.easeInOut(duration: 0.18)) {
                viewMode = enteringGrid ? .grid : .single
            }
        case .focusSearch:
            withAnimation(.easeInOut(duration: 0.18)) { viewMode = .grid }
            isSearchFocused = true
        case .toggleInspector: isInspectorVisible.toggle()
        case .toggleFilmstrip:
            withAnimation(.easeInOut(duration: 0.18)) { isFilmstripVisible.toggle() }
        case .toggleColorLoupe:
            guard currentItem?.kind == .image else { return }
            isColorLoupeActive.toggle()
            showToast(
                icon: "eyedropper.halffull",
                text: isColorLoupeActive ? "Color Loupe Active (Click to Copy Hex)" : "Color Loupe Off"
            )
        case .toggleAlwaysOnTop: toggleAlwaysOnTop()
        case .toggleSlideshow: toggleSlideshow()
        case .toggleShortcutsHelp:
            withAnimation(.easeOut(duration: 0.16)) { isShortcutsHelpVisible.toggle() }
        case .cycleTheme: cycleTheme()
        case .toggleFullscreen: NSApp.keyWindow?.toggleFullScreen(nil)
        case .filter(let kind):
            setFilter(kind)
            showToast(icon: kind.symbolName, text: "Filter: \(kind.title)")
        case .fitWindow:
            transform.fitToWindow()
            showToast(icon: "arrow.up.left.and.arrow.down.right", text: "Fit to Window")
        case .fitWidth:
            transform.fitToWidth()
            showToast(icon: "arrow.left.and.right", text: "Fit to Width (Scroll)")
        case .actualSize:
            transform.setActualSize()
            showToast(icon: "1.magnifyingglass", text: "Actual Size (100%)")
        case .zoom200:
            transform.fitMode = .manual
            transform.scale = 2.0
            showToast(icon: "plus.magnifyingglass", text: "Zoom 200%")
        case .zoomIn: transform.zoom(by: 1.25, currentEffectiveScale: 1.0)
        case .zoomOut: transform.zoom(by: 0.8, currentEffectiveScale: 1.0)
        case .rotateCW: transform.rotateClockwise()
        case .rotateCCW: transform.rotateCounterClockwise()
        case .flipHorizontal: transform.toggleFlipHorizontal()
        case .flipVertical: transform.toggleFlipVertical()
        case .togglePlayPause: togglePlayPause()
        case .stepFrameBack: stepFrame(forward: false)
        case .stepFrameForward: stepFrame(forward: true)
        case .seekBack: seekRelative(seconds: -5)
        case .seekForward: seekRelative(seconds: 5)
        case .toggleMute: toggleMute()
        case .copyPrimary: copyPrimaryToClipboard()
        case .copyPath: copyPath()
        case .copyFilename: copyFilename()
        case .revealInFinder: revealInFinder()
        case .moveToTrash: moveCurrentToTrash()
        }
    }

    /// Smart cascading Esc behavior: closes overlays -> resets zoom -> returns to Grid -> clears filter.
    func handleEscape() {
        if isShortcutsHelpVisible {
            withAnimation(.easeOut(duration: 0.16)) { isShortcutsHelpVisible = false }
            return
        }
        if isColorLoupeActive {
            isColorLoupeActive = false
            showToast(icon: "eyedropper.halffull", text: "Color Loupe Off")
            return
        }
        if isInspectorVisible {
            withAnimation(.easeOut(duration: 0.2)) { isInspectorVisible = false }
            return
        }
        if viewMode == .single {
            if currentItem?.kind == .image, transform.fitMode == .manual {
                if let img = currentDecodedImage, ViewerTransform.isLongVerticalImage(pixelSize: img.pixelSize) {
                    transform.fitToWidth()
                    showToast(icon: "arrow.left.and.right", text: "Fit to Width")
                } else {
                    transform.fitToWindow()
                    showToast(icon: "arrow.up.left.and.arrow.down.right", text: "Fit to Window")
                }
                return
            }
            if currentDirectory != nil {
                activePlayer?.pause()
                isPlaying = false
                cache.cancelPrefetching()
                withAnimation(.easeInOut(duration: 0.18)) {
                    viewMode = .grid
                }
                return
            }
        }
        if viewMode == .grid {
            if !query.searchText.isEmpty || query.filter != .all {
                query.searchText = ""
                query.filter = .all
                rebuildVisibleItems(selecting: currentItem?.url)
                showToast(icon: "line.3.horizontal.decrease.circle", text: "Cleared Filter")
                return
            }
            if let window = NSApp.keyWindow, window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
                return
            }
            if currentItem != nil {
                withAnimation(.easeInOut(duration: 0.18)) {
                    viewMode = .single
                }
            }
        }
    }

    // MARK: - Theme Management

    func setTheme(_ newTheme: AppTheme) {
        theme = newTheme
        UserDefaults.standard.set(newTheme.rawValue, forKey: "glint.theme")
        applyThemeToWindows()
        showToast(icon: newTheme.symbolName, text: "Theme: \(newTheme.displayName)")
    }

    func cycleTheme() {
        setTheme(theme.next)
    }

    func applyThemeToWindows() {
        let bgColor = palette.windowNSColor
        let appearance = NSAppearance(named: theme.isLight ? .aqua : .darkAqua)
        for window in NSApp.windows {
            window.backgroundColor = bgColor
            window.appearance = appearance
        }
    }

    // MARK: - Loading Current Media

    private func loadCurrentItem() {
        loadTask?.cancel()
        teardownActivePlayer()
        transform.reset()
        isColorLoupeActive = false
        currentMetadata = nil

        guard let item = currentItem else {
            currentDecodedImage = nil
            isLoadingCurrent = false
            return
        }

        let cache = self.cache
        let snapshotItems = self.items
        let snapshotIndex = self.selectedIndex
        let shouldPrefetch = (viewMode == .single)
        let wantsHistogram = isInspectorVisible

        if !shouldPrefetch {
            cache.cancelPrefetching()
        }

        switch item.kind {
        case .image:
            // Fast synchronous cache hit: 0ms switch with zero spinner flash!
            if let cached = cache.cachedFullImage(for: item.url) {
                currentDecodedImage = cached
                transform = ViewerTransform.initial(for: cached.pixelSize)
                isLoadingCurrent = false
                if shouldPrefetch {
                    cache.prefetchNeighbors(around: snapshotIndex, in: snapshotItems)
                }
                loadTask = Task { [weak self] in
                    let meta = await Task.detached(priority: .utility) {
                        ImageDecoder.extractImageMetadata(
                            from: item.url,
                            decodedImage: cached.cgImage,
                            includeHistogram: wantsHistogram
                        )
                    }.value
                    guard !Task.isCancelled, let self else { return }
                    self.currentMetadata = meta
                }
                return
            }

            isLoadingCurrent = true
            loadTask = Task { [weak self] in
                let decoded = await cache.fullImage(for: item.url)
                guard !Task.isCancelled, let self else { return }
                self.currentDecodedImage = decoded
                if let decoded {
                    self.transform = ViewerTransform.initial(for: decoded.pixelSize)
                }
                self.isLoadingCurrent = false
                if shouldPrefetch {
                    cache.prefetchNeighbors(around: snapshotIndex, in: snapshotItems)
                }
                let meta = await Task.detached(priority: .utility) {
                    ImageDecoder.extractImageMetadata(
                        from: item.url,
                        decodedImage: decoded?.cgImage,
                        includeHistogram: wantsHistogram
                    )
                }.value
                guard !Task.isCancelled else { return }
                self.currentMetadata = meta
            }

        case .video, .audio:
            currentDecodedImage = nil
            isLoadingCurrent = false
            setupPlayer(for: item)
            loadTask = Task { [weak self] in
                if shouldPrefetch {
                    cache.prefetchNeighbors(around: snapshotIndex, in: snapshotItems)
                }
                let meta = await AVMetadataLoader.loadMetadata(for: item)
                guard !Task.isCancelled, let self else { return }
                self.currentMetadata = meta
            }
        }
    }

    private func loadHistogramIfNeeded() {
        guard let item = currentItem,
              item.kind == .image,
              currentMetadata?.histogram == nil,
              let cg = currentDecodedImage?.cgImage else {
            return
        }
        let targetURL = item.url
        Task { [weak self] in
            let meta = await Task.detached(priority: .utility) {
                ImageDecoder.extractImageMetadata(from: targetURL, decodedImage: cg, includeHistogram: true)
            }.value
            guard let self, self.currentItem?.url == targetURL else { return }
            self.currentMetadata = meta
        }
    }

    // MARK: - AVPlayer Management

    private func setupPlayer(for item: MediaItem) {
        let playerItem = AVPlayerItem(url: item.url)
        let player = AVPlayer(playerItem: playerItem)
        player.volume = volume
        player.isMuted = isMuted
        player.automaticallyWaitsToMinimizeStalling = true

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: playerItem,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handlePlaybackEnded()
            }
        }

        activePlayer = player
        player.play()
        player.rate = playbackRate
        isPlaying = true
    }

    private func teardownActivePlayer() {
        if let observer = endObserver {
            NotificationCenter.default.removeObserver(observer)
            endObserver = nil
        }
        activePlayer?.pause()
        activePlayer?.replaceCurrentItem(with: nil)
        activePlayer = nil
        isPlaying = false
    }

    private func handlePlaybackEnded() {
        if isLooping {
            activePlayer?.seek(to: .zero)
            activePlayer?.play()
            activePlayer?.rate = playbackRate
            isPlaying = true
        } else {
            isPlaying = false
        }
    }

    func togglePlayPause() {
        guard let player = activePlayer else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            player.rate = playbackRate
            isPlaying = true
        }
    }

    func stepFrame(forward: Bool) {
        guard let player = activePlayer, let item = player.currentItem else { return }
        player.pause()
        isPlaying = false
        item.step(byCount: forward ? 1 : -1)
    }

    func seekRelative(seconds: Double) {
        guard let player = activePlayer else { return }
        let current = CMTimeGetSeconds(player.currentTime())
        let target = max(0, current + seconds)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func setPlaybackRate(_ rate: Float) {
        playbackRate = rate
        if isPlaying {
            activePlayer?.rate = rate
        }
        showToast(icon: "gauge.with.dots.needle.67percent", text: String(format: "%.2gx Speed", rate))
    }

    func toggleMute() {
        isMuted.toggle()
        activePlayer?.isMuted = isMuted
    }

    func setVolume(_ newVolume: Float) {
        volume = min(max(newVolume, 0), 1)
        activePlayer?.volume = volume
        if volume > 0 && isMuted {
            isMuted = false
            activePlayer?.isMuted = false
        }
    }

    // MARK: - Clipboard & File Actions

    func copyPrimaryToClipboard() {
        guard let item = currentItem else { return }
        switch item.kind {
        case .image:
            if let cg = currentDecodedImage?.cgImage {
                let nsImage = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                ClipboardService.copyImage(nsImage, sourceURL: item.url)
                showToast(icon: "doc.on.clipboard", text: "Copied Image to Clipboard")
            } else {
                ClipboardService.copyFileURL(of: item)
                showToast(icon: "doc.on.clipboard", text: "Copied File to Clipboard")
            }
        case .video:
            copyCurrentVideoFrame()
        case .audio:
            ClipboardService.copyFileURL(of: item)
            showToast(icon: "doc.on.clipboard", text: "Copied Audio File")
        }
    }

    func copyCurrentVideoFrame() {
        guard let item = currentItem else { return }
        guard let player = activePlayer else {
            ClipboardService.copyFileURL(of: item)
            showToast(icon: "doc.on.clipboard", text: "Copied Video File")
            return
        }
        let time = player.currentTime()
        let videoURL = item.url
        Task { [weak self] in
            if let frame = await VideoFrameExporter.captureFrame(from: videoURL, at: time) {
                ClipboardService.copyImage(frame)
                self?.showToast(icon: "camera.viewfinder", text: "Copied Video Frame to Clipboard")
            } else {
                ClipboardService.copyFileURL(of: item)
                self?.showToast(icon: "doc.on.clipboard", text: "Copied Video File")
            }
        }
    }

    func copyPath() {
        guard let item = currentItem else { return }
        ClipboardService.copyPath(of: item)
        showToast(icon: "link", text: "Copied Path")
    }

    func copyQuotedPath() {
        guard let item = currentItem else { return }
        ClipboardService.copyQuotedPath(of: item)
        showToast(icon: "terminal", text: "Copied Shell Path")
    }

    func copyFilename() {
        guard let item = currentItem else { return }
        ClipboardService.copyFilename(of: item)
        showToast(icon: "textformat", text: "Copied Filename")
    }

    func copyMarkdown() {
        guard let item = currentItem else { return }
        ClipboardService.copyText(ClipboardService.markdownSnippet(for: item))
        showToast(icon: "curlybraces", text: "Copied Markdown Link")
    }

    func copyBase64() {
        guard let item = currentItem else { return }
        if ClipboardService.copyBase64DataURI(of: item) {
            showToast(icon: "chevron.left.forwardslash.chevron.right", text: "Copied Base64 Data URI")
        } else {
            showToast(icon: "exclamationmark.triangle", text: "Image too large (>8 MB) or unsupported")
        }
    }

    func copyFileReference() {
        guard let item = currentItem else { return }
        ClipboardService.copyFileURL(of: item)
        showToast(icon: "folder.badge.plus", text: "Copied File Reference")
    }

    func revealInFinder() {
        guard let item = currentItem else { return }
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func moveCurrentToTrash() {
        guard let item = currentItem else { return }
        do {
            try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
            allItems.removeAll { $0.url == item.url }
            items.removeAll { $0.url == item.url }
            if selectedIndex >= items.count {
                selectedIndex = max(0, items.count - 1)
            }
            loadCurrentItem()
            showToast(icon: "trash", text: "Moved \(item.name) to Trash")
        } catch {
            showToast(icon: "exclamationmark.triangle", text: "Failed to trash file")
        }
    }

    // MARK: - Window, HUD, Slideshow & Toast

    func toggleSlideshow() {
        isSlideshowRunning.toggle()
        slideshowTask?.cancel()
        if isSlideshowRunning {
            showToast(icon: "play.rectangle", text: "Slideshow Started (3s)")
            slideshowTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled, let self, self.isSlideshowRunning else { break }
                    self.selectNext()
                }
            }
        } else {
            showToast(icon: "pause.rectangle", text: "Slideshow Paused")
        }
    }

    func toggleAlwaysOnTop() {
        isAlwaysOnTop.toggle()
        updateWindowLevel()
        showToast(
            icon: isAlwaysOnTop ? "pin.fill" : "pin.slash",
            text: isAlwaysOnTop ? "Pinned on Top" : "Unpinned"
        )
    }

    func updateWindowLevel() {
        if let window = NSApp.keyWindow ?? NSApp.windows.first {
            window.level = isAlwaysOnTop ? .floating : .normal
        }
    }

    func setHUDHover(_ hovering: Bool) {
        hudHoverCount = max(0, hudHoverCount + (hovering ? 1 : -1))
        if hudHoverCount > 0 {
            hudHideTask?.cancel()
            if !isHUDVisible {
                withAnimation(.easeOut(duration: 0.16)) { isHUDVisible = true }
            }
        } else {
            pokeHUD()
        }
    }

    func pokeHUD() {
        if !isHUDVisible {
            withAnimation(.easeOut(duration: 0.18)) {
                isHUDVisible = true
            }
        }
        hudHideTask?.cancel()
        guard viewMode == .single, !isInspectorVisible, !isSearchFocused, hudHoverCount == 0 else { return }
        hudHideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled, let self else { return }
            if self.viewMode == .single && !self.isInspectorVisible && !self.isSearchFocused && self.hudHoverCount == 0 {
                withAnimation(.easeInOut(duration: 0.35)) {
                    self.isHUDVisible = false
                }
            }
        }
    }

    func showToast(icon: String, text: String) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
            toast = ToastMessage(icon: icon, text: text)
        }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                self.toast = nil
            }
        }
    }
}
