import AVFoundation
import SwiftUI

/// Live camera preview, mirrored like a mirror and kept upright as the interface rotates.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    /// Nil until the capture session is configured.
    let camera: AVCaptureDevice?

    final class PreviewView: UIView {
        override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        // swiftlint:disable:next force_cast
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer } // layerClass makes it one
        private var rotation: AVCaptureDevice.RotationCoordinator?
        private var observation: NSKeyValueObservation?

        func follow(_ camera: AVCaptureDevice) {
            guard rotation == nil else { return }
            let rotation = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: previewLayer)
            // KVO can fire off the main thread, so the handler must not be main-actor isolated.
            observation = rotation.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { @Sendable [weak self] coordinator, _ in
                let angle = coordinator.videoRotationAngleForHorizonLevelPreview
                Task { @MainActor in
                    guard let connection = self?.previewLayer.connection, connection.isVideoRotationAngleSupported(angle) else { return }
                    connection.videoRotationAngle = angle
                }
            }
            self.rotation = rotation
        }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        if let camera { uiView.follow(camera) }
    }
}
