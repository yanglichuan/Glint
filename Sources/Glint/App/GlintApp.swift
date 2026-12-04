import AppKit
import GlintCore
import SwiftUI

/// Custom single NSWindow with deterministic keyboard routing (fixes macOS arrow-key modifier flags).
final class GlintWindow: NSWindow {
    weak var viewerStore: ViewerStore?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, handleKeyDown(event) {
            return
        }
        super.sendEvent(event)
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        guard let store = viewerStore else { return false }

        // Allow typing normally inside search TextField; Esc exits search focus.
        if let responder = firstResponder, responder is NSTextView {
            if event.keyCode == KeyActionRouter.keyEscape {
                makeFirstResponder(nil)
                return true
            }
            return false
        }

        // Only consider user modifiers; explicitly ignore macOS .numericPad & .function on arrow keys!
        var mods: KeyModifiers = []
        let flags = event.modifierFlags
        if flags.contains(.command) { mods.insert(.command) }
        if flags.contains(.shift)   { mods.insert(.shift) }
        if flags.contains(.option)  { mods.insert(.option) }
        if flags.contains(.control) { mods.insert(.control) }

        let context = KeyRoutingContext(
            isGridMode: store.viewMode == .grid,
            isPlayableMedia: store.currentItem?.kind == .video || store.currentItem?.kind == .audio,
            isScrollableImage: store.viewMode == .single
                && store.currentItem?.kind == .image
                && (store.transform.fitMode == .fitWidth || store.transform.fitMode == .manual)
        )

        guard let action = KeyActionRouter.route(
            keyCode: event.keyCode,
            charactersIgnoringModifiers: event.charactersIgnoringModifiers ?? "",
            rawCharacters: event.characters ?? "",
            modifiers: mods,
            context: context
        ) else {
            return false
        }

        store.perform(action)
        return true
    }
}

/// Pure AppKit single-window lifecycle: guarantees exactly ONE window even on repeated Finder/CLI opens.
@MainActor
final class GlintAppDelegate: NSObject, NSApplicationDelegate {
    let store = ViewerStore()
    private var mainWindow: GlintWindow?
    private var snapshotOutputDir: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildMenuBar()
        createMainWindowIfNeeded()

        let args = Array(CommandLine.arguments.dropFirst())
        if let snapIdx = args.firstIndex(of: "--snapshot"), args.indices.contains(snapIdx + 1) {
            snapshotOutputDir = URL(fileURLWithPath: args[snapIdx + 1], isDirectory: true)
        }
        let fileArgs = args.enumerated().compactMap { idx, arg -> String? in
            if arg == "--snapshot" { return nil }
            if idx > 0 && args[idx - 1] == "--snapshot" { return nil }
            return arg.hasPrefix("-") ? nil : arg
        }
        if let firstArg = fileArgs.first {
            store.open(url: URL(fileURLWithPath: firstArg).standardizedFileURL)
        }

        bringWindowToFront()

        if let outDir = snapshotOutputDir {
            snapshotOutputDir = nil
            Task { @MainActor in
                await captureSnapshots(outputDir: outDir)
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        createMainWindowIfNeeded()
        store.open(urls: urls)
        bringWindowToFront()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        createMainWindowIfNeeded()
        bringWindowToFront()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    private func createMainWindowIfNeeded() {
        if mainWindow != nil { return }

        let window = GlintWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1140, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.viewerStore = store
        window.title = "Glint"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = false
        window.minSize = NSSize(width: 760, height: 500)
        window.collectionBehavior = [.fullScreenPrimary]
        window.center()

        let rootView = MainWindowView()
            .environmentObject(store)
        let hostingView = NSHostingView(rootView: rootView)
        window.contentView = hostingView
        mainWindow = window
        store.applyThemeToWindows()
    }

    private func bringWindowToFront() {
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Native Menu Bar

    private func buildMenuBar() {
        let mainMenu = NSMenu()
        NSApp.mainMenu = mainMenu

        // App Menu
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        appMenu.addItem(withTitle: "About Glint", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Glint", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit Glint", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // File Menu
        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: "File")
        fileMenuItem.submenu = fileMenu
        addItem(to: fileMenu, title: "Open File or Folder...", key: "o", action: #selector(menuOpenFile))
        addItem(to: fileMenu, title: "Refresh Folder", key: "r", modifiers: [.command, .shift], action: #selector(menuRefresh))
        fileMenu.addItem(.separator())
        addItem(to: fileMenu, title: "Reveal in Finder", key: "r", action: #selector(menuRevealFinder))
        addItem(to: fileMenu, title: "Close Window", key: "w", action: #selector(NSWindow.performClose(_:)), target: nil)

        // Copy Menu
        let copyMenuItem = NSMenuItem()
        mainMenu.addItem(copyMenuItem)
        let copyMenu = NSMenu(title: "Copy")
        copyMenuItem.submenu = copyMenu
        addItem(to: copyMenu, title: "Copy Image / Video Frame", key: "c", action: #selector(menuCopyPrimary))
        addItem(to: copyMenu, title: "Copy File Path", key: "c", modifiers: [.command, .shift], action: #selector(menuCopyPath))
        addItem(to: copyMenu, title: "Copy Filename", key: "c", modifiers: [.command, .option], action: #selector(menuCopyFilename))
        addItem(to: copyMenu, title: "Copy Shell Quoted Path", key: "", action: #selector(menuCopyQuotedPath))
        addItem(to: copyMenu, title: "Copy Markdown Link", key: "", action: #selector(menuCopyMarkdown))
        addItem(to: copyMenu, title: "Copy Base64 Data URI", key: "", action: #selector(menuCopyBase64))

        // View Menu
        let viewMenuItem = NSMenuItem()
        mainMenu.addItem(viewMenuItem)
        let viewMenu = NSMenu(title: "View")
        viewMenuItem.submenu = viewMenu
        addItem(to: viewMenu, title: "Toggle Grid View", key: "", action: #selector(menuToggleGrid))
        addItem(to: viewMenu, title: "Toggle Inspector", key: "", action: #selector(menuToggleInspector))
        addItem(to: viewMenu, title: "Toggle Filmstrip", key: "", action: #selector(menuToggleFilmstrip))
        viewMenu.addItem(.separator())
        addItem(to: viewMenu, title: "Fit to Window", key: "0", action: #selector(menuFitWindow))
        addItem(to: viewMenu, title: "Fit to Width (Long Images)", key: "", action: #selector(menuFitWidth))
        addItem(to: viewMenu, title: "Actual Size (100%)", key: "1", action: #selector(menuActualSize))
        viewMenu.addItem(.separator())
        addItem(to: viewMenu, title: "Cycle Theme", key: "", action: #selector(menuCycleTheme))
        addItem(to: viewMenu, title: "Keyboard Shortcuts", key: "", action: #selector(menuShortcuts))
    }

    private func addItem(
        to menu: NSMenu,
        title: String,
        key: String,
        modifiers: NSEvent.ModifierFlags = .command,
        action: Selector,
        target: AnyObject? = nil
    ) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = key.isEmpty ? [] : modifiers
        item.target = target ?? self
        menu.addItem(item)
    }

    @objc private func menuOpenFile() { store.presentOpenPanel() }
    @objc private func menuRefresh() { store.refreshDirectory() }
    @objc private func menuRevealFinder() { store.revealInFinder() }
    @objc private func menuCopyPrimary() { store.copyPrimaryToClipboard() }
    @objc private func menuCopyPath() { store.copyPath() }
    @objc private func menuCopyFilename() { store.copyFilename() }
    @objc private func menuCopyQuotedPath() { store.copyQuotedPath() }
    @objc private func menuCopyMarkdown() { store.copyMarkdown() }
    @objc private func menuCopyBase64() { store.copyBase64() }
    @objc private func menuToggleGrid() { store.perform(.toggleGrid) }
    @objc private func menuToggleInspector() { store.perform(.toggleInspector) }
    @objc private func menuToggleFilmstrip() { store.perform(.toggleFilmstrip) }
    @objc private func menuFitWindow() { store.perform(.fitWindow) }
    @objc private func menuFitWidth() { store.perform(.fitWidth) }
    @objc private func menuActualSize() { store.perform(.actualSize) }
    @objc private func menuCycleTheme() { store.cycleTheme() }
    @objc private func menuShortcuts() { store.perform(.toggleShortcutsHelp) }

    // MARK: - Snapshot Helper

    private func captureSnapshots(outputDir: URL) async {
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        try? await Task.sleep(for: .milliseconds(900))

        store.isInspectorVisible = true
        store.isFilmstripVisible = true
        store.isHUDVisible = true
        try? await Task.sleep(for: .milliseconds(700))
        saveWindowPNG(to: outputDir.appendingPathComponent("screenshot_image_inspector.png"))

        store.isInspectorVisible = false
        store.viewMode = .grid
        try? await Task.sleep(for: .milliseconds(800))
        saveWindowPNG(to: outputDir.appendingPathComponent("screenshot_grid.png"))

        if let audioIdx = store.items.firstIndex(where: { $0.kind == .audio }) {
            store.select(index: audioIdx, switchToSingle: true)
            store.isHUDVisible = true
            try? await Task.sleep(for: .milliseconds(800))
            saveWindowPNG(to: outputDir.appendingPathComponent("screenshot_audio.png"))
        }
        NSApp.terminate(nil)
    }

    private func saveWindowPNG(to url: URL) {
        guard let view = mainWindow?.contentView else { return }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}

@main
enum GlintMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = GlintAppDelegate()
        app.delegate = delegate
        app.run()
    }
}
