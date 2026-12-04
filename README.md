<div align="center">

<img src="assets/icon.png" width="128" height="128" alt="Glint App Icon" />

# Glint

**Ultra-fast, featherweight native macOS multimedia viewer for Images, Videos, and Audio.**

极速、轻量、丝滑的 macOS 原生多媒体看图与媒体浏览软件。

![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-0F111A?style=flat-square&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white)
![Binary Size](https://img.shields.io/badge/Binary-852%20KB-38BDF8?style=flat-square)
![Bundle Size](https://img.shields.io/badge/App%20Bundle-2.4%20MB-818CF8?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-22C55E?style=flat-square)

</div>

---

## Why Glint?

- **Tiny Footprint**: Pure native Swift + AppKit / SwiftUI / ImageIO / AVFoundation with **zero third-party dependencies**. Stripped release binary is **852 KB**, and the complete `Glint.app` bundle (including full Retina `.icns` icon) is only **2.4 MB** — ~100× smaller than Electron-based viewers.
- **Instant & Silky Smooth**:
  - Off-main-thread `CGImageSource` decoding with `kCGImageSourceShouldCacheImmediately` for zero-jitter GPU upload.
  - Predictive neighbor prefetching (`N-2 .. N+3`) backed by a thread-safe `MediaCache` actor with automatic macOS memory-pressure eviction.
  - Native 120Hz trackpad pinch-to-zoom, scroll pan/zoom, double-click Fit ↔ 100%, animated GIF/WebP/APNG playback, and automatic Pixel Grid at ≥800% zoom.
- **Current Directory Multimedia Hub**: Open any single file or folder and immediately browse **Images, Videos, and Audio** together — with natural Finder sorting, live filtering (`All / Images / Videos / Audio`), filename search, bottom Filmstrip, and Contact-Sheet Grid view (`G`).
- **One-Keystroke Copy & Clipboard Workflows**:
  - Copy Image or exact **Video Frame** (`⌘C`) as PNG + TIFF + File URL.
  - Copy POSIX File Path (`⇧⌘C`), Filename (`⌥⌘C`), Shell-Quoted Path, Finder File Reference, Markdown Link, or Base64 Data URI.
  - Interactive **Color Loupe (`P`)** to inspect pixel RGB and click-to-copy `#RRGGBB`.

---

## Screenshots

### Image Stage + Inspector, Quick Copy & RGB Histogram
![Glint Image Viewer & Inspector](assets/screenshot_image_inspector.png)

### Contact-Sheet Grid View (Images, Videos & Audio in Current Directory)
![Glint Contact-Sheet Grid](assets/screenshot_grid.png)

### Audio Studio Mode (Ambient Glow & Live Spectrum Visualizer)
![Glint Audio Studio](assets/screenshot_audio.png)

---

## Supported Formats

| Category | Extensions |
| :--- | :--- |
| **Images** | `PNG`, `JPG`, `JPEG`, `HEIC`, `HEIF`, `WEBP`, `GIF` (animated), `APNG`, `TIFF`, `BMP`, `AVIF`, `JXL`, `SVG`, `ICO`, `ICNS`, `PSD`, `RAW` (`DNG`, `CR2`, `CR3`, `NEF`, `ARW`, `ORF`, `RW2`) |
| **Videos** | `MP4`, `MOV`, `M4V`, `MKV`, `WEBM`, `AVI`, `TS`, `MTS`, `M2TS`, `3GP`, `OGV` |
| **Audio** | `MP3`, `M4A`, `FLAC`, `WAV`, `AAC`, `AIFF`, `OGG`, `OPUS`, `ALAC`, `CAF` |

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘O` | Open file or folder (or drag & drop anywhere) |
| `←` / `→` or `A` / `D` | Previous / Next media item in current directory |
| `↑` / `↓` | Move rows in Grid view (or Prev/Next in Single view) |
| `Home` / `End` or `[` / `]` | Jump to First / Last item |
| `PgUp` / `PgDn` | Jump ±5 items |
| `Enter` | Open selected item from Grid into Single view |
| `Esc` | **Smart Back**: Close Cheatsheet/Loupe/Inspector → Reset Zoom → Return to Grid → Clear Filter |
| `G` | Toggle Contact-Sheet Grid view |
| `/` or `⌘F` | Jump to Grid & focus filename search |
| `⌥1` – `⌥4` | Quick filter: All / Images / Videos / Audio |
| `C` | Cycle Theme (**Obsidian** / **OLED Black** / **Daylight** / **Nordic**) |
| `?` | Toggle Keyboard Shortcuts Cheatsheet overlay |
| `F` | Toggle bottom Filmstrip |
| `I` | Toggle Inspector drawer (EXIF, RGB Histogram, Codec specs, Quick Copy) |
| `⌘C` | Copy Image (or current Video Frame) to Clipboard |
| `⇧⌘C` | Copy full POSIX file path |
| `⌥⌘C` | Copy filename |
| `⌘R` | Reveal current file in Finder |
| `⌘⌫` | Move current file to Trash |
| `P` | Toggle Color Loupe (hover RGB, click to copy `#HEX`) |
| `R` / `⇧R` | Rotate 90° CW / CCW |
| `H` / `V` | Flip Horizontal / Vertical |
| `+` / `-` | Zoom In / Zoom Out |
| `0` / `1` / `2` / `Double-Click` | Fit to Window / 100% / 200% |
| `Space` / `K` | Play / Pause video or audio (or toggle Grid on images) |
| `,` / `.` | Step backward / forward 1 video frame |
| `J` / `L` | Seek -5s / +5s |
| `M` | Mute / Unmute |
| `T` | Pin window Always-on-Top |
| `S` | Start / Stop 3s Slideshow |
| `⌘Enter` | Toggle Fullscreen |

---

## Build & Install

Requires **macOS 14.0+** and **Xcode / Swift 6.0+**.

```bash
# 1. Clone the repository
git clone https://github.com/yanglichuan/Glint.git
cd Glint

# 2. Run unit tests
swift test

# 3. Build optimized, stripped Glint.app (~2.4 MB)
bash scripts/bundle.sh

# 4. Install to /Applications (optional)
cp -R dist/Glint.app /Applications/

# 5. Launch from Terminal with a file or folder
open -a /Applications/Glint.app ~/Pictures
```

---

## Architecture

```text
Glint/
├── Package.swift
├── Sources/
│   ├── GlintCore/                 # Platform-clean, unit-tested core library
│   │   ├── Models/                # MediaKind, MediaItem, MediaFilter, MediaMetadata, ViewerTransform
│   │   └── Services/              # DirectoryScanner, ImageDecoder, MediaCache, ClipboardService,
│   │                              # AVMetadataLoader, VideoFrameExporter
│   └── Glint/                     # Native macOS AppKit + SwiftUI application
│       ├── App/                   # GlintApp, Finder Open-With & CLI routing
│       ├── State/                 # ViewerStore (@MainActor state coordinator)
│       └── Views/                 # ImageStageView, VideoStageView, AudioStageView,
│                                  # ContactSheetGridView, FilmstripView, InspectorPanelView
├── Tests/GlintTests/              # XCTest suite for core models & services
├── Resources/AppIcon.icns         # macOS squircle Retina app icon
├── assets/                        # Icon preview & real application screenshots
└── scripts/
    ├── bundle.sh                  # Release build, strip, Info.plist, ad-hoc codesign
    └── make_icon.py               # macOS HIG squircle iconset & .icns generator
```

---

## License

MIT License — see [LICENSE](LICENSE) for details.
