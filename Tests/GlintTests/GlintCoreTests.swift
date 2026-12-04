import CoreGraphics
import Foundation
@testable import GlintCore
import XCTest

final class GlintCoreTests: XCTestCase {
    // MARK: - MediaKind

    func testMediaKindClassification() {
        XCTAssertEqual(MediaKind.classify(url: URL(fileURLWithPath: "/tmp/photo.HEIC")), .image)
        XCTAssertEqual(MediaKind.classify(url: URL(fileURLWithPath: "/tmp/anim.webp")), .image)
        XCTAssertEqual(MediaKind.classify(url: URL(fileURLWithPath: "/tmp/clip.MP4")), .video)
        XCTAssertEqual(MediaKind.classify(url: URL(fileURLWithPath: "/tmp/movie.mov")), .video)
        XCTAssertEqual(MediaKind.classify(url: URL(fileURLWithPath: "/tmp/song.flac")), .audio)
        XCTAssertEqual(MediaKind.classify(url: URL(fileURLWithPath: "/tmp/track.mp3")), .audio)
        XCTAssertNil(MediaKind.classify(url: URL(fileURLWithPath: "/tmp/readme.md")))
        XCTAssertNil(MediaKind.classify(url: URL(fileURLWithPath: "/tmp/archive.zip")))
    }

    // MARK: - ViewerTransform

    func testViewerTransformZoomClampingAndReset() {
        var transform = ViewerTransform()
        XCTAssertTrue(transform.isFitToWindow)
        XCTAssertFalse(transform.shouldShowPixelGrid)

        transform.zoom(by: 10.0, currentEffectiveScale: 1.0)
        XCTAssertFalse(transform.isFitToWindow)
        XCTAssertEqual(transform.scale, 10.0, accuracy: 0.001)
        XCTAssertTrue(transform.shouldShowPixelGrid)

        transform.zoom(by: 10.0, currentEffectiveScale: 1.0)
        XCTAssertEqual(transform.scale, ViewerTransform.maxScale, accuracy: 0.001)

        transform.zoom(by: 0.0001, currentEffectiveScale: 1.0)
        XCTAssertEqual(transform.scale, ViewerTransform.minScale, accuracy: 0.001)

        transform.setActualSize()
        XCTAssertFalse(transform.isFitToWindow)
        XCTAssertEqual(transform.scale, 1.0, accuracy: 0.001)

        transform.fitToWindow()
        XCTAssertTrue(transform.isFitToWindow)
        XCTAssertEqual(transform.offset, .zero)
    }

    func testViewerTransformRotationAndFlip() {
        var transform = ViewerTransform()
        transform.rotateClockwise()
        XCTAssertEqual(transform.rotationDegrees, 90)
        XCTAssertTrue(transform.isQuarterTurn)

        transform.rotateCounterClockwise()
        transform.rotateCounterClockwise()
        XCTAssertEqual(transform.rotationDegrees, 270)
        XCTAssertTrue(transform.isQuarterTurn)

        transform.toggleFlipHorizontal()
        transform.toggleFlipVertical()
        XCTAssertTrue(transform.isFlippedHorizontal)
        XCTAssertTrue(transform.isFlippedVertical)

        transform.reset()
        XCTAssertEqual(transform, ViewerTransform())
    }

    // MARK: - DirectoryScanner

    func testDirectoryScannerFilteringAndNaturalSorting() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("glint-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let filenames = ["img10.png", "img2.png", "clip.mp4", "song.mp3", "notes.txt", ".hidden.png"]
        for name in filenames {
            let fileURL = tempDir.appendingPathComponent(name)
            try Data(repeating: 0x42, count: name.count * 100).write(to: fileURL)
        }

        let scanner = DirectoryScanner()
        let scanned = try scanner.scan(directoryURL: tempDir, includeHidden: false)
        XCTAssertEqual(scanned.count, 4)

        let sortedByName = scanner.apply(query: MediaQuery(filter: .all, sortKey: .name, sortDirection: .ascending), to: scanned)
        XCTAssertEqual(sortedByName.map(\.name), ["clip.mp4", "img2.png", "img10.png", "song.mp3"])

        let onlyImages = scanner.apply(query: MediaQuery(filter: .image), to: scanned)
        XCTAssertEqual(onlyImages.map(\.name), ["img2.png", "img10.png"])

        let searched = scanner.apply(query: MediaQuery(searchText: "mp3"), to: scanned)
        XCTAssertEqual(searched.map(\.name), ["song.mp3"])

        let withHidden = try scanner.scan(directoryURL: tempDir, includeHidden: true)
        XCTAssertEqual(withHidden.count, 5)
    }

    // MARK: - ClipboardService Formatting

    func testClipboardFormattingHelpers() {
        XCTAssertEqual(
            ClipboardService.shellQuotedPath("/Users/ko/My Photos/it's great.png"),
            "'/Users/ko/My Photos/it'\\''s great.png'"
        )

        let imageItem = MediaItem(url: URL(fileURLWithPath: "/tmp/my [shot].png"), kind: .image)
        XCTAssertEqual(
            ClipboardService.markdownSnippet(for: imageItem),
            "![my \\[shot\\].png](/tmp/my%20[shot].png)"
        )

        let videoItem = MediaItem(url: URL(fileURLWithPath: "/tmp/demo clip.mp4"), kind: .video)
        XCTAssertEqual(
            ClipboardService.markdownSnippet(for: videoItem),
            "[demo clip.mp4](/tmp/demo%20clip.mp4)"
        )

        let dataURI = ClipboardService.base64DataURI(for: Data("abc".utf8), fileExtension: "png")
        XCTAssertEqual(dataURI, "data:image/png;base64,YWJj")
    }

    // MARK: - MediaMetadata Formatting

    func testMediaMetadataFormatting() {
        XCTAssertEqual(MediaMetadata.formatTime(0), "00:00")
        XCTAssertEqual(MediaMetadata.formatTime(65), "01:05")
        XCTAssertEqual(MediaMetadata.formatTime(3661), "1:01:01")

        let meta = MediaMetadata(pixelWidth: 3840, pixelHeight: 2160)
        XCTAssertEqual(meta.resolutionText, "3840 × 2160")
        XCTAssertEqual(meta.megapixelsText, "8.3 MP")
    }

    // MARK: - AppTheme

    func testAppThemeCyclingAndMode() {
        XCTAssertEqual(AppTheme.obsidian.next, .oledBlack)
        XCTAssertEqual(AppTheme.oledBlack.next, .daylight)
        XCTAssertEqual(AppTheme.daylight.next, .nordic)
        XCTAssertEqual(AppTheme.nordic.next, .obsidian)
        XCTAssertTrue(AppTheme.daylight.isLight)
        XCTAssertFalse(AppTheme.obsidian.isLight)
        XCTAssertFalse(AppTheme.oledBlack.isLight)
        XCTAssertFalse(AppTheme.nordic.isLight)
    }

    // MARK: - Long Image Auto-Detection & KeyActionRouter

    func testLongVerticalImageDefaultsToFitWidth() {
        let longScreenshot = CGSize(width: 610, height: 78189)
        XCTAssertTrue(ViewerTransform.isLongVerticalImage(pixelSize: longScreenshot))
        XCTAssertEqual(ViewerTransform.initial(for: longScreenshot).fitMode, .fitWidth)

        let normalPhoto = CGSize(width: 1920, height: 1080)
        XCTAssertFalse(ViewerTransform.isLongVerticalImage(pixelSize: normalPhoto))
        XCTAssertEqual(ViewerTransform.initial(for: normalPhoto).fitMode, .fitWindow)
    }

    func testKeyActionRouterArrowKeysAndSmartContext() {
        let singleFit = KeyRoutingContext(isGridMode: false, isPlayableMedia: false, isScrollableImage: false)
        let singleLong = KeyRoutingContext(isGridMode: false, isPlayableMedia: false, isScrollableImage: true)
        let gridCtx = KeyRoutingContext(isGridMode: true, isPlayableMedia: false, isScrollableImage: false)

        // Left / Right arrows always navigate prev / next
        XCTAssertEqual(
            KeyActionRouter.route(keyCode: KeyActionRouter.keyLeftArrow, charactersIgnoringModifiers: "", rawCharacters: "", modifiers: [], context: singleFit),
            .previousItem
        )
        XCTAssertEqual(
            KeyActionRouter.route(keyCode: KeyActionRouter.keyRightArrow, charactersIgnoringModifiers: "", rawCharacters: "", modifiers: [], context: singleLong),
            .nextItem
        )

        // Up / Down scroll on long images, move rows in grid
        XCTAssertEqual(
            KeyActionRouter.route(keyCode: KeyActionRouter.keyDownArrow, charactersIgnoringModifiers: "", rawCharacters: "", modifiers: [], context: singleLong),
            .scrollDown
        )
        XCTAssertEqual(
            KeyActionRouter.route(keyCode: KeyActionRouter.keyUpArrow, charactersIgnoringModifiers: "", rawCharacters: "", modifiers: [], context: gridCtx),
            .gridRowUp
        )

        // Escape, Enter, W, C, ?
        XCTAssertEqual(
            KeyActionRouter.route(keyCode: KeyActionRouter.keyEscape, charactersIgnoringModifiers: "", rawCharacters: "", modifiers: [], context: singleFit),
            .smartEscape
        )
        XCTAssertEqual(
            KeyActionRouter.route(keyCode: KeyActionRouter.keyReturn, charactersIgnoringModifiers: "\r", rawCharacters: "\r", modifiers: [], context: gridCtx),
            .openSelectedFromGrid
        )
        XCTAssertEqual(
            KeyActionRouter.route(keyCode: 13, charactersIgnoringModifiers: "w", rawCharacters: "w", modifiers: [], context: singleFit),
            .fitWidth
        )
        XCTAssertEqual(
            KeyActionRouter.route(keyCode: 8, charactersIgnoringModifiers: "c", rawCharacters: "c", modifiers: [], context: singleFit),
            .cycleTheme
        )
        XCTAssertEqual(
            KeyActionRouter.route(keyCode: 44, charactersIgnoringModifiers: "/", rawCharacters: "?", modifiers: .shift, context: singleFit),
            .toggleShortcutsHelp
        )
    }
}
