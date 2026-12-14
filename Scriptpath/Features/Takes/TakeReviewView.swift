import AVKit
import ScriptCore
import SwiftUI

struct TakeReviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let scriptID: UUID
    let takeID: UUID
    @State private var player: AVPlayer?
    @State private var videoURL: URL?
    @State private var poster: UIImage?
    @State private var frames: [UIImage] = []
    @State private var timings: [TimedWord] = []
    @State private var segments: [ClipRange] = []
    @State private var selected = 0
    @State private var gapObserver: Any?
    @State private var currentTime: TimeInterval = 0
    @State private var isPlaying = false
    @State private var pendingSeek: TimeInterval?
    @State private var isSeeking = false
    @State private var saving = false
    @State private var pendingDelete: Take?
    @State private var errorMessage: String?

    private var take: Take? { model.script(scriptID)?.takes.first { $0.id == takeID } }

    var body: some View {
        NavigationStack {
            Group {
                if let take {
                    content(take)
                } else {
                    ContentUnavailableView("Take Deleted", systemImage: "video.slash")
                }
            }
            .navigationTitle("Take")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                if let take { actions(take) }
            }
            .errorAlert("Couldn't Save", message: $errorMessage)
        }
        .task { await load() }
        .task(id: isPlaying) { await followPlayback() }
        .onDisappear { player?.pause() }
    }

    private func content(_ take: Take) -> some View {
        VStack(spacing: 12) {
            preview
                .aspectRatio(poster.map { $0.size.width / $0.size.height } ?? 9 / 16, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 16))
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                Text("Read \(take.readFraction, format: .percent.precision(.fractionLength(0))) of the script")
                Spacer()
                Text(Duration.clock(kept.reduce(0) { $0 + $1.length })).monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(.secondary)

            if videoURL != nil {
                VStack(spacing: 4) {
                    TrimTimeline(frames: frames, duration: take.duration, segments: $segments, selected: $selected,
                                 playhead: currentTime, onScrub: scrub, onCommit: commitTrim)
                    pieceActions
                }
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    /// Delete sits top left, out of the way; Save to Photos, the usual next step, is the one prominent button.
    @ToolbarContentBuilder
    private func actions(_ take: Take) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            // Attached to the button, so the dialog opens from it rather than mid-screen.
            Button("Delete Take", systemImage: "trash", role: .destructive) { pendingDelete = take }
                .deleteTakeDialog(take, pending: $pendingDelete) { _ in delete() }
        }
        ToolbarItemGroup(placement: .bottomBar) {
            Button {
                model.updateTake(takeID, in: scriptID) { $0.isStarred.toggle() }
            } label: {
                Label("Starred", systemImage: take.isStarred ? "star.fill" : "star")
            }
            .tint(take.isStarred ? .yellow : nil)
            .accessibilityAddTraits(take.isStarred ? [.isToggle, .isSelected] : .isToggle)
            .sensoryFeedback(.selection, trigger: take.isStarred)

            if let videoURL {
                ShareLink(item: ShareableTake(source: videoURL, ranges: kept, duration: take.duration),
                          preview: SharePreview(shareName)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
            if !timings.isEmpty {
                ShareLink(item: ShareableSubtitles(words: timings, ranges: kept, name: shareName),
                          preview: SharePreview(shareName)) {
                    Label("Share Subtitles (SRT)", systemImage: "captions.bubble")
                }
            }
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button {
                Task { await saveToPhotos(take) }
            } label: {
                Label(take.savedToPhotos ? "Saved to Photos" : "Save to Photos",
                      systemImage: take.savedToPhotos ? "checkmark" : "square.and.arrow.down")
            }
            .buttonStyle(.glassProminent)
            .disabled(videoURL == nil || saving)
        }
    }

    /// Split cuts the piece under the playhead in two; Delete drops the selected piece.
    /// Labels give way to icons when large text leaves no room for them.
    private var pieceActions: some View {
        ViewThatFits(in: .horizontal) {
            pieceActionsRow.labelStyle(.titleAndIcon)
            pieceActionsRow.labelStyle(.iconOnly)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: segments.count)
    }

    private var pieceActionsRow: some View {
        let canSplit = segments.contains {
            currentTime - $0.start >= TrimTimeline.minimumLength && $0.end - currentTime >= TrimTimeline.minimumLength
        }
        return HStack {
            Button("Split", systemImage: "scissors", action: split)
                .disabled(!canSplit)
            Spacer(minLength: 8)
            Text(Duration.clock(currentTime))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
            Spacer(minLength: 8)
            Button("Delete Clip", systemImage: "trash", role: .destructive, action: deletePiece)
                .disabled(segments.count < 2)
        }
        .lineLimit(1)
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
    }

    @ViewBuilder
    private var preview: some View {
        if let player {
            ZStack {
                Color.black
                // Under the player layer, which stays clear until its first frame is decoded.
                if let poster {
                    Image(uiImage: poster).resizable().scaledToFit()
                }
                PlayerLayerView(player: player)
                if !isPlaying {
                    Image(systemName: "play.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                        .padding(22)
                        .glassEffect(.regular, in: .circle)
                }
            }
            .contentShape(.rect)
            .onTapGesture(perform: togglePlayback)
            .accessibilityElement()
            .accessibilityLabel(isPlaying ? Text("Pause") : Text("Play Take"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { togglePlayback() }
        } else {
            ZStack {
                LinearGradient(colors: [Theme.glow[0].opacity(0.45), Theme.glow[1].opacity(0.35), .black],
                               startPoint: .top, endPoint: .bottom)
                Label("Video file not found", systemImage: "video.slash")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Playback

    private func pausePlayback() {
        player?.pause()
        isPlaying = false
    }

    private func togglePlayback() {
        guard let player else { return }
        if isPlaying {
            pausePlayback()
        } else {
            if let first = kept.first, let last = kept.last,
               !kept.contains(where: { $0.contains(currentTime) }) || currentTime >= last.end - 0.05 {
                seek(to: currentTime < last.end - 0.05 ? TrimTimeline.snapToKept(currentTime, in: kept) : first.start)
            }
            player.play()
            isPlaying = true
        }
    }

    private var kept: [ClipRange] { segments.merged }

    /// Keeps playback inside the kept pieces and the playhead in step, while playing.
    private func followPlayback() async {
        while isPlaying, !Task.isCancelled, let player {
            currentTime = player.currentTime().seconds
            guard let first = kept.first, let last = kept.last, currentTime < last.end, player.rate != 0 else {
                pausePlayback()
                seek(to: kept.first?.start ?? 0)
                return
            }
            // A missed jump: the gap observer normally skips it before this sees it.
            if !kept.contains(where: { $0.contains(currentTime) }) {
                seek(to: kept.first { $0.start > currentTime }?.start ?? first.start)
            }
            try? await Task.sleep(for: .milliseconds(33))
        }
    }

    /// Jumps over each removed part right at its first frame, which a polling loop would show a little of.
    private func observeGaps() {
        guard let player else { return }
        if let gapObserver { player.removeTimeObserver(gapObserver) }
        gapObserver = nil
        let kept = kept
        guard kept.count > 1 else { return }
        let ends = kept.dropLast().map { NSValue(time: CMTime(seconds: $0.end, preferredTimescale: 600)) }
        gapObserver = player.addBoundaryTimeObserver(forTimes: ends, queue: .main) {
            MainActor.assumeIsolated {
                guard isPlaying else { return }
                let now = player.currentTime().seconds
                if let next = kept.first(where: { $0.start > now - 0.05 && !$0.contains(now) }) { seek(to: next.start) }
            }
        }
    }

    private func split() {
        let time = currentTime
        model.updateTake(takeID, in: scriptID) { $0.splitSegment(at: time, minimum: TrimTimeline.minimumLength) }
        if let take { segments = take.segments }
        selected = TrimTimeline.index(of: time, in: segments)
        observeGaps()
    }

    private func deletePiece() {
        let index = selected
        model.updateTake(takeID, in: scriptID) { $0.removeSegment(at: index) }
        if let take { segments = take.segments }
        let time = TrimTimeline.snapToKept(currentTime, in: segments)
        selected = TrimTimeline.index(of: time, in: segments)
        observeGaps()
        scrub(to: time)
    }

    private func scrub(to time: TimeInterval) {
        if isPlaying {
            pausePlayback()
        }
        seek(to: time)
    }

    /// Exact seeks, one at a time: while one runs only the latest target is kept, so dragging stays smooth.
    private func seek(to time: TimeInterval) {
        currentTime = time
        pendingSeek = time
        guard !isSeeking, let player else { return }
        isSeeking = true
        Task {
            while let target = pendingSeek {
                pendingSeek = nil
                await player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            }
            isSeeking = false
        }
    }

    private func commitTrim() {
        let segments = segments
        model.updateTake(takeID, in: scriptID) { $0.segments = segments }
        observeGaps()
    }

    private func delete() {
        guard let take else { return }
        player?.pause()
        player = nil
        model.deleteTake(take, from: scriptID)
        dismiss()
    }

    private static let posterSize = CGSize(width: 1080, height: 1080)

    private var shareName: String {
        let title = model.script(scriptID)?.displayTitle.replacing(/[\/:]/, with: "-") ?? ""
        return title.isEmpty ? String(localized: "Take") : title
    }

    private func load() async {
        guard player == nil, let take else { return }
        segments = take.segments
        currentTime = take.trimStart
        let videoURL = model.store.videoURL(of: take, in: scriptID)
        guard FileManager.default.fileExists(atPath: videoURL.path) else { return }
        self.videoURL = videoURL
        // Playback, not the capture session's category, so the silent switch doesn't mute the take.
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let player = AVPlayer(url: videoURL)
        self.player = player
        await player.seek(to: CMTime(seconds: take.trimStart, preferredTimescale: 600))
        observeGaps()
        poster = await TakeExporter.frame(of: videoURL, at: take.trimStart, maxSize: Self.posterSize)
        frames = await TakeExporter.filmstrip(of: videoURL, duration: take.duration, count: 10)
        timings = await model.store.timings(of: take, in: scriptID)
    }

    private func saveToPhotos(_ take: Take) async {
        guard let videoURL else { return }
        saving = true
        defer { saving = false }
        do {
            let file = try await TakeExporter.trimmed(videoURL, keeping: kept, duration: take.duration)
            defer { if file != videoURL { try? FileManager.default.removeItem(at: file) } }
            try await TakeExporter.saveToPhotos(file)
            model.updateTake(takeID, in: scriptID) { $0.savedToPhotos = true }
            ReviewPrompt.recordSuccess()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
