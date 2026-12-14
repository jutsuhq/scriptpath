import SwiftUI

enum OnboardingStep: Int, CaseIterable, Hashable {
    case welcome, demo, tryIt, language, scrolling, display, camera, ready

    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
}

@MainActor @Observable final class OnboardingFlow {
    var path: [OnboardingStep] = []
    @ObservationIgnored let finish: (UUID?) -> Void

    init(finish: @escaping (UUID?) -> Void) {
        self.finish = finish
    }

    func advance(from step: OnboardingStep) {
        if let next = step.next { path.append(next) }
    }
}

/// A short setup in the style of Setup Assistant: what the app does, a demo, a try with your own voice,
/// then the few choices that change the first take. Every step can be skipped and keeps the defaults.
struct OnboardingView: View {
    @State private var flow: OnboardingFlow
    @Environment(AppModel.self) private var model

    init(onDone: @escaping (UUID?) -> Void) {
        _flow = State(initialValue: OnboardingFlow(finish: onDone))
    }

    var body: some View {
        @Bindable var flow = flow
        NavigationStack(path: $flow.path) {
            WelcomeStep()
                .navigationDestination(for: OnboardingStep.self) { step in
                    switch step {
                    case .welcome: WelcomeStep()
                    case .demo: DemoStep()
                    case .tryIt: TryItStep()
                    case .language: LanguageStep()
                    case .scrolling: ScrollingStep()
                    case .display: DisplayStep()
                    case .camera: CameraStep()
                    case .ready: ReadyStep()
                    }
                }
        }
        .environment(flow)
        .task {
            await model.load()
            #if DEBUG
            if let screen = ProcessInfo.processInfo.environment["SCREEN"], screen.hasPrefix("onboarding-"),
               let number = Int(screen.dropFirst("onboarding-".count)), number > 1 {
                flow.path = Array(OnboardingStep.allCases.dropFirst().prefix(number - 1))
            }
            #endif
        }
    }
}
