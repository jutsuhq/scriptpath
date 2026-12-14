import AVFoundation
import ScriptCore
import SwiftUI

/// A filmstrip of the whole take, cut into pieces. Removed parts are dimmed; the selected piece has a
/// handle at each end, as in Photos or CapCut. The preview follows whatever is being dragged: a handle
/// shows its own frame, the strip moves the playhead.
struct TrimTimeline: View {
    let frames: [UIImage]
    let duration: TimeInterval
    @Binding var segments: [ClipRange]
    @Binding var selected: Int
    let playhead: TimeInterval
    /// Called continuously while dragging, with the time the preview should show.
    let onScrub: (TimeInterval) -> Void
    /// Called when a handle is released or adjusted, to save the pieces.
    let onCommit: () -> Void

    static let minimumLength: TimeInterval = 0.3
    private let handleWidth: CGFloat = 20
    private let height: CGFloat = 56
    @State private var dragOrigin: TimeInterval?

    var body: some View {
        GeometryReader { proxy in
            let track = max(1, proxy.size.width - handleWidth * 2)
            let x = { (time: TimeInterval) in handleWidth + CGFloat(time / max(duration, 0.01)) * track }

            ZStack(alignment: .topLeading) {
                filmstrip(width: track)
                    .offset(x: handleWidth)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        let time = Double((value.location.x - handleWidth) / track) * duration
                        let kept = Self.snapToKept(time, in: segments)
                        selected = Self.index(of: kept, in: segments)
                        onScrub(kept)
                    })

                ForEach(Self.gaps(in: segments, duration: duration), id: \.self) { gap in
                    Color.black.opacity(0.65)
                        .frame(width: max(0, x(gap.end) - x(gap.start)), height: height)
                        .offset(x: x(gap.start))
                }
                .allowsHitTesting(false)

                ForEach(segments.indices, id: \.self) { index in
                    let piece = segments[index]
                    let isSelected = index == selected
                    // Touching pieces keep a visible seam.
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(.white.opacity(isSelected ? 0 : 0.7), lineWidth: 1.5)
                        .overlay {
                            if isSelected {
                                VStack {
                                    Rectangle().frame(height: 3)
                                    Spacer()
                                    Rectangle().frame(height: 3)
                                }
                                .foregroundStyle(.white)
                            }
                        }
                        .padding(.horizontal, isSelected ? 0 : 1)
                        .frame(width: max(0, x(piece.end) - x(piece.start)), height: height)
                        .offset(x: x(piece.start))
                }
                .allowsHitTesting(false)

                Capsule()
                    .fill(.white)
                    .frame(width: 3, height: height + 10)
                    .shadow(radius: 2)
                    .offset(x: x(playhead) - 1.5, y: -5)
                    .allowsHitTesting(false)

                if segments.indices.contains(selected) {
                    let piece = segments[selected]
                    handle(edge: .leading, track: track)
                        .offset(x: x(piece.start) - handleWidth)
                    handle(edge: .trailing, track: track)
                        .offset(x: x(piece.end))
                }
            }
        }
        .frame(height: height)
        .padding(.vertical, 6)
    }

    private func filmstrip(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            if frames.isEmpty {
                Color(.tertiarySystemFill)
            } else {
                ForEach(frames.indices, id: \.self) { index in
                    Image(uiImage: frames[index])
                        .resizable()
                        .scaledToFill()
                        .frame(width: width / CGFloat(frames.count), height: height)
                        .clipped()
                }
            }
        }
        .frame(width: width, height: height)
        .clipShape(.rect(cornerRadius: 4))
        .accessibilityHidden(true)
    }

    /// Where the selected piece's edge may go: inside the take, off its neighbours, at least the minimum long.
    private func range(for edge: HorizontalEdge) -> ClosedRange<TimeInterval> {
        let piece = segments[selected]
        if edge == .leading {
            let floor = selected > 0 ? segments[selected - 1].end : 0
            return floor...max(floor, piece.end - Self.minimumLength)
        }
        let ceiling = selected + 1 < segments.count ? segments[selected + 1].start : duration
        let lower = min(ceiling, piece.start + Self.minimumLength)
        return lower...ceiling
    }

    private func move(_ edge: HorizontalEdge, to time: TimeInterval) {
        guard segments.indices.contains(selected) else { return }
        let time = time.clamped(to: range(for: edge))
        if edge == .leading { segments[selected].start = time } else { segments[selected].end = time }
        onScrub(time)
    }

    private func handle(edge: HorizontalEdge, track: CGFloat) -> some View {
        let piece = segments.indices.contains(selected) ? segments[selected] : ClipRange(start: 0, end: duration)
        let value = edge == .leading ? piece.start : piece.end
        let limits = segments.indices.contains(selected) ? range(for: edge) : 0...duration
        return UnevenRoundedRectangle(cornerRadii: edge == .leading
                                      ? .init(topLeading: 8, bottomLeading: 8)
                                      : .init(bottomTrailing: 8, topTrailing: 8))
            .fill(.white)
            .frame(width: handleWidth, height: height)
            .overlay {
                Image(systemName: edge == .leading ? "chevron.compact.left" : "chevron.compact.right")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.black)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            // The handle is narrow; the touch area isn't.
            .contentShape(.rect.inset(by: -14))
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { drag in
                    let origin = dragOrigin ?? value
                    dragOrigin = origin
                    move(edge, to: origin + Double(drag.translation.width / track) * duration)
                }
                .onEnded { _ in
                    dragOrigin = nil
                    onCommit()
                })
            .sensoryFeedback(.selection, trigger: value == limits.lowerBound || value == limits.upperBound)
            .accessibilityElement()
            .accessibilityLabel(edge == .leading ? Text("Start") : Text("End"))
            .accessibilityValue(Duration.clock(value))
            .accessibilityAdjustableAction { direction in
                move(edge, to: value + (direction == .increment ? 0.5 : -0.5))
                onCommit()
            }
    }

    static func gaps(in segments: [ClipRange], duration: TimeInterval) -> [ClipRange] {
        var gaps: [ClipRange] = []
        var cursor: TimeInterval = 0
        for piece in segments {
            if piece.start > cursor { gaps.append(ClipRange(start: cursor, end: piece.start)) }
            cursor = max(cursor, piece.end)
        }
        if duration > cursor { gaps.append(ClipRange(start: cursor, end: duration)) }
        return gaps
    }

    /// The piece under `time`; a time in a gap belongs to the piece before it.
    static func index(of time: TimeInterval, in segments: [ClipRange]) -> Int {
        segments.firstIndex { $0.contains(time) } ?? segments.lastIndex { $0.start <= time } ?? 0
    }

    /// Removed parts play nowhere, so the playhead goes to the nearest kept moment.
    static func snapToKept(_ time: TimeInterval, in segments: [ClipRange]) -> TimeInterval {
        guard !segments.contains(where: { $0.contains(time) }),
              let nearest = segments.min(by: { distance(time, $0) < distance(time, $1) }) else { return time }
        return time < nearest.start ? nearest.start : max(nearest.start, nearest.end - 0.05)
    }

    private static func distance(_ time: TimeInterval, _ range: ClipRange) -> TimeInterval {
        min(abs(time - range.start), abs(time - range.end))
    }
}

/// An `AVPlayerLayer` without system controls, so playback stays inside the kept pieces.
struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        view.playerLayer.player = player
    }

    final class LayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        // swiftlint:disable:next force_cast
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer } // layerClass makes it one
    }
}
