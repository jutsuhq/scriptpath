import ScriptCore
import SwiftUI

/// A recording in progress, played by the real prompter: a simulated voice reads, goes off-script once,
/// then comes back. It runs in the app's language, which a bundled video could not.
struct DemoReel: View {
    enum Act {
        case speak, adLib, resume

        var title: LocalizedStringKey {
            switch self {
            case .speak: "Speak"
            case .adLib: "Go off-script"
            case .resume: "Come back"
            }
        }

        var detail: LocalizedStringKey {
            switch self {
            case .speak: "The text follows your voice."
            case .adLib: "The text stops and waits."
            case .resume: "It continues from where you stopped."
            }
        }

        var symbol: String {
            switch self {
            case .speak: "waveform"
            case .adLib: "pause.circle"
            case .resume: "arrow.uturn.forward"
            }
        }

        var tint: Color {
            switch self {
            case .speak, .resume: Theme.following
            case .adLib: Theme.adLib
            }
        }
    }

    @State private var engine: PrompterEngine
    @State private var act = Act.speak
    @State private var zoomed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let adLibAt: Int

    init() {
        var settings = PrompterSettings()
        settings.mode = .voice
        settings.wordsPerMinute = 140
        let engine = PrompterEngine(script: Script(body: DemoScripts.howItWorks), settings: settings)
        // Thai and similar scripts have no sentence punctuation, so the splitter may find only one sentence.
        adLibAt = engine.text.words.firstIndex { $0.sentenceStart > 0 } ?? engine.text.words.count / 3
        _engine = State(initialValue: engine)
    }

    var body: some View {
        VStack(spacing: 16) {
            screen
            acts
        }
        .task { play() }
        .onDisappear { Task { await engine.stop() } }
        .onChange(of: engine.signal) { _, signal in
            if signal == .adLib {
                act = .adLib
            } else if signal == .following, act == .adLib {
                act = .resume
            }
        }
        .task(id: engine.isFinished) {
            guard engine.isFinished else { return }
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            await engine.stop()
            guard !Task.isCancelled else { return }
            play()
        }
    }

    private func play() {
        act = .speak
        engine.prepareSimulated(adLibAfter: adLibAt)
        engine.jump(to: 0)
        engine.start()
    }

    private var screen: some View {
        ZStack(alignment: .top) {
            Image(.demoCreator)
                .resizable()
                .scaledToFill()
                .scaleEffect(zoomed ? 1.08 : 1, anchor: .center)
                .animation(reduceMotion ? nil : .easeInOut(duration: 9).repeatForever(), value: zoomed)
                .onAppear { zoomed = true }
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                PrompterTextView(engine: engine, textSize: 15, mirrored: false, readingLine: 0.3)
                    .fadingEdges(top: 0.2, bottom: 0.8)
                    .padding(.horizontal, 14)
                    .frame(maxHeight: .infinity)
                    .background(.black.opacity(0.6), in: .rect(cornerRadius: 18))
                    .padding([.horizontal, .top], 10)
                    .frame(maxHeight: 128)

                Spacer(minLength: 0)

                status
                    .padding(.bottom, 14)
            }
        }
        .aspectRatio(9 / 16, contentMode: .fit)
        .frame(maxWidth: 160)
        .clipShape(.rect(cornerRadius: 30))
        .overlay { RoundedRectangle(cornerRadius: 30).strokeBorder(.white.opacity(0.18), lineWidth: 1) }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Demo recording: the text scrolls as a voice reads it")
    }

    private var status: some View {
        HStack(spacing: 6) {
            Circle().fill(Theme.record).frame(width: 7, height: 7)
            Label(engine.signal == .adLib ? String(localized: "Off-script") : engine.signal.label, systemImage: engine.signal.symbol)
                .labelStyle(.titleAndIcon)
                .foregroundStyle(engine.signal.color)
                .contentTransition(.opacity)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .background(.black.opacity(0.55), in: .capsule)
        .padding(.horizontal, 8)
        .animation(.smooth, value: engine.signal)
    }

    private var acts: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: act.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(act.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(act.title).font(.headline)
                Text(act.detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(act)
        .transition(.opacity)
        .animation(.smooth, value: act)
        .accessibilityElement(children: .combine)
    }
}
