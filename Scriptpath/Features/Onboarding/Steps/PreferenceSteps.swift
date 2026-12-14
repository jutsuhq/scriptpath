import SwiftUI

struct LanguageStep: View {
    @State private var store = VoiceLanguageStore()

    var body: some View {
        @Bindable var store = store
        StepScaffold(step: .language, title: "Voice languages",
                     message: "Each language needs a speech model on your iPhone. Download yours now so your first recording starts without waiting.") {
            if store.isLoading {
                Section { ProgressView().frame(maxWidth: .infinity) }
            } else if store.catalog.all.isEmpty {
                Section {
                    Label("This iPhone can't recognise speech on device. Speed and Manual scrolling still work.", systemImage: "waveform.slash")
                }
            } else {
                Section {
                    ForEach(store.preferred, id: \.self) { VoiceLanguageRow(locale: $0, store: store) }
                    NavigationLink {
                        VoiceLanguagesView()
                    } label: {
                        Label("All Languages", systemImage: "globe")
                    }
                } header: {
                    Text("Your iPhone's Languages")
                } footer: {
                    Text("Scriptpath detects each script's language from its text.")
                }
            }
        } actions: {
            ContinueButton(step: .language)
        }
        .errorAlert("Download Failed", message: $store.failure)
        .task { await store.load() }
    }
}

struct ScrollingStep: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        StepScaffold(step: .scrolling, title: "Scrolling",
                     message: "Voice works best. In a loud room or with music playing, use Speed or Manual.") {
            Section {
                ScrollModePicker(mode: $model.settings.mode)
            }
            Section {
                ReadingSpeedRow()
            } footer: {
                Text("Used by Speed scrolling and to estimate script length. Most people speak at 130–160 words per minute on camera.")
            }
        } actions: {
            ContinueButton(step: .scrolling)
        }
    }
}

struct DisplayStep: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        StepScaffold(step: .display, title: "Text size",
                     message: "The preview matches the recording screen. Larger text is easier to read from arm's length.") {
            Bare {
                PrompterMiniature(settings: model.settings)
            }
            DisplaySettingsSection(showsMirror: false)
            Section {
                Toggle("Mirror Text", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                       isOn: $model.settings.mirrored)
                    .tint(Theme.following)
            } footer: {
                Text("Turn on if you read through the glass of a teleprompter rig.")
            }
        } actions: {
            ContinueButton(step: .display)
        }
    }
}
