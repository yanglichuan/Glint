import AppKit
import AVFoundation
import GlintCore
import SwiftUI

/// Hardware-accelerated video stage with floating cinema HUD controls and frame capture.
struct VideoStageView: View {
    @EnvironmentObject private var store: ViewerStore
    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var isScrubbing = false
    @State private var timeObserver: Any?
    @State private var observedPlayer: AVPlayer?

    private let rates: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

    var body: some View {
        ZStack(alignment: .bottom) {
            if let player = store.activePlayer {
                PlayerLayerView(player: player)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        store.togglePlayPause()
                        store.pokeHUD()
                    }
                    .onAppear { attachTimeObserver(to: player) }
                    .onChange(of: store.currentItem?.url) { _, _ in
                        if let active = store.activePlayer {
                            attachTimeObserver(to: active)
                        }
                    }
                    .onDisappear { detachTimeObserver() }
            }

            if store.isHUDVisible {
                cinemaControlBar
                    .padding(.horizontal, 24)
                    .padding(.bottom, store.isFilmstripVisible ? 96 : 24)
                    .onHover { store.setHUDHover($0) }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    private var cinemaControlBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(MediaMetadata.formatTime(currentTime))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 48, alignment: .trailing)

                Slider(
                    value: Binding(
                        get: { currentTime },
                        set: { newValue in
                            currentTime = newValue
                            let target = CMTime(seconds: newValue, preferredTimescale: 600)
                            store.activePlayer?.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
                        }
                    ),
                    in: 0...max(duration, 0.1)
                ) { editing in
                    isScrubbing = editing
                }
                .tint(Color(red: 0.22, green: 0.74, blue: 0.97))

                Text(MediaMetadata.formatTime(duration))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 48, alignment: .leading)
            }

            HStack(spacing: 14) {
                Button(action: { store.stepFrame(forward: false) }) {
                    Image(systemName: "backward.frame.fill")
                }
                .buttonStyle(.plain)
                .help("Previous Frame (,)")

                Button(action: { store.togglePlayPause() }) {
                    Image(systemName: store.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Play / Pause (Space)")

                Button(action: { store.stepFrame(forward: true) }) {
                    Image(systemName: "forward.frame.fill")
                }
                .buttonStyle(.plain)
                .help("Next Frame (.)")

                Divider().frame(height: 16).opacity(0.3)

                Menu {
                    ForEach(rates, id: \.self) { rate in
                        Button(String(format: "%.2gx", rate)) {
                            store.setPlaybackRate(rate)
                        }
                    }
                } label: {
                    Text(String(format: "%.2gx", store.playbackRate))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.1), in: Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button(action: { store.isLooping.toggle() }) {
                    Image(systemName: "repeat")
                        .foregroundStyle(store.isLooping ? Color(red: 0.22, green: 0.74, blue: 0.97) : .white.opacity(0.65))
                }
                .buttonStyle(.plain)
                .help("Loop Video")

                Spacer()

                Button(action: { store.copyCurrentVideoFrame() }) {
                    Label("Copy Frame", systemImage: "camera.viewfinder")
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Copy Current Frame to Clipboard (⌘C)")

                Button(action: { store.toggleMute() }) {
                    Image(systemName: store.isMuted || store.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                }
                .buttonStyle(.plain)

                Slider(
                    value: Binding(
                        get: { Double(store.isMuted ? 0 : store.volume) },
                        set: { store.setVolume(Float($0)) }
                    ),
                    in: 0...1
                )
                .frame(width: 72)
                .tint(.white.opacity(0.85))
            }
            .foregroundStyle(.white)
            .font(.system(size: 13))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 680)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.white.opacity(0.15), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
    }

    private func attachTimeObserver(to player: AVPlayer) {
        detachTimeObserver()
        let interval = CMTime(seconds: 0.08, preferredTimescale: 600)
        observedPlayer = player
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            Task { @MainActor in
                guard !isScrubbing else { return }
                let secs = CMTimeGetSeconds(time)
                if secs.isFinite { currentTime = secs }
                if let dur = player.currentItem?.duration {
                    let d = CMTimeGetSeconds(dur)
                    if d.isFinite, d > 0 { duration = d }
                }
            }
        }
    }

    private func detachTimeObserver() {
        if let observer = timeObserver {
            observedPlayer?.removeTimeObserver(observer)
            timeObserver = nil
            observedPlayer = nil
        }
    }
}

private struct PlayerLayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> PlayerHostNSView {
        let view = PlayerHostNSView()
        view.playerLayer.player = player
        return view
    }

    func updateNSView(_ nsView: PlayerHostNSView, context: Context) {
        if nsView.playerLayer.player !== player {
            nsView.playerLayer.player = player
        }
    }
}

private final class PlayerHostNSView: NSView {
    let playerLayer = AVPlayerLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        playerLayer.videoGravity = .resizeAspect
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }
}
