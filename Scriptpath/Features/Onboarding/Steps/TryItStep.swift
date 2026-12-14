import AVFoundation
import ScriptCore
import SwiftUI

struct TryItStep: View {
    private enum Phase { case ready, listening, done, denied }

    @State private var engine = PrompterEngine(script: Script(body: DemoScripts.onboarding), settings: {
        var settings = PrompterSettings()
        settings.mode = .voice
        return settings
    }())
    @State private var phase = Phase.ready
    @State private var microphone: MicrophoneCapture?
    @State private var demoVoice = false
    @State private var startTask: Task<Void, Never>?
    @Environment(OnboardingFlow.self) private var flow

    var body: some View {
        StepScaffold(step: .tryIt, title: "Try it",
                     message: "Read the text below out loud. Stop, or say something else, and the text waits.") {
            Bare { prompter }
            Section { status }
        } actions: {
            switch phase {
            case .ready:
                Button("Start Reading", systemImage: "mic.fill", action: begin)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(startTask != nil)
                Button("Not Now") { flow.advance(from: .tryIt) }
                    .buttonStyle(SecondaryButtonStyle())
            case .listening:
                ContinueButton(step: .tryIt)
                Button("Start Over", systemImage: "arrow.counterclockwise") { engine.jump(to: 0) }
                    .buttonStyle(SecondaryButtonStyle())
            case .done:
                ContinueButton(step: .tryIt)
                Button("Read Again", systemImage: "arrow.counterclockwise", action: begin)
                    .buttonStyle(SecondaryButtonStyle())
            case .denied:
                ContinueButton(step: .tryIt)
                Button("Open Settings", action: openAppSettings)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .sensoryFeedback(.success, trigger: phase == .done)
        .onChange(of: engine.isFinished) { _, finished in
            guard finished, phase == .listening else { return }
            phase = .done
            Task { await stop() }
        }
        .onDisappear {
            startTask?.cancel()
            Task { await stop() }
        }
    }

    @ViewBuilder
    private var status: some View {
        switch phase {
        case .ready:
            if let progress = engine.modelProgress {
                ModelDownloadLabel(progress: progress)
            }
            Label("Scriptpath uses the microphone to follow your voice. Speech is recognised on your iPhone and never uploaded.",
                  systemImage: "mic")
        case .listening:
            Label(demoVoice ? String(localized: "Demo voice") : engine.signal.label, systemImage: engine.signal.symbol)
                .foregroundStyle(engine.signal.color)
            if let notice = engine.notice {
                Label(notice, systemImage: "info.circle")
            }
        case .done:
            Label("It works. The text kept up with your voice.", systemImage: "checkmark.circle.fill")
                .symbolRenderingMode(.multicolor)
        case .denied:
            Label("Microphone access is off. Turn it on in Settings, or use Speed scrolling, which doesn't need it.",
                  systemImage: "mic.slash")
        }
    }

    private var prompter: some View {
        ZStack(alignment: .bottom) {
            Color.black
            VoiceGlow(level: engine.level, palette: Theme.glow)
                .frame(height: 120)
                .allowsHitTesting(false)
            PrompterTextView(engine: engine, textSize: 26, mirrored: false, readingLine: 0.3)
                .padding(.horizontal, 20)
                .fadingEdges(top: 0.15, bottom: 0.85)
                .accessibilityLabel(DemoScripts.onboarding)
        }
        .frame(height: 260)
        .clipShape(.rect(cornerRadius: 26))
        .environment(\.colorScheme, .dark)
    }

    /// One start at a time; leaving the step cancels it, so no microphone opens on a later screen.
    private func begin() {
        guard startTask == nil else { return }
        startTask = Task {
            await start()
            startTask = nil
        }
    }

    private func start() async {
        await stop()
        engine.jump(to: 0)
        #if targetEnvironment(simulator)
        engine.prepareSimulated()
        demoVoice = true
        #else
        // The language and its model come first: with no voice support, no permission is asked for.
        let feed = await engine.prepare()
        guard !Task.isCancelled else { return await engine.stop() }
        if let feed {
            let allowed = await AVAudioApplication.requestRecordPermission()
            guard !Task.isCancelled else { return await engine.stop() }
            guard allowed else {
                await engine.stop()
                phase = .denied
                return
            }
            let microphone = MicrophoneCapture()
            do {
                try microphone.start(feeding: feed)
                self.microphone = microphone
            } catch {
                // No microphone input: the demo voice reads instead of leaving a still script.
                await engine.stop()
                engine.prepareSimulated()
                demoVoice = true
            }
        }
        #endif
        engine.start()
        phase = .listening
    }

    private func stop() async {
        microphone?.stop()
        microphone = nil
        await engine.stop()
    }
}
