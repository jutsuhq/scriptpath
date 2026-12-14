import ScriptCore
import SwiftUI

struct ReadingSpeedRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        LabeledContent("Reading Speed") {
            Stepper(value: $model.settings.wordsPerMinute, in: PaceModel.wordsPerMinuteRange, step: 10) {
                Text("\(Int(model.settings.wordsPerMinute)) wpm").monospacedDigit()
            }
        }
    }
}

struct RecordingOptionsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section {
            Picker("Quality", systemImage: "camera", selection: $model.settings.quality) {
                ForEach(VideoQuality.allCases) { Text($0.title).tag($0) }
            }
            Toggle("3-Second Countdown", systemImage: "timer", isOn: $model.settings.countdown)
                .tint(Theme.following)
            Toggle("Trim Silence", systemImage: "scissors", isOn: $model.settings.autoTrim)
                .tint(Theme.following)
        } header: {
            Text("Recording")
        } footer: {
            Text("Removes the silence before your first word and after your last. You can adjust it on each take.")
        }
    }
}

/// Voice, Speed and Manual as an inline list, in Settings and onboarding.
struct ScrollModePicker: View {
    @Binding var mode: ScrollMode
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Picker("Scrolling", selection: $mode) {
            ForEach(ScrollMode.allCases) { mode in
                let text = VStack(alignment: .leading, spacing: 2) {
                    Text(mode.title)
                    Text(mode.detail).font(.footnote).foregroundStyle(.secondary)
                }
                Group {
                    // At accessibility sizes a list row stacks the icon over the text, so the icon is dropped.
                    if typeSize.isAccessibilitySize {
                        text
                    } else {
                        Label { text } icon: { Image(systemName: mode.symbol) }
                    }
                }
                .tag(mode)
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }
}

/// Text size, column and mirror: the same controls in Settings and over the camera.
struct DisplaySettingsSection: View {
    @Environment(AppModel.self) private var model
    var showsMirror = true

    var body: some View {
        @Bindable var model = model
        Section {
            slider("Text Size", value: $model.settings.textSize, in: 20...56, format: { "\(Int($0)) pt" })
            slider("Column Width", value: $model.settings.columnWidth, in: 0.5...1, format: percent)
            slider("Column Height", value: $model.settings.columnHeight, in: 0.25...0.7, format: percent)
            slider("Text Background", value: $model.settings.backdropOpacity, in: 0...0.9, format: percent)
            if showsMirror {
                Toggle("Mirror Text", isOn: $model.settings.mirrored)
                    .tint(Theme.following)
            }
        }
    }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }

    private func slider(_ title: LocalizedStringKey, value: Binding<Double>, in range: ClosedRange<Double>, format: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title, value: format(value.wrappedValue))
                .monospacedDigit()
            Slider(value: value, in: range) { Text(title) }
        }
    }
}

struct DisplaySettingsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                PrompterMiniature(settings: model.settings)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
            DisplaySettingsSection(showsMirror: false)
            Section {
                Button("Restore Defaults") {
                    let defaults = PrompterSettings()
                    model.settings.textSize = defaults.textSize
                    model.settings.columnWidth = defaults.columnWidth
                    model.settings.columnHeight = defaults.columnHeight
                    model.settings.backdropOpacity = defaults.backdropOpacity
                }
            }
        }
        .navigationTitle("Text and Column")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrompterMiniature: View {
    let settings: PrompterSettings
    @ScaledMetric(relativeTo: .body) private var height = 340.0

    // note: proportions of a 6.3" iPhone; the real column follows the device it runs on.
    private let screen = CGSize(width: 402, height: 874)

    var body: some View {
        let scale = height / screen.height
        let width = screen.width * scale
        ZStack(alignment: .top) {
            Image(.demoCreator)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .accessibilityHidden(true)
            // A scaled copy of the user's chosen point size, not UI text.
            Text("Look at the lens, not at the words. Short sentences win. Pause here, then keep going.")
                .font(.system(size: settings.textSize * scale, weight: .semibold))
                .foregroundStyle(.white)
                .lineSpacing(settings.textSize * scale * 0.12)
                .padding(16 * scale)
                .frame(width: width * settings.columnWidth, height: height * settings.columnHeight, alignment: .topLeading)
                .clipped()
                .scaleEffect(x: settings.mirrored ? -1 : 1)
                .background(.black.opacity(settings.backdropOpacity), in: .rect(cornerRadius: 24 * scale))
                .padding(.top, 20)
            Capsule()
                .fill(.black)
                .frame(width: width * 0.3, height: 9)
                .padding(.top, 6)
        }
        .frame(width: width, height: height)
        .clipShape(.rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.18), lineWidth: 1) }
        .animation(.smooth(duration: 0.15), value: settings)
        .accessibilityElement()
        .accessibilityLabel("Preview of the text column")
    }
}

struct DisplaySettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form { DisplaySettingsSection() }
                .navigationTitle("Display")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}
