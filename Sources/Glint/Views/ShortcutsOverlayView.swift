import SwiftUI

/// Translucent keyboard shortcuts cheatsheet overlay toggled via `?` and dismissed with `Esc`.
struct ShortcutsOverlayView: View {
    @EnvironmentObject private var store: ViewerStore

    private let sections: [(title: String, items: [(keys: String, action: String)])] = [
        ("Navigation & Back", [
            ("← / →  or  A / D", "Previous / Next item"),
            ("↑ / ↓", "Move row in Grid view"),
            ("Home / End  or  [ / ]", "First / Last item"),
            ("PgUp / PgDn", "Jump ±5 items"),
            ("Enter", "Open selected item from Grid"),
            ("Esc", "Smart Back (Close HUD → Reset Zoom → Grid → Clear Filter)"),
            ("G", "Toggle Contact-Sheet Grid"),
            ("/  or  ⌘F", "Search filename in Grid")
        ]),
        ("Copy & File Actions", [
            ("⌘C", "Copy Image or Video Frame"),
            ("⇧⌘C", "Copy Full POSIX Path"),
            ("⌥⌘C", "Copy Filename"),
            ("⌘R", "Reveal in Finder"),
            ("⌘⌫", "Move to Trash"),
            ("P", "Color Loupe (Click to Copy #HEX)")
        ]),
        ("Zoom, Transform & Playback", [
            ("+ / -  or  ⌘+ / ⌘-", "Zoom In / Zoom Out"),
            ("0 / W / 1 / 2", "Fit Window / Fit Width (Long Image) / 100% / 200%"),
            ("R / ⇧R", "Rotate 90° CW / CCW"),
            ("H / V", "Flip Horizontal / Vertical"),
            ("Space / K", "Play / Pause Video or Audio"),
            (", / .", "Step Video Frame Back / Forward"),
            ("J / L", "Seek -5s / +5s")
        ]),
        ("Themes & Window", [
            ("C", "Cycle Theme (Obsidian / OLED / Daylight / Nordic)"),
            ("⌥1 – ⌥4", "Filter: All / Images / Videos / Audio"),
            ("I / F", "Toggle Inspector / Filmstrip"),
            ("T / S", "Pin Always-on-Top / Slideshow"),
            ("?", "Toggle Shortcuts Cheatsheet")
        ])
    ]

    var body: some View {
        let p = store.palette
        ZStack {
            Color.black.opacity(p.theme.isLight ? 0.28 : 0.52)
                .ignoresSafeArea()
                .onTapGesture { store.isShortcutsHelpVisible = false }

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label("Keyboard Shortcuts", systemImage: "keyboard")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(p.primaryText)
                    Spacer()
                    Text("Esc to close")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(p.mutedText)
                    Button(action: { store.isShortcutsHelpVisible = false }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(p.secondaryText)
                            .frame(width: 24, height: 24)
                            .background(p.surfaceFill, in: Circle())
                    }
                    .buttonStyle(.plain)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 20), GridItem(.flexible(), spacing: 20)], alignment: .leading, spacing: 16) {
                    ForEach(sections, id: \.title) { section in
                        VStack(alignment: .leading, spacing: 7) {
                            Text(section.title.uppercased())
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(p.accent)

                            ForEach(section.items, id: \.keys) { row in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(row.keys)
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(p.primaryText)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(p.surfaceFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    Text(row.action)
                                        .font(.system(size: 11))
                                        .foregroundStyle(p.secondaryText)
                                        .lineLimit(2)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: 740)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(p.borderStroke, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 28, y: 12)
        }
    }
}
