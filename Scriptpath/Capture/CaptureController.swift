@preconcurrency import AVFoundation

/// Front camera and microphone in one capture session; while recording, buffers go to the writer
/// and audio also goes to the speech feed, so the microphone has a single owner.
///
/// Session setup runs on `sessionQueue`, sample buffers and the writer on `dataQueue`.
nonisolated final class CaptureController: NSObject, @unchecked Sendable {
    enum SetupError: LocalizedError {
        case cameraDenied, microphoneDenied, unavailable

        var errorDescription: String? {
            switch self {
            case .cameraDenied: String(localized: "Camera access is off")
            case .microphoneDenied: String(localized: "Microphone access is off")
            case .unavailable: String(localized: "The front camera isn't available")
            }
        }
    }

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "capture.session")
    private let dataQueue = DispatchQueue(label: "capture.data", qos: .userInitiated)
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    /// Set once on `sessionQueue` before the session runs, read-only afterwards.
    private(set) var camera: AVCaptureDevice?
    // dataQueue only
    private var writer: TakeWriter?
    private var feed: AudioFeed?

    static var isCameraAvailable: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil
    }

    static func requestAccess() async throws {
        guard await AVCaptureDevice.requestAccess(for: .video) else { throw SetupError.cameraDenied }
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw SetupError.microphoneDenied }
    }

    func configure(quality: VideoQuality) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async { [self] in
                do {
                    try configureOnQueue(quality: quality)
                    session.startRunning()
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func configureOnQueue(quality: VideoQuality) throws {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let microphone = AVCaptureDevice.default(for: .audio) else { throw SetupError.unavailable }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.automaticallyConfiguresApplicationAudioSession = true

        let preset: AVCaptureSession.Preset = quality == .uhd4K && camera.supportsSessionPreset(.hd4K3840x2160) ? .hd4K3840x2160 : .hd1920x1080
        session.sessionPreset = preset

        let videoInput = try AVCaptureDeviceInput(device: camera)
        let audioInput = try AVCaptureDeviceInput(device: microphone)
        guard session.canAddInput(videoInput), session.canAddInput(audioInput) else { throw SetupError.unavailable }
        session.addInput(videoInput)
        session.addInput(audioInput)

        videoOutput.alwaysDiscardsLateVideoFrames = false
        videoOutput.setSampleBufferDelegate(self, queue: dataQueue)
        audioOutput.setSampleBufferDelegate(self, queue: dataQueue)
        guard session.canAddOutput(videoOutput), session.canAddOutput(audioOutput) else { throw SetupError.unavailable }
        session.addOutput(videoOutput)
        session.addOutput(audioOutput)

        if let connection = videoOutput.connection(with: .video) {
            // The file is saved the way others see you; only the preview is mirrored.
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
            // Portrait frames from the camera save TakeWriter turning each one; it copes either way.
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
        }
        self.camera = camera
        try camera.lockForConfiguration()
        camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
        camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
        camera.unlockForConfiguration()
    }

    func stopSession() {
        sessionQueue.async { [self] in session.stopRunning() }
    }

    func startRecording(to url: URL, feed: AudioFeed?) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            dataQueue.async { [self] in
                do {
                    let codec: AVVideoCodecType = videoOutput.availableVideoCodecTypes.contains(.hevc) ? .hevc : .h264
                    writer = try TakeWriter(url: url, codec: codec,
                                            recommendedVideoSettings: videoOutput.recommendedVideoSettings(forVideoCodecType: codec, assetWriterOutputFileType: .mov),
                                            audioSettings: audioOutput.recommendedAudioSettingsForAssetWriter(writingTo: .mov))
                    self.feed = feed
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Finishes the file; returns its duration in seconds, or nil when nothing was written.
    func stopRecording() async -> TimeInterval? {
        let writer: TakeWriter? = await withCheckedContinuation { continuation in
            dataQueue.async { [self] in
                let current = self.writer
                self.writer = nil
                self.feed = nil
                continuation.resume(returning: current)
            }
        }
        return await writer?.finish()
    }
}

// The class being nonisolated doesn't carry over to extensions, which default to the main actor;
// AVFoundation calls these on `dataQueue`, where a main-actor method traps.
nonisolated extension CaptureController: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let writer else { return }
        if output === videoOutput {
            writer.appendVideo(sampleBuffer)
        } else {
            writer.appendAudio(sampleBuffer)
            if let start = writer.startTime { feed?.append(sampleBuffer, origin: start) }
        }
    }
}
