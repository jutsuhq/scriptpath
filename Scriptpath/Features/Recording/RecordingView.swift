import AVFoundation
import Combine
import ScriptCore
import SwiftUI

struct RecordingView: View {
    @Environment(AppModel.self) private var model
    let script: Script
    var startWord = 0
    let onFinish: (Take?) -> Void

    // Created once when the view first appears: a parent redraw re-runs this init, and the engine and session are costly.
    @State private var session: RecordingSession?

    var body: some View {
        if let session {
            RecordingScreen(session: session)
        } else {
            Color.black
                .ignoresSafeArea()
                .task {
                    session = RecordingSession(script: script, startWord: startWord, model: model, onFinish: onFinish)
                }
        }
    }
}

private struct RecordingScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let session: RecordingSession

    @State private var showingDisplay = false
    @ScaledMetric(relativeTo: .largeTitle) private var countdownSize = 120.0

    private var engine: PrompterEngine { session.engine }
    private var capture: CaptureController { session.capture }
    private var phase: RecordingSession.Phase { session.phase }
    private var settings: PrompterSettings { model.settings }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                cameraLayer
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    prompter
                        .frame(width: proxy.size.width * settings.columnWidth,
                               height: proxy.size.height * settings.columnHeight)
                        .background(.black.opacity(settings.backdropOpacity), in: .rect(cornerRadius: 24))
                        .padding(.top, 4)
                    Spacer(minLength: 0)
                }

                VoiceGlow(level: engine.level, palette: Theme.glow)
                    .frame(height: proxy.size.height * 0.28)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .opacity(phase == .recording && engine.mode == .voice ? 1 : 0)

                if let countdown = session.countdown {
                    Text("\(countdown)")
                        .font(.system(size: countdownSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel("Recording starts in \(countdown)")
                }

                if case .blocked(let message) = phase {
                    blocked(message)
                }
            }
            .safeAreaInset(edge: .bottom) { if !isLandscape { controls } }
            .safeAreaInset(edge: .trailing) { if isLandscape { controls } }
            .safeAreaInset(edge: .top) { topBar }
            .animation(reduceMotion ? nil : .smooth, value: session.countdown)
        }
        .background(.black)
        .statusBarHidden(phase == .recording)
        .persistentSystemOverlays(phase == .recording ? .hidden : .automatic)
        .sensoryFeedback(.start, trigger: phase == .recording)
        .task { await session.prepare() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            session.tearDown()
        }
        .onChange(of: scenePhase) { _, newPhase in
            // The camera stops in the background; end the take there so the file and timer agree.
            if newPhase == .background, phase == .recording { Task { await session.stop() } }
        }
        .onReceive(captureInterruptions) { _ in
            if phase == .recording { Task { await session.stop() } }
        }
        .sheet(isPresented: $showingDisplay) {
            DisplaySettingsSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: settings.wordsPerMinute) { _, wpm in engine.wordsPerMinute = wpm }
        .task(id: engine.isFinished) { await session.stopAfterReaderFinishes() }
    }

    private var captureInterruptions: some Publisher<Notification, Never> {
        NotificationCenter.default.publisher(for: AVCaptureSession.wasInterruptedNotification, object: capture.session)
            .merge(with: NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification, object: capture.session))
            .receive(on: RunLoop.main)
    }

    // MARK: Layers

    @ViewBuilder
    private var cameraLayer: some View {
        if CaptureController.isCameraAvailable {
            CameraPreview(session: capture.session, camera: phase == .preparing ? nil : capture.camera)
        } else {
            // Only the simulator lands here; a sample frame stands in for the camera feed.
            // The overlay keeps the filled image from widening the ZStack.
            Color.black.overlay {
                Image(.demoCreator)
                    .resizable()
                    .scaledToFill()
                    .accessibilityHidden(true)
            }
            .clipped()
        }
    }

    private var prompter: some View {
        PrompterTextView(engine: engine, textSize: settings.textSize, mirrored: settings.mirrored)
            .padding(.horizontal, 16)
            .fadingEdges(top: 0.12, bottom: 0.85)
            .overlay(alignment: .bottom) {
                ProgressView(value: engine.progress)
                    .progressViewStyle(.linear)
                    .tint(.white.opacity(0.7))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                    .accessibilityLabel("Script progress")
            }
    }

    private var topBar: some View {
        HStack {
            Button("Close", systemImage: "xmark") {
                Task { await session.close() }
            }
            .glassIconButton()
            .disabled(phase == .saving)

            Spacer()
            statusCapsule
            Spacer()

            Button("Display", systemImage: "textformat.size") { showingDisplay = true }
                .glassIconButton()
                .opacity(phase == .recording ? 0 : 1)
        }
        .padding(.horizontal)
        .foregroundStyle(.white)
    }

    @ViewBuilder
    private var statusCapsule: some View {
        if let progress = engine.modelProgress {
            ModelDownloadLabel(progress: progress)
                .glassCapsule()
        } else if phase == .recording {
            HStack(spacing: 8) {
                Circle().fill(Theme.record).frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                if let startedAt = session.startedAt {
                    Text(startedAt, style: .timer).monospacedDigit()
                }
                Text("·")
                Label(engine.signal.label, systemImage: engine.signal.symbol)
                    .foregroundStyle(engine.signal.color)
            }
            .fixedSize()
            .glassCapsule()
            .accessibilityElement(children: .combine)
        } else if let notice = engine.notice {
            Button {
                engine.dismissNotice()
            } label: {
                Label(notice, systemImage: "info.circle")
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            .glassCapsule(interactive: true)
            .accessibilityHint("Dismisses the message")
        }
    }

    /// Landscape puts the controls in a column on the side, so the prompter keeps the short height.
    private var isLandscape: Bool { verticalSizeClass == .compact }

    private var controls: some View {
        let layout = isLandscape ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout(alignment: .center))
        return layout {
            leadingControl
                .frame(maxWidth: isLandscape ? nil : .infinity, maxHeight: isLandscape ? .infinity : nil)
            recordButton
            trailingControl
                .frame(maxWidth: isLandscape ? nil : .infinity, maxHeight: isLandscape ? .infinity : nil)
        }
        .padding(isLandscape ? .vertical : .horizontal)
        .padding(isLandscape ? .trailing : .bottom, 8)
        .foregroundStyle(.white)
        .disabled(phase == .saving || session.countdown != nil)
    }

    @ViewBuilder
    private var leadingControl: some View {
        if phase == .recording {
            Button("Back to Section", systemImage: "arrow.uturn.backward") { engine.backToSection() }
                .glassIconButton()
        } else {
            Menu {
                Picker("Scrolling", selection: modeBinding) {
                    ForEach(ScrollMode.allCases) { mode in
                        Label(mode.title, systemImage: mode.symbol).tag(mode)
                    }
                }
            } label: {
                Label(engine.mode.title, systemImage: engine.mode.symbol)
                    .glassCapsule(interactive: true)
                    .frame(minHeight: 44)
            }
            .accessibilityLabel("Scrolling: \(engine.mode.title)")
        }
    }

    @ViewBuilder
    private var trailingControl: some View {
        if engine.mode == .speed {
            HStack(spacing: 4) {
                Button("Slower", systemImage: "minus") { stepSpeed(-10) }
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                Text("\(Int(settings.wordsPerMinute))")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .accessibilityLabel("\(Int(settings.wordsPerMinute)) words per minute")
                Button("Faster", systemImage: "plus") { stepSpeed(10) }
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
            }
            .glassEffect(.regular.interactive(), in: .capsule)
        } else if phase != .recording {
            Button("Start from Top", systemImage: "arrow.up.to.line") { engine.jump(to: 0) }
                .glassIconButton()
                .disabled(engine.cursor < 0)
        } else {
            // Keeps the record button centred: an empty branch collapses its frame.
            Color.clear.frame(width: 44, height: 44)
        }
    }

    private var recordButton: some View {
        Button {
            Task {
                if phase == .recording { await session.stop() } else { await session.record() }
            }
        } label: {
            ZStack {
                Circle().strokeBorder(.white, lineWidth: 4)
                RoundedRectangle(cornerRadius: phase == .recording ? 8 : 40)
                    .fill(Theme.record)
                    .padding(phase == .recording ? 22 : 8)
            }
            .frame(width: 80, height: 80)
            .animation(reduceMotion ? nil : .spring(duration: 0.3), value: phase)
        }
        .buttonStyle(.plain)
        .disabled(!(phase == .ready || phase == .recording))
        .accessibilityLabel(phase == .recording ? "Stop Recording" : "Record")
    }

    private func blocked(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Can't Record", systemImage: "video.slash")
        } description: {
            Text(message)
        } actions: {
            Button("Open Settings", action: openAppSettings)
                .buttonStyle(.borderedProminent)
                .foregroundStyle(.black)
        }
        .background(.black.opacity(0.8))
    }

    private var modeBinding: Binding<ScrollMode> {
        Binding { engine.mode } set: { session.choose($0) }
    }

    private func stepSpeed(_ delta: Double) {
        model.settings.wordsPerMinute = (settings.wordsPerMinute + delta).clamped(to: PaceModel.wordsPerMinuteRange)
    }
}
