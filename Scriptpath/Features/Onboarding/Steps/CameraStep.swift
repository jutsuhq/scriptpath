import AVFoundation
import SwiftUI

struct CameraStep: View {
    @State private var status = AVCaptureDevice.authorizationStatus(for: .video)
    @Environment(OnboardingFlow.self) private var flow

    var body: some View {
        StepScaffold(step: .camera, title: "Camera",
                     message: "Scriptpath films you with the front camera while the script sits under it. Videos stay on your iPhone until you share them.") {
            Section {
                LabeledContent {
                    Text(statusText)
                } label: {
                    Label("Camera", systemImage: "camera")
                }
            } footer: {
                if status == .denied || status == .restricted {
                    Text("Without the camera, Scriptpath works as a teleprompter only. You can allow it later in Settings.")
                }
            }
            RecordingOptionsSection()
        } actions: {
            switch status {
            case .notDetermined:
                Button("Allow Camera", systemImage: "camera.fill") {
                    Task {
                        try? await CaptureController.requestAccess()
                        status = AVCaptureDevice.authorizationStatus(for: .video)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("Not Now") { flow.advance(from: .camera) }
                    .buttonStyle(SecondaryButtonStyle())
            case .authorized:
                ContinueButton(step: .camera)
            default:
                ContinueButton(step: .camera)
                Button("Open Settings", action: openAppSettings)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private var statusText: LocalizedStringKey {
        switch status {
        case .authorized: "Allowed"
        case .notDetermined: "Not set up"
        default: "Off"
        }
    }
}
