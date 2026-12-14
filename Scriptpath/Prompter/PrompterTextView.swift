import ScriptCore
import SwiftUI
import UIKit

/// The scrolling script. Highlighting touches only the words that changed, and scrolling runs on a
/// display link with a critically damped spring, so SwiftUI re-renders only when the cursor moves.
struct PrompterTextView: UIViewRepresentable {
    let engine: PrompterEngine
    let textSize: Double
    let mirrored: Bool
    /// Where the line being read sits, as a share of the view's height.
    var readingLine: CGFloat = 0.35

    func makeCoordinator() -> Coordinator { Coordinator(engine: engine) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = false
        view.backgroundColor = .clear
        view.showsVerticalScrollIndicator = false
        view.textContainer.lineFragmentPadding = 0
        view.adjustsFontForContentSizeCategory = false
        view.delegate = context.coordinator
        view.isAccessibilityElement = true
        view.accessibilityTraits = .staticText
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:))))
        context.coordinator.attach(view)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.readingLine = readingLine
        view.transform = mirrored ? CGAffineTransform(scaleX: -1, y: 1) : .identity
        coordinator.setStyle(size: textSize, traits: context.environment.dynamicTypeSize)
        // Reading these registers the observation, so the view updates when they change.
        coordinator.show(cursor: engine.cursor, mode: engine.mode)
    }

    static func dismantleUIView(_ view: UITextView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        let engine: PrompterEngine
        var readingLine: CGFloat = 0.35
        private weak var view: UITextView?
        private var link: CADisplayLink?
        private var size: Double = 0
        private var dynamicType: DynamicTypeSize?
        private var shownCursor = -1
        private var shownMode: ScrollMode?
        private var currentHighlight: NSRange?
        private var wordMidY: [CGFloat] = []
        private var layoutWidth: CGFloat = 0
        private var layoutHeight: CGFloat = 0
        private var position: CGFloat = 0
        private var velocity: CGFloat = 0
        private var lastTick: CFTimeInterval = 0
        private var heldAnchor: (cursor: Int, anchor: Double)?
        private var lastReportedWord = -1

        private let unread = UIColor.white
        private let read = UIColor.white.withAlphaComponent(0.32)
        private static let note = UIColor(Theme.adLib).withAlphaComponent(0.75)
        /// Fixed, because `paint` recolours only words and an underline that followed the text colour would stay bright under spaces.
        private static let emphasisLine = UIColor.white.withAlphaComponent(0.45)
        private let highlight = UIColor.white.withAlphaComponent(0.18)

        init(engine: PrompterEngine) {
            self.engine = engine
        }

        func attach(_ view: UITextView) {
            self.view = view
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        func detach() {
            link?.invalidate()
            link = nil
        }

        // MARK: Text

        func setStyle(size: Double, traits: DynamicTypeSize) {
            guard size != self.size || traits != dynamicType, let view else { return }
            self.size = size
            dynamicType = traits
            let text = engine.text
            let font = UIFontMetrics(forTextStyle: .title1).scaledFont(for: .systemFont(ofSize: size, weight: .semibold))
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineHeightMultiple = 1.12
            paragraph.paragraphSpacing = size * 0.6
            let string = NSMutableAttributedString(string: text.body, attributes: [
                .font: font, .foregroundColor: unread, .paragraphStyle: paragraph
            ])
            let headingFont = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: max(13, size * 0.45), weight: .bold))
            for section in text.sections {
                string.addAttributes([.font: headingFont, .foregroundColor: UIColor.white.withAlphaComponent(0.45), .kern: 1.2], range: section.range)
            }
            for pause in text.pauseRanges {
                string.addAttribute(.foregroundColor, value: UIColor(Theme.glow[1]), range: pause)
            }
            let noteFont = UIFontMetrics(forTextStyle: .title1).scaledFont(for: .italicSystemFont(ofSize: size * 0.8))
            for note in text.noteRanges {
                string.addAttributes([.font: noteFont, .foregroundColor: Self.note], range: note)
            }
            let strongFont = UIFontMetrics(forTextStyle: .title1).scaledFont(for: .systemFont(ofSize: size, weight: .heavy))
            let markerFont = UIFont.systemFont(ofSize: 0.1)
            for run in text.emphasisRanges {
                string.addAttributes([.font: strongFont, .underlineStyle: NSUnderlineStyle.thick.rawValue, .underlineColor: Self.emphasisLine], range: run)
                for marker in Self.markers(of: run) {
                    string.addAttributes([.font: markerFont, .foregroundColor: UIColor.clear, .underlineStyle: 0], range: marker)
                }
            }
            view.attributedText = string
            view.accessibilityLabel = text.body
            shownCursor = -1
            currentHighlight = nil
            wordMidY = []
            paint(from: -1, to: engine.cursor)
            shownCursor = engine.cursor
            shownMode = engine.mode
            moveHighlight()
        }

        func show(cursor: Int, mode: ScrollMode) {
            guard cursor != shownCursor || mode != shownMode else { return }
            paint(from: shownCursor, to: cursor)
            shownCursor = cursor
            shownMode = mode
            moveHighlight()
            link?.isPaused = false
        }

        /// Dims words up to the cursor; going back un-dims them.
        private func paint(from old: Int, to new: Int) {
            guard let storage = view?.textStorage, old != new else { return }
            let words = engine.text.words
            let lower = max(0, min(old, new) + 1), upper = min(words.count - 1, max(old, new))
            guard lower <= upper else { return }
            let range = NSRange(location: words[lower].range.location,
                                length: NSMaxRange(words[upper].range) - words[lower].range.location)
            storage.beginEditing()
            storage.addAttribute(.foregroundColor, value: new > old ? read : unread, range: range)
            for pause in engine.text.pauseRanges where NSIntersectionRange(pause, range).length > 0 {
                storage.addAttribute(.foregroundColor, value: UIColor(Theme.glow[1]).withAlphaComponent(new > old ? 0.4 : 1), range: pause)
            }
            for note in engine.text.noteRanges where NSIntersectionRange(note, range).length > 0 {
                storage.addAttribute(.foregroundColor, value: Self.note, range: note)
            }
            for run in engine.text.emphasisRanges where NSIntersectionRange(run, range).length > 0 {
                for marker in Self.markers(of: run) {
                    storage.addAttribute(.foregroundColor, value: UIColor.clear, range: marker)
                }
            }
            storage.endEditing()
        }

        /// The asterisks around an emphasised run; they are drawn invisible and near zero width.
        private static func markers(of run: NSRange) -> [NSRange] {
            [NSRange(location: run.location, length: 1), NSRange(location: NSMaxRange(run) - 1, length: 1)]
        }

        private func moveHighlight() {
            guard let storage = view?.textStorage else { return }
            let words = engine.text.words
            storage.beginEditing()
            if let currentHighlight { storage.removeAttribute(.backgroundColor, range: currentHighlight) }
            let next = shownCursor + 1
            if shownMode != .manual, words.indices.contains(next) {
                storage.addAttribute(.backgroundColor, value: highlight, range: words[next].range)
                currentHighlight = words[next].range
            } else {
                currentHighlight = nil
            }
            storage.endEditing()
        }

        // MARK: Layout cache

        private func measure(_ view: UITextView) {
            let height = view.bounds.height
            view.textContainerInset = UIEdgeInsets(top: height * readingLine, left: 0, bottom: height * (1 - readingLine), right: 0)
            view.layoutIfNeeded()
            let begin = view.beginningOfDocument
            wordMidY = engine.text.words.map { word in
                guard let start = view.position(from: begin, offset: word.range.location),
                      let end = view.position(from: start, offset: word.range.length),
                      let range = view.textRange(from: start, to: end) else { return 0 }
                return view.firstRect(for: range).midY
            }
            layoutWidth = view.bounds.width
            layoutHeight = height
        }

        private func y(atWord index: Double) -> CGFloat {
            guard !wordMidY.isEmpty else { return 0 }
            let clamped = min(max(0, index), Double(wordMidY.count - 1))
            let lower = Int(clamped.rounded(.down)), upper = min(lower + 1, wordMidY.count - 1)
            let fraction = CGFloat(clamped - Double(lower))
            return wordMidY[lower] + (wordMidY[upper] - wordMidY[lower]) * fraction
        }

        // MARK: Scrolling

        @objc func tick(_ link: CADisplayLink) {
            guard let view, view.bounds.height > 0, !engine.text.words.isEmpty else { return }
            if view.bounds.width != layoutWidth || view.bounds.height != layoutHeight || wordMidY.isEmpty {
                measure(view)
                position = targetOffset(in: view)
                view.contentOffset.y = position
            }
            let dt = lastTick == 0 ? 1 / 60 : min(1 / 20, link.timestamp - lastTick)
            lastTick = link.timestamp

            if engine.mode == .manual || view.isTracking || view.isDecelerating {
                position = view.contentOffset.y
                velocity = 0
                if engine.mode == .manual { reportManualPosition(view) }
                if !view.isTracking && !view.isDecelerating { link.isPaused = true }
                return
            }

            let target = targetOffset(in: view)
            // Critically damped spring: settles in ~0.5 s without overshooting.
            let omega: CGFloat = 9
            let acceleration = omega * omega * (target - position) - 2 * omega * velocity
            velocity += acceleration * dt
            position += velocity * dt
            view.contentOffset.y = position

            let extrapolating = engine.isRunning && Date.now.timeIntervalSince(engine.lastMove) < 1
            if abs(target - position) < 0.5, abs(velocity) < 0.5, !extrapolating {
                link.isPaused = true
            }
        }

        private func targetOffset(in view: UITextView) -> CGFloat {
            var anchor = Double(engine.cursor)
            if engine.isRunning, engine.mode != .manual,
               engine.signal == .following || engine.signal == .speed {
                // Glide between recogniser updates at the reader's pace, never more than a word and a half.
                // Speed knows when the next word comes: its glide reaches that word and waits out a `||` pause first.
                var since = Date.now.timeIntervalSince(engine.lastMove)
                if engine.signal == .speed, engine.text.pausesAfter.contains(engine.cursor) { since = max(0, since - 1) }
                anchor += min(engine.signal == .speed ? 1 : 1.5, since * engine.pace.wordsPerMinute / 60)
            }
            // The glide goes back only with the cursor: one ahead of the next update, or cut short by
            // the reader going off-script, holds instead of snapping back. The lead follows the pace freely.
            if engine.isRunning, engine.mode != .manual, let held = heldAnchor, engine.cursor >= held.cursor {
                anchor = max(anchor, held.anchor)
            }
            heldAnchor = (engine.cursor, anchor)
            anchor += Double(engine.pace.leadWords)
            let raw = y(atWord: anchor) - view.bounds.height * readingLine
            let maxOffset = max(0, view.contentSize.height - view.bounds.height)
            return min(max(-view.adjustedContentInset.top, raw), maxOffset)
        }

        private func word(at point: CGPoint, in view: UITextView) -> Int? {
            guard let position = view.closestPosition(to: point) else { return nil }
            return engine.text.wordIndex(atOffset: view.offset(from: view.beginningOfDocument, to: position))
        }

        private func wordAtReadingLine(_ view: UITextView) -> Int? {
            word(at: CGPoint(x: view.bounds.width / 2, y: view.contentOffset.y + view.bounds.height * readingLine), in: view)
        }

        private func reportManualPosition(_ view: UITextView) {
            guard let index = wordAtReadingLine(view), index != lastReportedWord else { return }
            lastReportedWord = index
            engine.manualPosition(index)
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view, let index = word(at: gesture.location(in: view), in: view) else { return }
            engine.jump(to: engine.text.words[index].sentenceStart)
            link?.isPaused = false
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            link?.isPaused = false
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate { settle() }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            settle()
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if engine.mode == .manual { link?.isPaused = false }
        }

        /// After a drag the reader continues from the line now under the reading line.
        private func settle() {
            guard let view, engine.mode != .manual, let index = wordAtReadingLine(view) else { return }
            engine.jump(to: max(0, index - engine.pace.leadWords + 1))
            link?.isPaused = false
        }
    }
}
