import SwiftUI

extension Binding {
    /// True while the optional holds a value; setting it to false clears the value, so a system dismiss resets it.
    func isPresent<T>() -> Binding<Bool> where Value == T? {
        Binding<Bool> {
            wrappedValue != nil
        } set: { isPresented in
            if !isPresented { wrappedValue = nil }
        }
    }
}

extension View {
    /// An alert with an OK button that shows while `message` holds a text.
    func errorAlert(_ title: LocalizedStringKey, message: Binding<String?>) -> some View {
        alert(title, isPresented: message.isPresent(), presenting: message.wrappedValue) { _ in
        } message: {
            Text($0)
        }
    }

    /// Fades the view out at both edges; `top` and `bottom` are the gradient locations (0...1) where the fades end and begin.
    func fadingEdges(top: Double, bottom: Double) -> some View {
        mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: top),
                                   .init(color: .black, location: bottom), .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

/// Progress of the one-time speech model download.
struct ModelDownloadLabel: View {
    let progress: Double

    var body: some View {
        Label {
            Text("Downloading voice model \(progress, format: .percent.precision(.fractionLength(0)))")
        } icon: {
            ProgressView().controlSize(.mini)
        }
    }
}

func openAppSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
}
