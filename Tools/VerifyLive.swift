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
        func refuse(_ line: String) {
            // A rejected packet ends that session. Keep future test cases independent.
            var rejected = wire
            precondition((try? rejected.ingest(Data(line.utf8))) == nil)
        }
        refuse(#"{"type":"session.created","session":{"id":"other"}}"#)
        for code in ["usage_limit_reached", "rate_limit_exceeded"] {
            do {
                _ = try parse(#"{"type":"error","error":{"code":"\#(code)","message":"private body"}}"#)
                preconditionFailure()
            } catch LiveIssue.limit {}
        }
        precondition(LiveIssue.classify(["code":"access_denied"]) == .access)
        precondition(LiveIssue.classify(["message":"input size limit"]) == nil)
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
        var turn = wire
        let stop = #"{"type":"computer.commands","batch_seq":3,"updates":[{"op":"begin","command_id":"before","command_type":"computer.text"},{"op":"ready","command_id":"turn","command":{"type":"computer.stop"}},{"op":"ready","command_id":"late","command":{"type":"computer.click"}}]}"#
        guard case .commands(let ended) = try turn.ingest(Data(stop.utf8)),
              ended.map(\.kind) == ["computer.stop",""], turn.active else { fatalError("Turn boundary") }
        let late = #"{"type":"computer.commands","batch_seq":4,"updates":[{"op":"ready","command_id":"before","command":{"type":"computer.text","text":"old"}},{"op":"ready","command_id":"next","command":{"type":"computer.wait"}}]}"#
        guard case .commands(let next) = try turn.ingest(Data(late.utf8)),
              next.map(\.kind) == ["","computer.wait"] else { fatalError("Stale preview") }
        let app = Destination.settings
        let fields: Fields = ["bundle_id":.string(app.bundle),"source":"Application, {{0, 0}, {375, 667}}\n  Button, label: '일반', {{0, 200}, {375, 42}}\n  Button, label: '결제', {{0, 300}, {375, 42}}"]
        let page = try ScreenPage(fields, app: app)
        let frame = Frame(x:0, y:0, width:375, height:667)
        let fallback = CursorMark.tapped(["message":"Tapped ref x ('private') at (1,1)"],
            ref: "x", frame: page.nodes[0].frame, screen: frame)
        precondition(fallback?.kind == .estimated && fallback?.x == 0.5)
        precondition(CursorMark(x: -1, y: 0, in: frame, kind: .aim) == nil)
        let image = LivePicture(stamp:42, width:750, height:1334, page:page)
        let label = try image.tap(x:100,y:420,screen:frame)
        precondition(label == "일반")
        precondition((try? image.tap(x:100,y:620,screen:frame)) == nil)
        precondition((try? image.tap(x:100,y:900,screen:frame)) == nil)
        precondition((try? image.tap(x:1000,y:420,screen:frame)) == nil)
        print("PASS iOS offer, session ID, delayed command, duplicate, safety, frame mapping and restricted actions")
    }
}
