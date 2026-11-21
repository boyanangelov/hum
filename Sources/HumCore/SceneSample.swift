import Foundation
import AVFoundation

/// A looping stereo recording held as 16-bit PCM, played by a nature scene.
/// The shipped file is pre-processed so its end cross-fades into its start.
public struct SceneSample: Sendable {
    public let left: [Int16]
    public let right: [Int16]
    public let rate: Double

    public static func load(url: URL) -> SceneSample? {
        guard let file = try? AVAudioFile(forReading: url, commonFormat: .pcmFormatInt16, interleaved: false),
              file.length > 1, file.length < 1 << 28,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil,
              let data = buffer.int16ChannelData else { return nil }
        let n = Int(buffer.frameLength)
        let l = Array(UnsafeBufferPointer(start: data[0], count: n))
        let r = buffer.format.channelCount > 1 ? Array(UnsafeBufferPointer(start: data[1], count: n)) : l
        return SceneSample(left: l, right: r, rate: file.processingFormat.sampleRate)
    }
}
