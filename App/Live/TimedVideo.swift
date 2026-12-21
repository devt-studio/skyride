// Port of the Joyride STIME v3 picture marker (MIT, see Joyride-License.txt).
// The encoded picture ID lets us reject input based on an old picture.
import Foundation
import WebRTC

enum PictureClock {
    static func ntp() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) + 2_208_988_800_000 }
    static func mark(_ bytes: Data, stamp: Int64, elapsed: UInt64) -> Data? {
        guard bytes.count > 4 && stamp > 0 else { return nil }
        let sample = [UInt8](bytes)
        var cut: Int?
        for i in 0..<(sample.count - 3) where sample[i] == 0 && sample[i+1] == 0 && sample[i+2] == 1 {
            if (1...5).contains(sample[i+3] & 31) {
                cut = i > 0 && sample[i - 1] == 0 ? i - 1 : i
                break
            }
        }
        guard let cut else { return nil }
        // Payload type 5, length 40, UUID and STIME version.
        var payload: [UInt8] = [5,40,118,139,181,139,109,101,71,63,166,141,83,84,73,77,69,3]
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.bigEndian) { payload.append(contentsOf: $0) }
        }
        append(UInt32(truncatingIfNeeded: stamp / 1000))
        append(UInt32((((stamp % 1000) << 32) + 999) / 1000))
        append(elapsed)
        append(Int64.min)
        var encoded = Data(sample.prefix(cut))
        encoded.append(contentsOf: [0,0,0,1,6])
        var zeros = 0
        for byte in payload {
            if zeros == 2 && byte <= 3 { encoded.append(3); zeros = 0 }
            encoded.append(byte)
            zeros = byte == 0 ? zeros + 1 : 0
        }
        encoded.append(0x80)
        encoded.append(contentsOf: sample[cut...])
        return encoded
    }
}

final class TimedFactory: NSObject, RTCVideoEncoderFactory {
    private let base = RTCDefaultVideoEncoderFactory()
    private let lock = NSLock()
    private var pending: Int64?
    private var last: Int64 = 0
    private var completed: ((Int64, Int, Int) -> Void)?
    func prepare(_ stamp: Int64, _ handler: @escaping (Int64, Int, Int) -> Void) throws {
        try lock.withLock {
            guard stamp >= last else { throw LivePeer.Failure.format }
            pending = stamp
            last = stamp
            completed = handler
        }
    }
    func take() -> (Int64, (Int64, Int, Int) -> Void)? {
        lock.withLock {
            guard let stamp = pending, let complete = completed else { return nil }
            pending = nil
            completed = nil
            return (stamp, complete)
        }
    }
    func supportedCodecs() -> [RTCVideoCodecInfo] { base.supportedCodecs().filter { $0.name == "H264" } }
    func createEncoder(_ info: RTCVideoCodecInfo) -> RTCVideoEncoder? {
        guard info.name == "H264", let encoder = base.createEncoder(info) else { return nil }
        return TimedVideo(wrapped: encoder, owner: self)
    }
}

private final class TimedVideo: NSObject, RTCVideoEncoder {
    private let wrapped: RTCVideoEncoder
    private let owner: TimedFactory
    private let lock = NSLock()
    private let start = DispatchTime.now().uptimeNanoseconds
    private var stamps = [Int32: (Int64, (Int64, Int, Int) -> Void)]()
    init(wrapped: RTCVideoEncoder, owner: TimedFactory) { self.wrapped = wrapped; self.owner = owner }
    func setCallback(_ callback: RTCVideoEncoderCallback?) {
        guard let callback else { wrapped.setCallback(nil); return }
        wrapped.setCallback { [weak self] image, info in
            guard let self, let (stamp, complete) = self.lock.withLock({ self.stamps.removeValue(forKey: Int32(bitPattern: image.timeStamp)) }),
                  let marked = PictureClock.mark(image.buffer, stamp: stamp,
                                     elapsed: (DispatchTime.now().uptimeNanoseconds - self.start) / 1000)
            else { return false }
            image.buffer = marked
            let accepted = callback(image, info)
            if accepted { complete(stamp, Int(image.encodedWidth), Int(image.encodedHeight)) }
            return accepted
        }
    }
    func encode(_ frame: RTCVideoFrame, codecSpecificInfo: RTCCodecSpecificInfo?, frameTypes: [NSNumber]) -> Int {
        guard let pair = owner.take() else { return 0 }
        lock.withLock {
            if stamps.count > 16 { stamps.removeAll() }
            stamps[frame.timeStamp] = pair
        }
        return wrapped.encode(frame, codecSpecificInfo: codecSpecificInfo, frameTypes: frameTypes)
    }
    func startEncode(with settings: RTCVideoEncoderSettings, numberOfCores: Int32) -> Int {
        wrapped.startEncode(with: settings, numberOfCores: numberOfCores)
    }
    func release() -> Int { wrapped.release() }
    func setBitrate(_ bitrateKbit: UInt32, framerate: UInt32) -> Int32 {
        wrapped.setBitrate(bitrateKbit, framerate: framerate)
    }
    func implementationName() -> String { wrapped.implementationName() }
    func scalingSettings() -> RTCVideoEncoderQpThresholds? { nil }
    var resolutionAlignment: Int { wrapped.resolutionAlignment }
    var applyAlignmentToAllSimulcastLayers: Bool { wrapped.applyAlignmentToAllSimulcastLayers }
    var supportsNativeHandle: Bool { wrapped.supportsNativeHandle }
}
