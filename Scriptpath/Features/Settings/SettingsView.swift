import ScriptCore
import SwiftUI
import StoreKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview
    @AppStorage(AppStorageKey.hasOnboarded) private var hasOnboarded = true
    @State private var confirmingReset = false
    @State private var path: [Page] = []

    @State private var language = AppLanguage.shared

    enum Page: Hashable { case display, languages, appLanguage, storage }

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $path) {
            Form {
                Section("Scrolling") {
                    ScrollModePicker(mode: $model.settings.mode)
                }

                Section {
                    ReadingSpeedRow()
                    NavigationLink(value: Page.languages) {
                        Label("Voice Languages", systemImage: "globe")
                    }
                } footer: {
                    Text("Used by Speed scrolling and to estimate script length.")
                }

                Section("Display") {
                    NavigationLink(value: Page.display) {
                        LabeledContent {
                            Text("\(Int(model.settings.textSize)) pt").monospacedDigit()
                        } label: {
                            Label("Text and Column", systemImage: "textformat.size")
                        }
                    }
                    Toggle("Mirror Text", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                           isOn: $model.settings.mirrored)
                        .tint(Theme.following)
                }

                RecordingOptionsSection()

                Section {
                    NavigationLink(value: Page.appLanguage) {
                        LabeledContent {
                            Text(verbatim: language.override.map(language.name) ?? String(localized: "Automatic"))
                        } label: {
                            Label("App Language", systemImage: "character.bubble")
                        }
                    }
                    NavigationLink(value: Page.storage) {
                        Label("Storage", systemImage: "internaldrive")
                    }
                }

                Section {
                    Button("Rate Scriptpath", systemImage: "star") { rate() }
                    Link(destination: AppLinks.supportEmail(subject: "Scriptpath \(Self.version)")) {
                        Label("Help and Feedback", systemImage: "envelope")
                    }
                    Link(destination: AppLinks.privacy) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                    Link(destination: AppLinks.terms) {
                        Label("Terms of Use", systemImage: "doc.text")
                    }
                }
                .foregroundStyle(.primary)

                Section {
                    Button("Show Introduction") {
                        dismiss()
                        hasOnboarded = false
                    }
                    Button("Reset Settings", role: .destructive) { confirmingReset = true }
                } footer: {
                    Text(verbatim: "Scriptpath \(Self.version)")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 24)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .display: DisplaySettingsPage()
                case .languages: VoiceLanguagesView()
                case .appLanguage: AppLanguageView()
                case .storage: StorageView()
                }
            }
            #if DEBUG
            .task {
                switch ProcessInfo.processInfo.environment["SCREEN"] {
                case "settings-display": path = [.display]
                case "settings-languages": path = [.languages]
                case "settings-app-language": path = [.appLanguage]
                case "settings-storage": path = [.storage]
                default: break
                }
            }
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Reset all settings?", isPresented: $confirmingReset, titleVisibility: .visible) {
                Button("Reset Settings", role: .destructive) { model.settings = PrompterSettings() }
            } message: {
                Text("Your scripts and takes aren't affected.")
            }
        }
    }

    private func rate() {
        if let review = AppLinks.writeReview {
            openURL(review)
        } else {
            requestReview()
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
