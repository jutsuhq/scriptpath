import SwiftUI

struct ReadyStep: View {
    @Environment(AppModel.self) private var model
    @Environment(OnboardingFlow.self) private var flow

    var body: some View {
        StepScaffold(step: .ready, title: "You're all set",
                     message: "Record a short practice script that shows how scripts work, or write your own.") {
            Section {
                LabeledContent("Scrolling", value: model.settings.mode.title)
                LabeledContent("Text Size", value: "\(Int(model.settings.textSize)) pt")
                LabeledContent("Mirror Text", value: onOff(model.settings.mirrored))
                LabeledContent("3-Second Countdown", value: onOff(model.settings.countdown))
            } header: {
                Text("Your Setup")
            } footer: {
                Text("You can change these in Settings. The introduction is there too.")
            }
        } actions: {
            Button("Open Practice Script") {
                flow.finish(model.createScript(title: DemoScripts.practiceTitle, body: DemoScripts.practice).id)
            }
            .buttonStyle(PrimaryButtonStyle())
            Button("Write My Own") { flow.finish(model.createScript().id) }
                .buttonStyle(SecondaryButtonStyle())
            if UIPasteboard.general.hasStrings {
                Button("Paste from Clipboard") {
                    if let script = model.createScriptFromClipboard() { flow.finish(script.id) }
                }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func onOff(_ value: Bool) -> String {
        value ? String(localized: "On") : String(localized: "Off")
    }
}
