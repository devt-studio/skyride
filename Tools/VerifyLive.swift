import Foundation

@main enum VerifyLive {
    static func main() throws {
        let offer = SkydiveService.offer("v=0\r\n")
        precondition(offer["session"]?["type"] == "skydive" && offer["session"]?["computer"]?["platform"] == "macos")
        precondition(offer["transport"]?["type"] == "webrtc" && offer["transport"]?["dcid"] == 0)
        let answer = try SkydiveService.parse(["session":["id":"local-test"],"transport":["type":"webrtc","dcid":0,"sdp":"v=0\r\nm=audio 9\r\nm=video 9\r\nm=application 9"]])
        precondition((try? SkydiveService.parse(["session":["id":"local-test"]])) == nil)
        var wire = LiveProtocol(session: answer.id)
        func parse(_ line: String) throws -> LiveProtocol.Event { try wire.ingest(Data(line.utf8)) }
        func refuse(_ line: String) { precondition((try? parse(line)) == nil) }
        refuse(#"{"type":"session.created","session":{"id":"other"}}"#)
        refuse(#"{"type":"computer.commands","batch_seq":0,"updates":[]}"#)
        guard case .start = try parse(#"{"type":"session.created","session":{"id":"local-test"}}"#) else { fatalError() }
        let preview = #"{"type":"computer.commands","batch_seq":1,"updates":[{"command_id":"a","op":"begin","command_type":"computer.text","input_video_capture_ntp_ms":42},{"command_id":"a","op":"delta","field":"text","append":"preview"}]}"#
        guard case .commands(let pending) = try parse(preview), pending.isEmpty else { fatalError() }
        let ready = #"{"type":"computer.commands","batch_seq":2,"updates":[{"command_id":"a","op":"ready","command":{"type":"computer.text","text":"ready"}}]}"#
        guard case .commands(let steps) = try parse(ready), steps.count == 1, let step = steps.first else { fatalError() }
        precondition(step.stamp == 42 && step.body["text"] == "ready" && step.receipt("skipped")["results"]?.arrayValue?.first?["code"] == "stale_context")
        refuse(ready)
        var safety = wire
        _ = try safety.ingest(Data(#"{"type":"computer.safety.started","check_id":"hold"}"#.utf8))
        precondition(safety.hold == "hold")
        precondition((try? safety.ingest(Data(#"{"type":"computer.commands","batch_seq":3,"updates":[]}"#.utf8))) == nil)
        precondition((try? safety.ingest(Data(#"{"type":"computer.safety.finished","check_id":"hold","outcome":"denied"}"#.utf8))) == nil)
        refuse(ready.replacingOccurrences(of: "seq\":2", with: "seq\":3"))
        let app = Destination.settings
        let fields: Fields = ["bundle_id":.string(app.bundle),"source":"Application, {{0, 0}, {375, 667}}\n  Button, label: '일반', {{0, 200}, {375, 42}}\n  Button, label: '결제', {{0, 300}, {375, 42}}"]
        let page = try ScreenPage(fields, app: app)
        let frame = Frame(x:0, y:0, width:375, height:667)
        let image = LivePicture(stamp:42, width:750, height:1334, page:page)
        let label = try image.tap(x:100,y:420,screen:frame)
        precondition(label == "일반")
        precondition((try? image.tap(x:100,y:620,screen:frame)) == nil)
        precondition((try? image.tap(x:100,y:900,screen:frame)) == nil)
        precondition((try? image.tap(x:1000,y:420,screen:frame)) == nil)
        print("PASS iOS offer, session ID, delayed command, duplicate, safety, frame mapping and restricted actions")
    }
}
