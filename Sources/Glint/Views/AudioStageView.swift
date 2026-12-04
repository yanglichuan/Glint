import AVFoundation
import GlintCore
import SwiftUI

/// Ambient Audio Studio stage with artwork glow, animated spectrum bars, and precision controls.
struct AudioStageView: View {
    @EnvironmentObject private var store: ViewerStore
    @State private var artworkInfo: AudioArtworkInfo?
    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var isScrubbing = false
    @State private var timeObserver: Any?
    @State private var observedPlayer: AVPlayer?

    private var accentColor: Color {
        guard let rgb = artworkInfo?.accentRGB else {
            return Color(red: 0.22, green: 0.74, blue: 0.97)
        }
        return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    var body: some View {
        ZStack {
            ambientBackdrop

            VStack(spacing: 24) {
                artworkDisc
                trackInfoHeader
                spectrumVisualizer
                playbackConsole
            }
            .padding(.horizontal, 32)
            .padding(.bottom, store.isFilmstripVisible ? 64 : 12)
            .frame(maxWidth: 560)
        }
        .task(id: store.currentItem?.url) {
            guard let item = store.currentItem else { return }
            artworkInfo = await AVMetadataLoader.loadAudioArtwork(for: item.url)
            if let player = store.activePlayer {
                attachTimeObserver(to: player)
            }
        }
        .onDisappear { detachTimeObserver() }
    }

    private var ambientBackdrop: some View {
        ZStack {
            RadialGradient(
                colors: [accentColor.opacity(0.32), Color(red: 0.05, green: 0.06, blue: 0.10)],
                center: .center,
                startRadius: 20,
                endRadius: 460
            )
            .ignoresSafeArea()

            if let art = artworkInfo?.artwork {
                Image(decorative: art, scale: 1.0)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 75)
                    .opacity(0.28)
                    .ignoresSafeArea()
            }
        }
    }

    private var artworkDisc: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
                .frame(width: 230, height: 230)
                .shadow(color: accentColor.opacity(0.38), radius: 32, y: 12)

            if let art = artworkInfo?.artwork {
                Image(decorative: art, scale: 1.0)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 230, height: 230)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [accentColor.opacity(0.55), Color.indigo.opacity(0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 148, height: 148)
                    Image(systemName: "waveform")
                        .font(.system(size: 56, weight: .light))
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(.white.opacity(0.22), lineWidth: 1)
        )
        .scaleEffect(store.isPlaying ? 1.0 : 0.94)
        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: store.isPlaying)
    }

    private var trackInfoHeader: some View {
        VStack(spacing: 6) {
            Text(store.currentMetadata?.title ?? store.currentItem?.name ?? "Audio Track")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)

            HStack(spacing: 8) {
                if let artist = store.currentMetadata?.artist {
                    Text(artist)
                        .foregroundStyle(.white.opacity(0.75))
                }
                if let album = store.currentMetadata?.album {
                    Text("•").foregroundStyle(.white.opacity(0.35))
                    Text(album)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .font(.system(size: 13))
            .lineLimit(1)

            HStack(spacing: 8) {
                if let codec = store.currentMetadata?.codecName {
                    specBadge(codec)
                }
                if let sr = store.currentMetadata?.sampleRateHz {
                    specBadge(String(format: "%.1f kHz", Double(sr) / 1000.0))
                }
                if let bitrate = store.currentMetadata?.bitrateKbps {
                    specBadge("\(bitrate) kbps")
                }
                if let item = store.currentItem {
                    specBadge(item.formattedFileSize)
                }
            }
            .padding(.top, 2)
        }
    }

    private func specBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.white.opacity(0.1), in: Capsule())
    }

    private var spectrumVisualizer: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !store.isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 4) {
                ForEach(0..<32, id: \.self) { idx in
                    let wave = abs(sin(t * 4.2 + Double(idx) * 0.48) * cos(t * 2.1 + Double(idx) * 0.27))
                    let barHeight: CGFloat = store.isPlaying ? max(5, CGFloat(wave) * 34 + 6) : 5
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [accentColor, .white.opacity(0.85)],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .frame(width: 4, height: barHeight)
                }
            }
            .frame(height: 40)
        }
    }

    private var playbackConsole: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Text(MediaMetadata.formatTime(currentTime))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 46, alignment: .trailing)

                Slider(
                    value: Binding(
                        get: { currentTime },
                        set: { value in
                            currentTime = value
                            store.activePlayer?.seek(
                                to: CMTime(seconds: value, preferredTimescale: 600),
                                toleranceBefore: .zero,
                                toleranceAfter: .zero
                            )
                        }
                    ),
                    in: 0...max(duration, 0.1)
                ) { editing in
                    isScrubbing = editing
                }
                .tint(accentColor)

                Text(MediaMetadata.formatTime(duration))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 46, alignment: .leading)
            }

            HStack(spacing: 22) {
                Button(action: { store.isLooping.toggle() }) {
                    Image(systemName: "repeat")
                        .foregroundStyle(store.isLooping ? accentColor : .white.opacity(0.6))
                }
                .buttonStyle(.plain)

                Button(action: { store.selectPrevious() }) {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 16))
                }
                .buttonStyle(.plain)

                Button(action: { store.togglePlayPause() }) {
                    Image(systemName: store.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 46, height: 46)
                        .background(accentColor, in: Circle())
                        .foregroundStyle(.black.opacity(0.9))
                }
                .buttonStyle(.plain)

                Button(action: { store.selectNext() }) {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 16))
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    Button(action: { store.toggleMute() }) {
                        Image(systemName: store.isMuted || store.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    Slider(
                        value: Binding(
                            get: { Double(store.isMuted ? 0 : store.volume) },
                            set: { store.setVolume(Float($0)) }
                        ),
                        in: 0...1
                    )
                    .frame(width: 70)
                    .tint(.white.opacity(0.85))
                }
            }
            .foregroundStyle(.white)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.white.opacity(0.14), lineWidth: 0.75)
        )
    }

    private func attachTimeObserver(to player: AVPlayer) {
        detachTimeObserver()
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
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
