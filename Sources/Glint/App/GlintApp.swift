import AppKit
import GlintCore
import SwiftUI

/// Handles Finder "Open With", Dock drop, and command-line launch arguments.
@MainActor
final class GlintAppDelegate: NSObject, NSApplicationDelegate {
    weak var store: ViewerStore?
    private var pendingURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        configureMainWindow()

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
            let url = URL(fileURLWithPath: firstArg).standardizedFileURL
            openOrQueue([url])
        }
    }

    private var snapshotOutputDir: URL?

    func application(_ application: NSApplication, open urls: [URL]) {
        openOrQueue(urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func bind(store: ViewerStore) {
        self.store = store
        if !pendingURLs.isEmpty {
            let queued = pendingURLs
            pendingURLs.removeAll()
            store.open(urls: queued)
        }
        if let outDir = snapshotOutputDir {
            snapshotOutputDir = nil
            Task { @MainActor in
                await captureSnapshots(store: store, outputDir: outDir)
            }
        }
    }

    private func captureSnapshots(store: ViewerStore, outputDir: URL) async {
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        try? await Task.sleep(for: .milliseconds(900))

        // 1. Image viewer with Inspector & RGB Histogram
        store.isInspectorVisible = true
        store.isFilmstripVisible = true
        store.isHUDVisible = true
        try? await Task.sleep(for: .milliseconds(700))
        saveWindowPNG(to: outputDir.appendingPathComponent("screenshot_image_inspector.png"))

        // 2. Contact-Sheet Grid view
        store.isInspectorVisible = false
        store.viewMode = .grid
        try? await Task.sleep(for: .milliseconds(800))
        saveWindowPNG(to: outputDir.appendingPathComponent("screenshot_grid.png"))

        // 3. Audio Studio view (if an audio file is present)
        if let audioIdx = store.items.firstIndex(where: { $0.kind == .audio }) {
            store.select(index: audioIdx, switchToSingle: true)
            store.isHUDVisible = true
            try? await Task.sleep(for: .milliseconds(800))
            saveWindowPNG(to: outputDir.appendingPathComponent("screenshot_audio.png"))
        }

        NSApp.terminate(nil)
    }

    private func saveWindowPNG(to url: URL) {
        guard let window = NSApp.windows.first, let view = window.contentView else { return }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }

    private func openOrQueue(_ urls: [URL]) {
        if let store {
            store.open(urls: urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }

    private func configureMainWindow() {
        DispatchQueue.main.async {
            for window in NSApp.windows {
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.styleMask.insert(.fullSizeContentView)
                window.isMovableByWindowBackground = true
                window.backgroundColor = NSColor(red: 0.055, green: 0.062, blue: 0.095, alpha: 1.0)
            }
        }
    }
}

@main
struct GlintApp: App {
    @NSApplicationDelegateAdaptor(GlintAppDelegate.self) private var appDelegate
    @StateObject private var store = ViewerStore()

    var body: some Scene {
        WindowGroup {
            MainWindowView()
                .environmentObject(store)
                .preferredColorScheme(store.palette.colorScheme)
                .onAppear {
                    appDelegate.bind(store: store)
                    store.applyThemeToWindows()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 740)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open File or Folder...") { store.presentOpenPanel() }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Refresh Current Folder") { store.refreshDirectory() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
            }

            CommandMenu("Copy") {
                Button("Copy Image / Video Frame") { store.copyPrimaryToClipboard() }
                    .keyboardShortcut("c", modifiers: .command)
                Button("Copy File Path") { store.copyPath() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                Button("Copy Filename") { store.copyFilename() }
                    .keyboardShortcut("c", modifiers: [.command, .option])
                Button("Copy Shell Quoted Path") { store.copyQuotedPath() }
                Button("Copy File Reference") { store.copyFileReference() }
                Button("Copy Markdown Link") { store.copyMarkdown() }
                Button("Copy Base64 Data URI") { store.copyBase64() }
                Divider()
                Button("Reveal in Finder") { store.revealInFinder() }
                    .keyboardShortcut("r", modifiers: .command)
            }

            CommandMenu("View") {
                Button("Toggle Grid View") {
                    store.viewMode = store.viewMode == .grid ? .single : .grid
                }
                Button("Toggle Filmstrip") { store.isFilmstripVisible.toggle() }
                Button("Toggle Inspector") { store.isInspectorVisible.toggle() }
                Divider()
                Button("Fit to Window") { store.transform.fitToWindow() }
                    .keyboardShortcut("0", modifiers: .command)
                Button("Actual Size (100%)") { store.transform.setActualSize() }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Rotate Clockwise") { store.transform.rotateClockwise() }
                Button("Flip Horizontal") { store.transform.toggleFlipHorizontal() }
                Button("Flip Vertical") { store.transform.toggleFlipVertical() }
                Divider()
                Menu("Theme") {
                    ForEach(AppTheme.allCases) { theme in
                        Button {
                            store.setTheme(theme)
                        } label: {
                            HStack {
                                Text(theme.displayName)
                                if store.theme == theme {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
                Button("Cycle Theme") { store.cycleTheme() }
                Divider()
                Button("Pin Window on Top") { store.toggleAlwaysOnTop() }
                Button("Slideshow") { store.toggleSlideshow() }
                Button("Keyboard Shortcuts") { store.isShortcutsHelpVisible.toggle() }
            }
        }
    }
}
