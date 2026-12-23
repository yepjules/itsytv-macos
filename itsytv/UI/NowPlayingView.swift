import SwiftUI
import ItsytvCore

struct NowPlayingBar: View {
    @Environment(AppleTVManager.self) private var manager
    @AppStorage("showArtwork") private var showArtwork = true
    var isVisible: Bool = true
    @State private var artworkImage: NSImage?

    var body: some View {
        let mrp = manager.mrpManager
        let np = mrp.nowPlaying
        let hasContent = np != nil

        VStack(spacing: 6) {
            // Artwork – full width, square (can be turned off in the … menu)
            if !showArtwork {
                EmptyView()
            } else if let image = artworkImage {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 160)
                    .overlay {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipped()
                    .cornerRadius(6)
            } else {
                RoundedRectangle(cornerRadius: 6)
                    .fill(.quaternary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 160)
            }

            // Title + artist
            VStack(spacing: 2) {
                Text(np?.title ?? " ")
                    .font(.subheadline.bold())
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(np.flatMap { [$0.artist, $0.album].compactMap { $0 }.joined(separator: " — ") } ?? " ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .opacity(hasContent ? 1 : 0)

            // Controls — use HID button presses (not MRP commands) for play/pause
            // because apps like YouTube ignore MRP SendCommandMessage.
            HStack(spacing: 28) {
                Button {
                    mrp.sendCommand(.previousTrack)
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 18))
                }
                .buttonStyle(.plain)
                .disabled(!hasContent || !mrp.supportedCommands.contains(.previousTrack))

                Button {
                    manager.pressButton(.playPause)
                } label: {
                    Image(systemName: np?.isPlaying == true ? "pause.fill" : "play.fill")
                        .font(.system(size: 22))
                }
                .buttonStyle(.plain)
                .disabled(!hasContent)

                Button {
                    mrp.sendCommand(.nextTrack)
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 18))
                }
                .buttonStyle(.plain)
                .disabled(!hasContent || !mrp.supportedCommands.contains(.nextTrack))
            }
            .foregroundStyle(.secondary)

            // Progress bar
            NowPlayingProgress(
                nowPlaying: np,
                duration: np?.duration ?? 0,
                isVisible: isVisible,
                onSeek: { position in mrp.seekToPosition(position) }
            )
            .opacity(hasContent && (np?.duration ?? 0) > 0 ? 1 : 0.3)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .onAppear {
            artworkImage = np?.artworkData.flatMap(NSImage.init(data:))
        }
        .onChange(of: np?.artworkData) { _, data in
            artworkImage = data.flatMap(NSImage.init(data:))
        }
    }
}

struct NowPlayingProgress: View {
    let nowPlaying: NowPlayingState?
    let duration: TimeInterval
    var isVisible: Bool = true
    var onSeek: ((Double) -> Void)?

    @AppStorage("showRemainingTime") private var showRemainingTime = false
    @State private var currentTime: TimeInterval = 0
    @State private var isSeeking = false
    @State private var seekTime: TimeInterval = 0
    /// After seeking, hold the seeked position until the server catches up or the timeout expires.
    @State private var pendingSeekTarget: TimeInterval?
    @State private var pendingSeekStartedAt: Date?

    private var shouldTick: Bool {
        isVisible && (nowPlaying?.isPlaying == true || pendingSeekTarget != nil)
    }

    private var displayTime: TimeInterval {
        if isSeeking { return seekTime }
        if let target = pendingSeekTarget { return target }
        return currentTime
    }

    private var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1, displayTime / duration)
    }

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(.quaternary)
                        .frame(height: 3)

                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(.secondary)
                        .frame(width: max(0, geo.size.width * progress), height: 3)
                }
                .frame(height: 12)
                .contentShape(Rectangle())
                .background(WindowDragBlocker())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard duration > 0, geo.size.width > 0 else { return }
                            isSeeking = true
                            let fraction = max(0, min(1, value.location.x / geo.size.width))
                            seekTime = fraction * duration
                        }
                        .onEnded { value in
                            guard duration > 0, geo.size.width > 0 else { return }
                            let fraction = max(0, min(1, value.location.x / geo.size.width))
                            let position = fraction * duration
                            onSeek?(position)
                            currentTime = position
                            pendingSeekTarget = position
                            pendingSeekStartedAt = Date()
                            isSeeking = false
                        }
                )
            }
            .frame(height: 12)

            HStack {
                Text(formatTime(displayTime))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.tertiary)
                Spacer()
                Text(showRemainingTime ? "-\(formatTime(duration - displayTime))" : formatTime(duration))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .onTapGesture { showRemainingTime.toggle() }
            }
        }
        .onAppear { currentTime = nowPlaying?.currentPosition ?? 0 }
        .onChange(of: nowPlaying?.title) { _, _ in
            pendingSeekTarget = nil
            pendingSeekStartedAt = nil
            currentTime = nowPlaying?.currentPosition ?? 0
        }
        .onChange(of: nowPlaying?.isPlaying) { _, _ in
            syncTime()
        }
        .onChange(of: nowPlaying?.elapsedTime) { _, _ in
            syncTime()
        }
        .onChange(of: nowPlaying?.timestamp) { _, _ in
            syncTime()
        }
        .onChange(of: isVisible) { _, visible in
            if visible { syncTime() }
        }
        .task(id: shouldTick) {
            guard shouldTick else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                syncTime()
            }
        }
    }

    private func syncTime() {
        guard !isSeeking else { return }
        let serverTime = nowPlaying?.currentPosition ?? 0
        if let target = pendingSeekTarget {
            let timedOut = pendingSeekStartedAt.map { Date().timeIntervalSince($0) >= 5 } ?? true
            if abs(serverTime - target) < 3 || timedOut {
                pendingSeekTarget = nil
                pendingSeekStartedAt = nil
                currentTime = serverTime
            }
        } else {
            currentTime = serverTime
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }
}
