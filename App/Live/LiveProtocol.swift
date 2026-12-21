import Foundation

/// Voice subset of Joyride's session and command protocol. Untrusted peers can
/// never select a bundle, supply a URL, submit forms or invoke arbitrary RPCs.
struct LiveProtocol {
    struct Step {
        let id: String
        let stamp: Int64?
        let body: JSONValue
        var kind: String { body["type"]?.stringValue ?? "" }
        func receipt(_ status: String) -> Fields {
            var result: Fields = ["command_id":.string(id),"status":.string(status)]
            if status == "skipped" { result["code"] = "stale_context" }
            if status == "failed" { result["code"] = "invalid_command" }
            return ["type":"computer.command.results","event_id":.string(UUID().uuidString),
                    "results":.array([.object(result)]),"held_modifiers":.array([])]
        }
    }
    enum Event {
        case start, ignore, end, pause, resume, label(String), commands([Step]), reply(Fields)
    }
    let session: String
    private(set) var active = false
    private(set) var hold: String?
    private var seq: Int64?
    private var used: Set<String> = []
    private var pending: [String: (String?, Int64?)] = [:]
    init(session: String) { self.session = session }
    static let bad = ControlIssue("Skydive 세션이나 명령을 확인할 수 없어 중지했어요.")
    static func integer(_ n: JSONValue?) -> Int64? {
        guard let value = n?.doubleValue, abs(value) <= 9_007_199_254_740_991 else { return nil }
        return Int64(exactly: value)
    }

    mutating func ingest(_ data: Data) throws -> Event {
        guard data.count <= 65_536, let input = try? JSONDecoder().decode(JSONValue.self, from: data),
              let type = input["type"]?.stringValue else { throw Self.bad }
        if !active {
            guard type == "session.created", input["session"]?["id"]?.stringValue == session else { throw Self.bad }
            active = true
            return .start
        }
        switch type {
        case "closed": active = false; return .end
        case "error": throw Self.bad
        case "telemetry.frame", "input.accepted": return .ignore
        case "tool.call":
            guard let call = input["call_id"]?.stringValue, !call.isEmpty, call.count <= 256 else { throw Self.bad }
            return .reply(["type":"tool.result.submit","event_id":.string(UUID().uuidString),
                           "call_id":.string(call),"status":"failed","output":"No tools available."])
        case "computer.label.updated":
            guard let line = input["label"]?["text"]?.stringValue ?? input["label"]?.stringValue ?? input["text"]?.stringValue
            else { return .ignore }
            return .label(String(line.prefix(320)))
        case "computer.safety.started":
            guard hold == nil, let token = input["check_id"]?.stringValue, !token.isEmpty else { throw Self.bad }
            hold = token
            used.formUnion(pending.keys)
            pending.removeAll()
            return .pause
        case "computer.safety.finished":
            guard let hold, input["check_id"]?.stringValue == hold, input["outcome"] == "allowed" else { throw Self.bad }
            self.hold = nil
            return .resume
        case "computer.commands":
            guard hold == nil, let next = Self.integer(input["batch_seq"]), next >= 0,
                  seq == nil || next == seq! + 1, let updates = input["updates"]?.arrayValue, updates.count <= 128
            else { throw Self.bad }
            seq = next
            var result: [Step] = []
            for update in updates {
                guard let id = update["command_id"]?.stringValue, !id.isEmpty, id.count <= 256,
                      !used.contains(id), used.count < 65536 else { throw Self.bad }
                let stamp = Self.integer(update["input_video_capture_ntp_ms"]) ?? pending[id]?.1
                switch update["op"] {
                case "begin":
                    guard pending.count < 128, pending[id] == nil else { throw Self.bad }
                    pending[id] = (update["command_type"]?.stringValue, stamp)
                case "delta":
                    guard pending[id] != nil else { throw Self.bad }
                    // Speculative updates are never executed.
                case "cancelled":
                    pending[id] = nil
                    used.insert(id)
                case "ready":
                    guard let body = update["command"], let kind = body["type"]?.stringValue,
                          pending[id]?.0 == nil || pending[id]?.0 == kind else { throw Self.bad }
                    pending[id] = nil
                    used.insert(id)
                    result.append(Step(id: id, stamp: stamp, body: body))
                default: throw Self.bad
                }
            }
            return .commands(result)
        default: throw Self.bad
        }
    }
}

struct LivePicture {
    let stamp: Int64
    let width: Int
    let height: Int
    let page: ScreenPage
    let taken = ContinuousClock.now
    func matches(_ other: ScreenPage) -> Bool {
        page.keyboard == other.keyboard && page.nodes == other.nodes
    }

    /// Map the encoded point to exactly one named on-device element. There is no
    /// raw-coordinate fallback for an unlabeled image, web canvas or an overlay.
    func tap(x: Int, y: Int, screen: Frame) throws -> String {
        guard (0..<width).contains(x), (0..<height).contains(y), screen.width > 0, screen.height > 0,
              abs(Double(width) / Double(height) - screen.width / screen.height) < 0.01 else { throw LiveProtocol.bad }
        let px = Double(x) * screen.width / Double(width), py = Double(y) * screen.height / Double(height)
        let names = Set(page.nodes.filter { n in
            n.frame.x <= px && px < n.frame.maxX && n.frame.y <= py && py < n.frame.maxY && !n.label.trimmed.isEmpty
        }.map(\.label))
        guard names.count == 1, let name = names.first, !Order.restricted(name) else { throw LiveProtocol.bad }
        _ = try page.match(name)
        return name
    }
}
