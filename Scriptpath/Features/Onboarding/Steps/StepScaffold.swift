import SwiftUI

struct StepScaffold<Content: View, Actions: View>: View {
    let step: OnboardingStep
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions
    @Environment(OnboardingFlow.self) private var flow
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(message)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 4, trailing: 4))
            }
            content
        }
        .safeAreaBar(edge: .bottom) {
            // In landscape a stacked bar would cover most of the short screen.
            let layout = verticalSizeClass == .compact ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 4))
            layout { actions }
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { StepProgress(step: step) }
            if step != .ready {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Skip") { flow.finish(nil) }
                        .accessibilityHint("Finishes setup with the default settings")
                }
            }
        }
    }
}

struct StepProgress: View {
    let step: OnboardingStep

    var body: some View {
        HStack(spacing: 4) {
            ForEach(OnboardingStep.allCases, id: \.self) { item in
                Capsule()
                    .fill(item.rawValue <= step.rawValue ? Color.primary : Color.primary.opacity(0.2))
                    .frame(width: 14, height: 4)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count)")
    }
}

struct Bare<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Section {
            content
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
    }
}

struct ContinueButton: View {
    let step: OnboardingStep
    var title: LocalizedStringKey = "Continue"
    @Environment(OnboardingFlow.self) private var flow

    var body: some View {
        Button(title) { flow.advance(from: step) }
            .buttonStyle(PrimaryButtonStyle())
    }
}
