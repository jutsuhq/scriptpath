import AVFoundation
import Speech
import Synchronization

/// Converts microphone audio to the analyzer's format, stamps it with its time and measures its level.
///
/// `append` is called from one serial audio queue (the capture output or the engine tap), which is
/// the only place the converter and `end` are touched; level and time are read through mutexes.
nonisolated final class AudioFeed: @unchecked Sendable {
    let inputs: AsyncStream<AnalyzerInput>
    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private let targetFormat: AVAudioFormat
    private var converter: AVAudioConverter?
    private var end: TimeInterval = 0
    private let levelStorage = Mutex<Float>(0)
    private let timeStorage = Mutex<TimeInterval>(0)

    init(targetFormat: AVAudioFormat) {
        self.targetFormat = targetFormat
        (inputs, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self, bufferingPolicy: .bufferingNewest(64))
    }

    var level: Float { levelStorage.withLock { $0 } }
    /// End of the audio fed so far, on the timeline the recogniser reports word times in.
    var audioTime: TimeInterval { timeStorage.withLock { $0 } }

    /// `origin` becomes zero on the recogniser's timeline: the take's start, so word times are
    /// video times, and a dropped buffer leaves a gap instead of shifting every word after it.
    func append(_ sampleBuffer: CMSampleBuffer, origin: CMTime) {
        // Audio from before the first frame isn't in the movie, as in `TakeWriter`; fed at zero, it
        // would push every later word time back by its length.
        guard sampleBuffer.presentationTimeStamp >= origin, let description = sampleBuffer.formatDescription else { return }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        let frames = AVAudioFrameCount(sampleBuffer.numSamples)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
        buffer.frameLength = frames
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(sampleBuffer, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList)
        guard status == noErr else { return }
        append(buffer, at: (sampleBuffer.presentationTimeStamp - origin).seconds)
    }

    /// Without a time the buffer follows the previous one.
    func append(_ buffer: AVAudioPCMBuffer, at time: TimeInterval? = nil) {
        guard let converted = convert(buffer) else { return }
        measure(converted)
        // Resampling shifts buffer edges by a few frames; the timeline must never step back.
        let start = max(time ?? end, end)
        end = start + Double(converted.frameLength) / targetFormat.sampleRate
        timeStorage.withLock { [end] in $0 = end }
        let stamp = CMTime(seconds: start, preferredTimescale: CMTimeScale(targetFormat.sampleRate))
        continuation.yield(AnalyzerInput(buffer: converted, bufferStartTime: stamp))
    }

    func finish() {
        continuation.finish()
    }

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if buffer.format == targetFormat { return buffer }
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: targetFormat)
            converter?.primeMethod = .none
        }
        guard let converter else { return nil }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return nil }
        var consumed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, inputStatus in
            if consumed {
                inputStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            inputStatus.pointee = .haveData
            return buffer
        }
        return error == nil && output.frameLength > 0 ? output : nil
    }

    /// RMS mapped from roughly -50…-10 dBFS to 0…1, the range a speaking voice covers.
    private func measure(_ buffer: AVAudioPCMBuffer) {
        let frames = Int(buffer.frameLength)
        var sum: Float = 0
        if let samples = buffer.floatChannelData?[0] {
            for index in 0..<frames { sum += samples[index] * samples[index] }
        } else if let samples = buffer.int16ChannelData?[0] {
            for index in 0..<frames {
                let value = Float(samples[index]) / Float(Int16.max)
                sum += value * value
            }
        }
        let rms = (sum / Float(max(frames, 1))).squareRoot()
        let decibels = 20 * log10(max(rms, 1e-6))
        let level = min(1, max(0, (decibels + 50) / 40))
        levelStorage.withLock { $0 = level }
    }
}
