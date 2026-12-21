import Foundation
import WebRTC
import CoreImage

private final class Sink: NSObject, RTCVideoRenderer {
    let lock = NSLock()
    private var received = 0
    var frames: Int { lock.withLock { received } }
    func setSize(_ size: CGSize) {}
    func renderFrame(_ frame: RTCVideoFrame?) {
        guard let frame, frame.width == 360, frame.height == 640 else { return }
        lock.withLock { received += 1 }
    }
}

@main struct VerifyMedia {
    @MainActor static func run() async throws {
        // No microphone, account, device, external signaling or personal image.
        print("Preparing peers")
        let left = try LivePeer(microphone: false)
        let right = try LivePeer(microphone: false, receiver: true)
        defer { left.close(); right.close() }
        let sdp = try await left.description(offer: true)
        print("Offer",sdp.contains("a=candidate"))
        try await right.setRemote(sdp, offer: true)
        let response = try await right.description(offer: false)
        print("Answer",response.contains("a=candidate"))
        try await left.setRemote(response)
        let sink = Sink()
        guard let track = right.peer.receivers.compactMap({ $0.track as? RTCVideoTrack }).first else {
            throw LivePeer.Failure.transport
        }
        track.add(sink)
        defer { track.remove(sink) }
        for _ in 0..<200 where !left.open || !right.open { try await Task.sleep(for: .milliseconds(40)) }
        print("Transport",left.peer.iceConnectionState.rawValue, right.peer.iceConnectionState.rawValue, left.open, right.open)
        guard left.open && right.open else { throw LivePeer.Failure.transport }
        var received = false, returned = false, recorded = [Int64]()
        left.onPicture = { id, w, h in if w == 360 && h == 640 { recorded.append(id) } }
        let event = Data(#"{"type":"session.created","session":{"id":"local-only"}}"#.utf8)
        var wire = LiveProtocol(session: "local-only")
        left.onData = { packet in
            do {
                switch try wire.ingest(packet) {
                case .start: received = true
                case .commands(let steps):
                    guard let first = steps.first, first.stamp == recorded.last, first.kind == "computer.wait" else { return }
                    try left.send(JSONEncoder().encode(first.receipt("succeeded")))
                default: break
                }
            } catch { print("Invalid protocol event") }
        }
        right.onData = { packet in
            let reply = try? JSONDecoder().decode(JSONValue.self, from: packet)
            returned = reply?["type"] == "computer.command.results" &&
                reply?["results"]?.arrayValue?.first?["status"] == "succeeded"
        }
        try right.send(event)
        for _ in 0..<100 where !received { try await Task.sleep(for: .milliseconds(20)) }
        print("Voice event",received)
        guard received else { throw LivePeer.Failure.transport }
        let context = CIContext()
        for i in 0..<28 {
            let color = CIColor(red: CGFloat(i % 2), green: 0.6, blue: 0.2)
            let image = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 360, height: 640))
            guard let jpg = context.jpegRepresentation(of: image, colorSpace: CGColorSpaceCreateDeviceRGB()) else {
                throw LivePeer.Failure.format
            }
            let stamp = PictureClock.ntp()
            try await left.transmit(jpg, stamp: stamp)
            guard recorded.last == stamp else { print("No H264 timestamp"); throw LivePeer.Failure.format }
            if i == 0 {
                let command = #"{"type":"computer.commands","batch_seq":1,"updates":[{"command_id":"a","op":"ready","input_video_capture_ntp_ms":\#(stamp),"command":{"type":"computer.wait"}}]}"#
                try right.send(Data(command.utf8))
            }
            try await Task.sleep(for: .milliseconds(90))
            if received && returned && sink.frames >= 3 { break }
        }
        print("WebRTC local only: event=\(received), reply=\(returned), remote frames=\(sink.frames), H264 markers=\(recorded.count)")
        guard received, returned, sink.frames >= 3 else { throw LivePeer.Failure.transport }
    }

    static func main() async {
        do { try await run() }
        catch { print("Local WebRTC test error", error); exit(1) }
    }
}
