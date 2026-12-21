import Foundation
import WebRTC
import CoreVideo
import CoreImage

/// WebRTC media and ordered events. No account data is sent over this channel.
@MainActor
final class LivePeer: NSObject, RTCDataChannelDelegate {
    enum Failure: Error { case transport, format, stopped }
    private static let ssl: Void = { RTCInitializeSSL() }()
    private let encoder = TimedFactory()
    private var factory: RTCPeerConnectionFactory!
    private(set) var peer: RTCPeerConnection!
    private var events: RTCDataChannel!
    private var mic: RTCAudioTrack?
    private var source: RTCVideoSource?
    private var camera: RTCVideoCapturer?
    private var screen: RTCVideoTrack?
    private var render = CIContext(options: [.cacheIntermediates: false])
    private(set) var stopped = false
    var onData: ((Data) -> Void)?
    var onPicture: ((Int64, Int, Int) -> Void)?
    private var encodedStamp: Int64?
    var onClosed: (() -> Void)?
    var open: Bool { !stopped && events.readyState == .open }
    init(microphone: Bool, receiver: Bool = false) throws {
        super.init()
        let config = RTCConfiguration()
        config.sdpSemantics = .unifiedPlan
        config.bundlePolicy = .maxBundle
        config.tcpCandidatePolicy = .disabled
        _ = Self.ssl
        let factory = RTCPeerConnectionFactory(encoderFactory: encoder, decoderFactory: RTCDefaultVideoDecoderFactory())
        self.factory = factory
        guard let pc = factory.peerConnection(with: config, constraints: Self.empty(), delegate: nil)
        else { throw Failure.transport }
        peer = pc
        if !receiver {
            if microphone {
                #if os(iOS)
                RTCAudioSession.sharedInstance().useManualAudio = true
                RTCAudioSession.sharedInstance().isAudioEnabled = false
                #endif
                let track = factory.audioTrack(withTrackId: "mic")
                track.isEnabled = false
                self.mic = track
                guard pc.addTransceiver(with: track) != nil else { throw Failure.transport }
            }
            let picture = factory.videoSource(forScreenCast: true)
            self.source = picture
            camera = RTCVideoCapturer(delegate: picture)
            let screen = factory.videoTrack(with: picture, trackId: "screen")
            self.screen = screen
            let spec = RTCRtpTransceiverInit()
            spec.direction = .sendOnly
            guard pc.addTransceiver(with: screen, init: spec) != nil else { throw Failure.transport }
        }
        let options = RTCDataChannelConfiguration()
        options.channelId = 0
        options.isNegotiated = true
        options.isOrdered = true
        guard let channel = pc.dataChannel(forLabel: "", configuration: options) else { throw Failure.transport }
        events = channel
        channel.delegate = self
    }
    private static func empty() -> RTCMediaConstraints {
        RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
    }
    func microphone(_ active: Bool, muted: Bool = false) {
        guard !stopped && mic != nil else { return }
        // Keep remote speech audible when the user silences their outgoing track.
        mic?.isEnabled = active && !muted
        #if os(iOS)
        RTCAudioSession.sharedInstance().isAudioEnabled = active
        #endif
    }

    func description(offer: Bool) async throws -> String {
        guard !stopped else { throw Failure.stopped }
        let local: RTCSessionDescription
        if offer { local = try await peer.offer(for: Self.empty()) }
        else { local = try await peer.answer(for: Self.empty()) }
        try await peer.setLocalDescription(local)
        let until = ContinuousClock.now.advanced(by: .seconds(5))
        while !stopped && peer.iceGatheringState != .complete && .now < until {
            try await Task.sleep(for: .milliseconds(30))
        }
        guard !stopped, peer.iceGatheringState == .complete, let sdp = peer.localDescription?.sdp,
              sdp.contains("m=video"), sdp.contains("m=application"),
              mic == nil || sdp.contains("m=audio") else { throw Failure.transport }
        return sdp
    }

    func setRemote(_ sdp: String, offer: Bool = false) async throws {
        guard !stopped, sdp.hasPrefix("v=0"), sdp.utf8.count < 131_072 else { throw Failure.format }
        try await peer.setRemoteDescription(RTCSessionDescription(type: offer ? .offer : .answer, sdp: sdp))
    }
    func send(_ data: Data) throws {
        guard open, data.count <= 65_536, events.bufferedAmount < 262_144,
              events.sendData(RTCDataBuffer(data: data, isBinary: false)) else { throw Failure.transport }
    }

    /// Frames are supplied only after session.created and a final local app check.
    func transmit(_ data: Data, stamp: Int64, allowed: () -> Bool = { true }) async throws {
        for _ in 0..<(encodedStamp == nil ? 70 : 20) {
            try Task.checkCancellation()
            if encodedStamp == stamp { return }
            guard allowed() else { return }
            _ = try frame(data, stamp: stamp)
            try await Task.sleep(for: .milliseconds(100))
        }
        guard encodedStamp == stamp else { throw Failure.transport }
    }

    private func frame(_ data: Data, stamp: Int64) throws -> (width: Int, height: Int) {
        guard open, let source, let camera, let image = CIImage(data: data),
              image.extent.width >= 32 && image.extent.height >= 32,
              max(image.extent.width, image.extent.height) <= 4096 else { throw Failure.format }
        let w = Int(image.extent.width) & ~1, h = Int(image.extent.height) & ~1
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
        var result: CVPixelBuffer?
        guard CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, attributes, &result) == kCVReturnSuccess,
              let buffer = result else { throw Failure.format }
        render.render(image, to: buffer)
        let video = RTCVideoFrame(buffer: RTCCVPixelBuffer(pixelBuffer: buffer), rotation: ._0,
                                  timeStampNs: Int64(DispatchTime.now().uptimeNanoseconds))
        try encoder.prepare(stamp) { [weak self] id, width, height in
            DispatchQueue.main.async {
                guard let self, !self.stopped, id > (self.encodedStamp ?? 0) else { return }
                self.encodedStamp = id
                self.onPicture?(id, width, height)
            }
        }
        source.capturer(camera, didCapture: video)
        return (w, h)
    }

    func close() {
        guard !stopped else { return }
        microphone(false)
        stopped = true
        onData = nil
        onPicture = nil
        onClosed = nil
        events?.delegate = nil
        events?.close()
        screen?.isEnabled = false
        peer?.close()
        if mic != nil {
            #if os(iOS)
            RTCAudioSession.sharedInstance().useManualAudio = false
            #endif
        }
        mic = nil
        screen = nil
        camera = nil
        source = nil
    }
    nonisolated func dataChannelDidChangeState(_ dataChannel: RTCDataChannel) {
        if dataChannel.readyState == .closed || dataChannel.readyState == .closing {
            DispatchQueue.main.async { [weak self] in self?.onClosed?() }
        }
    }
    nonisolated func dataChannel(_ dataChannel: RTCDataChannel, didReceiveMessageWith buffer: RTCDataBuffer) {
        guard !buffer.isBinary, buffer.data.count <= 65_536 else {
            DispatchQueue.main.async { [weak self] in self?.onClosed?() }
            return
        }
        let data = buffer.data
        DispatchQueue.main.async { [weak self] in self?.onData?(data) }
    }
}
