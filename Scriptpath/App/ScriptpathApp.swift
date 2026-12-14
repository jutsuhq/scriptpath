import SwiftUI

enum AppStorageKey {
    static let hasOnboarded = "hasOnboarded"
}

@main
struct ScriptpathApp: App {
    @State private var model = AppModel()
    @State private var language = AppLanguage.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.layoutDirection)
                .preferredColorScheme(.dark)
                .tint(.white)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.savePending() }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(AppStorageKey.hasOnboarded) private var hasOnboarded = false
    @State private var path: [UUID] = []

    var body: some View {
        if hasOnboarded {
            NavigationStack(path: $path) {
                LibraryView(path: $path)
                    .navigationDestination(for: UUID.self) { id in
                        ScriptView(scriptID: id)
                    }
            }
            .task { await prepare() }
        } else {
            OnboardingView { scriptID in
                hasOnboarded = true
                if let scriptID { path = [scriptID] }
            }
        }
    }

    private func prepare() async {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-demo") {
            model.loadDemo()
            if let screen = ProcessInfo.processInfo.environment["SCREEN"], screen != "library", !screen.hasPrefix("settings"), let first = model.scripts.first {
                path = [first.id]
            }
            return
        }
        #endif
        await model.load()
        TakeExporter.removeSharedCopies()
    }
}
