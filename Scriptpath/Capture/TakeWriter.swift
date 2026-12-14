import AVFoundation
import VideoToolbox

/// Writes one take as a fragmented QuickTime movie, so a crash keeps everything up to the last fragment.
/// Used only on the capture data queue.
///
/// Takes are always portrait, the 9:16 shape short-video apps expect. The file's size comes from the
/// first frame itself: a landscape frame is turned a quarter counter-clockwise, which is upright for the
/// unmirrored front camera held in portrait (a clockwise turn showed takes upside down on device), so
/// neither a rotation tag nor the capture connection's rotation has to be trusted.
nonisolated final class TakeWriter: @unchecked Sendable {
    private let writer: AVAssetWriter
    private let codec: AVVideoCodecType
    private let recommendedVideoSettings: [String: Any]?
    private let audioInput: AVAssetWriterInput
    private var videoInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var rotation: VTPixelRotationSession?
    /// Source time of the take's first frame; nil until it starts.
    private(set) var startTime: CMTime?
    private var lastTime: CMTime = .zero

    init(url: URL, codec: AVVideoCodecType, recommendedVideoSettings: [String: Any]?, audioSettings: [String: Any]?) throws {
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)
        self.codec = codec
        self.recommendedVideoSettings = recommendedVideoSettings
        // Settings come unmodified from the capture output: an edited dictionary can raise an
        // Objective-C exception here that Swift cannot catch.
        guard let audioSettings else { throw CocoaError(.featureUnsupported) }
        audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        audioInput.expectsMediaDataInRealTime = true
        guard writer.canAdd(audioInput) else { throw CocoaError(.featureUnsupported) }
        writer.add(audioInput)
    }

    func appendVideo(_ buffer: CMSampleBuffer) {
        guard let pixels = buffer.imageBuffer else { return }
        let time = buffer.presentationTimeStamp
        if startTime == nil {
            // After a failed start the status is .failed; a second startWriting() raises an
            // Objective-C exception, so only an untouched writer may start.
            guard writer.status == .unknown, start(fitting: pixels) else { return }
            writer.startSession(atSourceTime: time)
            startTime = time
        }
        guard writer.status == .writing, let videoInput, let adaptor, videoInput.isReadyForMoreMediaData else { return }
        let frame: CVPixelBuffer
        if let rotation {
            guard let turned = rotated(pixels, with: rotation, from: adaptor.pixelBufferPool) else { return }
            frame = turned
        } else {
            frame = pixels
        }
        if adaptor.append(frame, withPresentationTime: time) { lastTime = time }
    }

    func appendAudio(_ buffer: CMSampleBuffer) {
        guard let startTime, buffer.presentationTimeStamp >= startTime,
              writer.status == .writing, audioInput.isReadyForMoreMediaData else { return }
        audioInput.append(buffer)
    }

    func finish() async -> TimeInterval? {
        defer { if let rotation { VTPixelRotationSessionInvalidate(rotation) } }
        guard let startTime, writer.status == .writing else {
            if writer.status == .writing { writer.cancelWriting() }
            return nil
        }
        videoInput?.markAsFinished()
        audioInput.markAsFinished()
        await writer.finishWriting()
        return writer.status == .completed ? (lastTime - startTime).seconds : nil
    }

    private func start(fitting pixels: CVPixelBuffer) -> Bool {
        var width = CVPixelBufferGetWidth(pixels)
        var height = CVPixelBufferGetHeight(pixels)
        if width > height {
            var session: VTPixelRotationSession?
            guard VTPixelRotationSessionCreate(nil, &session) == noErr, let session else { return false }
            VTSessionSetProperty(session, key: kVTPixelRotationPropertyKey_Rotation, value: kVTRotation_CCW90)
            rotation = session
            swap(&width, &height)
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings(width: width, height: height))
        input.expectsMediaDataInRealTime = true
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: CVPixelBufferGetPixelFormatType(pixels),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()
        ])
        guard writer.canAdd(input) else { return false }
        writer.add(input)
        videoInput = input
        self.adaptor = adaptor
        return writer.startWriting()
    }

    /// The capture output's own settings when their size matches the frame; otherwise a fresh
    /// dictionary, which is safe where an edited copy of theirs is not.
    private func videoSettings(width: Int, height: Int) -> [String: Any] {
        if let recommended = recommendedVideoSettings,
           recommended[AVVideoWidthKey] as? Int == width, recommended[AVVideoHeightKey] as? Int == height {
            return recommended
        }
        // About 10 Mbit/s at 1080×1920 and 40 at 4K, close to what the Camera app writes.
        return [AVVideoCodecKey: codec, AVVideoWidthKey: width, AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: width * height * 5]]
    }

    private func rotated(_ pixels: CVPixelBuffer, with session: VTPixelRotationSession, from pool: CVPixelBufferPool?) -> CVPixelBuffer? {
        var turned: CVPixelBuffer?
        guard let pool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &turned) == kCVReturnSuccess, let turned,
              VTPixelRotationSessionRotateImage(session, pixels, turned) == noErr else { return nil }
        CVBufferPropagateAttachments(pixels, turned)
        return turned
    }
}
