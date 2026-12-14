import SwiftUI

struct WelcomeStep: View {
    var body: some View {
        StepScaffold(step: .welcome, title: "A teleprompter that follows your voice",
                     message: "Scriptpath scrolls your script as you speak and films you with the front camera. Setup takes a minute.") {
            Section {
                feature("waveform", "Scrolls as you speak", "The text moves at your pace. There's no timer to keep up with.")
                feature("pause.circle", "Waits when you go off-script", "Say something that isn't written, and the text stops until you return to it.")
                feature("video", "Records video", "The script sits right under the front camera, so you look at the lens while you read.")
                feature("lock.shield", "Works offline", "Speech is recognised on your iPhone. No account, no uploads, no watermark.")
            }
        } actions: {
            ContinueButton(step: .welcome, title: "Get Started")
        }
    }

    private func feature(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.following)
        }
        .padding(.vertical, 4)
    }
}

struct DemoStep: View {
    @State private var take = 0

    var body: some View {
        StepScaffold(step: .demo, title: "How it works",
                     message: "Watch a short take: the text follows the voice, stops when the speaker goes off-script, and continues when they return.") {
            Bare {
                DemoReel()
                    .id(take)
                    .padding(.vertical, 8)
            }
        } actions: {
            ContinueButton(step: .demo)
            Button("Watch Again", systemImage: "arrow.counterclockwise") { take += 1 }
                .buttonStyle(SecondaryButtonStyle())
        }
    }
}
