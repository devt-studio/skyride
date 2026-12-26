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
        #if targetEnvironment(simulator)
        try await exerciseCall(left, right, event)
        #endif
    }

    #if targetEnvironment(simulator)
    // Real peer connection and production dispatcher. Only the iCTRL responses,
    // service events and screen content are fixtures.
    @MainActor static func exerciseCall(_ left: LivePeer, _ right: LivePeer, _ start: Data) async throws {
        let app = Destination.settings
        let page = "Application, {{0, 0}, {360, 640}}\n  Button, label: '일반', id: 'general', {{0, 200}, {360, 54}}"
            + "\n  SecureTextField, label: '암호', {{0, 300}, {360, 48}}"
        let context = CIContext()
        let image = CIImage(color: CIColor(red: 0.1, green: 0.4, blue: 0.3))
            .cropped(to: CGRect(x: 0, y: 0, width: 360, height: 640))
        let jpeg = context.jpegRepresentation(of: image, colorSpace: CGColorSpaceCreateDeviceRGB())!.base64EncodedString()
        var taps = 0, snapshots = 0, screens = 0
        var positions = [CursorMark]()
        var foreground = app.bundle
        let driver = PhoneDriver { method, params in
            switch method {
            case "device_info":
                return ["point_width":360,"point_height":640,
                        "system":["foreground_app":.string(foreground),"screen_locked":false]]
            case "is_locked": return ["locked":false]
            case "launch_app": precondition(params["bundle_id"] == .string(app.bundle))
            case "page_source":
                snapshots += 1
                // First frame changes while captured. Discard it without ending the session.
                let source = snapshots == 3 ? page.replacingOccurrences(of: "일반", with: "전환") : page
                return ["source": .string(source), "bundle_id":.string(app.bundle), "login_wall": true]
            case "screenshot": screens += 1; return ["data": .string(jpeg)]
            case "find_element":
                return ["element_type":"Button","label":"일반","ref":"fixture","hittable":true]
            case "tap":
                precondition(params["ref"] == "fixture")
                taps += 1
                return ["message":"Tapped ref fixture ('일반') at (181,226)"]
            default: throw LiveProtocol.bad
            }
            return [:]
        }
        let call = SkydiveCall(driver: driver, target: app)
        call.onTap = { positions.append($0) }
        defer { call.stop() }
        var stamp: Int64?, replies: [String] = [], stopped = false
        call.ended = { _, failed in stopped = failed }
        call.setMuted(true)
        call.startLoopback(left, session: "local-only")
        let observe = left.onPicture
        left.onPicture = { id, width, height in
            observe?(id, width, height)
            if call.stage == .sharing && stamp == nil { stamp = id }
        }
        right.onData = { data in
            guard let fields = try? JSONDecoder().decode(JSONValue.self, from: data),
                  let result = fields["results"]?.arrayValue?.first else { return }
            replies.append((result["command_id"]?.stringValue ?? "") + "-" + (result["status"]?.stringValue ?? ""))
        }
        try right.send(start)
        for _ in 0..<180 where stamp == nil && !stopped { try await Task.sleep(for: .milliseconds(30)) }
        guard let id = stamp, screens >= 2, call.muted else { throw LivePeer.Failure.transport }
        let turn = #"{"type":"computer.commands","batch_seq":1,"updates":[{"op":"ready","command_id":"a","input_video_capture_ntp_ms":\#(id),"command":{"type":"computer.move","x":{"absolute":100},"y":{"absolute":222}}},{"op":"ready","command_id":"b","input_video_capture_ntp_ms":\#(id),"command":{"type":"computer.click","button":"left"}},{"op":"ready","command_id":"c","command":{"type":"computer.stop"}},{"op":"ready","command_id":"d","input_video_capture_ntp_ms":\#(id),"command":{"type":"computer.click","button":"left"}}]}"#
        try right.send(Data(turn.utf8))
        for _ in 0..<100 where replies.count < 4 { try await Task.sleep(for: .milliseconds(20)) }
        print("Synthetic iCTRL", taps, "tap. Ordered receipts", replies)
        guard taps == 1, replies == ["a-succeeded","b-succeeded","c-succeeded","d-skipped"],
              !stopped, call.actions == 1, call.skipped == 1 else { throw LiveProtocol.bad }
        guard let mark = positions.first, positions.count == 1, mark.kind == .reported,
              mark.x == 181.0 / 360, mark.y == 226.0 / 640,
              let data = Data(base64Encoded: jpeg),
              let rendered = CallPreview.render(data, mark: mark),
              let buffer = CMSampleBufferGetImageBuffer(rendered) else { throw LiveProtocol.bad }
        let pointer = CursorMark(x: 100, y: 222, in: Frame(x: 0, y: 0, width: 360, height: 640), kind: .aim)
        guard let arrow = CallPreview.render(data, mark: pointer), let tip = CMSampleBufferGetImageBuffer(arrow)
        else { throw LiveProtocol.bad }
        func lime(_ image: CVPixelBuffer, _ x: Int, _ y: Int) -> Bool {
            CVPixelBufferLockBaseAddress(image, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
            let base = CVPixelBufferGetBaseAddress(image)!.assumingMemoryBound(to: UInt8.self)
            let i = y * CVPixelBufferGetBytesPerRow(image) + x * 4
            return base[i+1] > 220 && base[i+2] > 155 && base[i] < 90
        }
        guard lime(buffer, 181, 226), !lime(buffer, 181, 414),
              lime(tip, 115, 240), !lime(tip, 115, 400) else { throw LiveProtocol.bad }
        print("PASS cursor tip and reported tap marker sampled on 360x640 video, independent of requested point")
        try right.send(Data(#"{"type":"computer.safety.started","check_id":"x"}"#.utf8))
        for _ in 0..<100 where call.stage != .paused { try await Task.sleep(for: .milliseconds(20)) }
        guard call.stage == .paused else { throw LiveProtocol.bad }
        try right.send(Data(#"{"type":"computer.safety.finished","check_id":"x","outcome":"allowed"}"#.utf8))
        for _ in 0..<130 where call.stage != .sharing { try await Task.sleep(for: .milliseconds(20)) }
        guard call.stage == .sharing && call.muted else { throw LiveProtocol.bad }
        foreground = Destination.notes.bundle
        for _ in 0..<100 where !stopped { try await Task.sleep(for: .milliseconds(20)) }
        guard stopped, left.stopped, taps == 1 else { throw LiveProtocol.bad }
        print("PASS shared login screen, transition discard, real dispatch, voice turn, hold preserves mute, foreground change closes peer")
    }
    #endif

    static func main() async {
        do { try await run() }
        catch { print("Local WebRTC test error", error); exit(1) }
    }
}
