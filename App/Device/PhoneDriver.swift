import Foundation

struct ControlIssue: LocalizedError {
    var errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

typealias Fields = [String: JSONValue]

/// Presentation only. These coordinates never authorize or trigger a touch.
struct CursorMark {
    enum Kind { case aim, reported, estimated }
    let x: Double
    let y: Double
    let kind: Kind
    init?(x: Double, y: Double, in screen: Frame, kind: Kind) {
        guard screen.width > 0, screen.height > 0,
              x >= screen.x, x < screen.maxX, y >= screen.y, y < screen.maxY else { return nil }
        self.x = (x - screen.x) / screen.width
        self.y = (y - screen.y) / screen.height
        self.kind = kind
    }
    static func tapped(_ reply: Fields, ref: String, frame: Frame, screen: Frame) -> Self? {
        // iCTRL 1.98 returns the point in a human-readable result. Never retain
        // or display the surrounding text, which may include a field's label.
        if let line = reply["message"]?.stringValue, line.hasPrefix("Tapped ref \(ref) "),
           let start = line.range(of: " at (", options: .backwards), line.last == ")" {
            let parts = line[start.upperBound...].dropLast().split(separator: ",", omittingEmptySubsequences: false)
            if parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]),
               x >= frame.x - 1, x <= frame.maxX, y >= frame.y - 1, y <= frame.maxY,
               let mark = Self(x: x, y: y, in: screen, kind: .reported) { return mark }
        }
        return Self(x: frame.x + frame.width / 2, y: frame.y + frame.height / 2, in: screen, kind: .estimated)
    }
}

/// The runner owns the UI test. Only documented, local, paired RPCs are used.
struct PhoneDriver {
    let rpc: (String, Fields) async throws -> Fields

    init(client: RunnerClient) {
        self.init { method, params in
            try Task.checkCancellation()
            return try await client.call(method, params, timeout: 18)
        }
    }
    init(rpc: @escaping (String, Fields) async throws -> Fields) { self.rpc = rpc }

    func ensureUnlocked() async throws {
        let status = try await rpc("is_locked", [:])
        guard status["locked"]?.boolValue == false else { throw ControlIssue("iPhone 잠금을 풀어 주세요.") }
    }

    func foreground() async throws -> Destination {
        let info = try await rpc("device_info", [:])
        guard info["system"]?["screen_locked"]?.boolValue == false,
              let id = info["system"]?["foreground_app"]?.stringValue,
              let app = Destination.foreground(id) else {
            throw ControlIssue("열어 둔 앱을 선택할 수 없어요. 다른 앱을 열고 다시 시도해 주세요.")
        }
        return app
    }

    func perform(_ order: Order, activate: Bool, matching expected: ScreenPage? = nil,
                 screen: Frame? = nil, onTap: (@MainActor (CursorMark) -> Void)? = nil) async throws -> Packet {
        guard order.isAllowed else { throw ControlIssue("이 작업은 직접 진행해 주세요.") }
        let app = order.target
        try await ensureUnlocked()
        if activate {
            _ = try await rpc("launch_app", ["bundle_id": .string(app.bundle)])
        }
        let page = try await snapshot(app)
        if let expected, expected.nodes != page.nodes || expected.keyboard != page.keyboard {
            throw ControlIssue("화면이 달라져서 조작하지 않았어요.")
        }
        switch order.action {
        case .open: return .result("\(app.rawValue) 앱을 열었어요.", true)
        case .read:
            guard !page.labels.isEmpty else { throw ControlIssue("읽을 수 있는 이름이 없어요.") }
            return .items(page.labels)
        case .scrollDown, .scrollUp:
            _ = try await rpc("page", ["direction": order.action == .scrollDown ? "down" : "up"])
            return .result("화면을 이동했어요.", true)
        case .back, .tap:
            let name: String
            if case .tap(let label) = order.action { name = label }
            else if let back = page.labels.first(where: { ["뒤로", "Back"].contains($0) }) { name = back }
            else { throw ControlIssue("뒤로 가는 버튼이 보이지 않아요.") }
            let item = try page.match(name)
            try await tap(item, app: app, screen: screen ?? page.screen, onTap: onTap)
            return .result("‘\(name)’ 항목을 눌렀어요.", true)
        case .search(let text), .type(let text):
            let search = order.action == .search(text)
            let item = try page.input(search: search)
            try await tap(item, app: app, screen: screen ?? page.screen, onTap: onTap)
            let edited = try await snapshot(app)
            let current = try edited.input(search: search)
            guard page.sameField(item, current), edited.keyboard, try await foreground() == app else {
                throw ControlIssue("입력란이나 키보드 상태를 확인해 주세요.")
            }
            _ = try await rpc("type", ["text": .string(text), "submit": false])
            let after = try await snapshot(app)
            let result = try after.input(search: search)
            guard page.sameField(item, result), result.value.contains(text) else {
                throw ControlIssue("입력 여부를 화면에서 확인해 주세요. 자동으로 다시 입력하지 않아요.")
            }
            return .result("글자를 입력했어요.", true)
        }
    }

    func snapshot(_ app: Destination) async throws -> ScreenPage {
        let data = try await rpc("page_source", ["visible_only": true])
        return try ScreenPage(data, app: app)
    }

    // Discard only a transition within the same verified app. A lock, app
    // change, alert or secure field still throws and tears down the call.
    func liveFrame(_ app: Destination) async throws -> (ScreenPage, Data)? {
        try await ensureUnlocked()
        let before = try await snapshot(app)
        try Task.checkCancellation()
        let shot = try await rpc("screenshot", ["format": "jpeg", "scale": 1, "quality": 0.55])
        let after = try await snapshot(app)
        guard try await foreground() == app else { throw ControlIssue("앱이 바뀌어 공유를 종료했어요.") }
        guard before.nodes == after.nodes, before.keyboard == after.keyboard else { return nil }
        guard let text = shot["data"]?.stringValue, text.utf8.count < 8_000_000,
              let jpeg = Data(base64Encoded: text) else { throw ControlIssue("화면을 읽을 수 없어 공유를 종료했어요.") }
        return (after, jpeg)
    }

    func image(for app: Destination, expecting labels: [String]) async throws -> Data {
        try await ensureUnlocked()
        let before = try await snapshot(app)
        guard before.labels == labels else { throw ControlIssue("화면이 바뀌어 멈췄어요.") }
        let shot = try await rpc("screenshot", ["format": "jpeg", "scale": 1, "quality": 0.55])
        let after = try await snapshot(app)
        guard after.labels == labels, let str = shot["data"]?.stringValue, str.count < 8_000_000,
              let jpeg = Data(base64Encoded: str) else { throw ControlIssue("같은 화면을 확인할 수 없어요.") }
        return jpeg
    }

    private func tap(_ item: PageNode, app: Destination, screen: Frame?,
                     onTap: (@MainActor (CursorMark) -> Void)?) async throws {
        let key = item.identifier.isEmpty ? item.label : item.identifier
        guard !key.isEmpty, !Order.restricted(key), !Order.restricted(item.label) else {
            throw ControlIssue("이 항목은 직접 확인해 주세요.")
        }
        let hit = try await rpc("find_element", [
            "element_id": .string(key), "element_type": .string(item.kind),
            "bundle_id": .string(app.bundle)
        ])
        guard hit["system_alert"]?.boolValue != true, hit["hittable"]?.boolValue == true,
              hit["alternatives"]?.arrayValue?.isEmpty != false,
              hit["element_type"]?.stringValue == item.kind,
              hit["label"]?.stringValue == item.label,
              let ref = hit["ref"]?.stringValue, !ref.isEmpty else {
            throw ControlIssue("항목이 가려졌거나 같은 이름이 여러 개예요.")
        }
        try await ensureUnlocked()
        let fresh = try await snapshot(app)
        guard fresh.nodes.contains(where: { $0.kind == item.kind && $0.label == item.label &&
            $0.identifier == item.identifier && $0.frame == item.frame }) else {
            throw ControlIssue("항목 위치가 바뀌어 멈췄어요.")
        }
        let result = try await rpc("tap", ["ref": .string(ref)])
        if let screen, let onTap, !Task.isCancelled,
           let mark = CursorMark.tapped(result, ref: ref, frame: item.frame, screen: screen) {
            await onTap(mark)
        }
    }
}

struct ScreenPage {
    let screen: Frame?
    let nodes: [PageNode]
    let keyboard: Bool
    private static let kinds = ["Button", "StaticText", "Link", "Cell", "SearchField", "TextField", "TextView"]

    init(_ data: Fields, app: Destination) throws {
        guard data["login_wall"]?.boolValue != true else {
            throw ControlIssue("로그인이 필요한 화면은 직접 확인해 주세요.")
        }
        guard data["bundle_id"]?.stringValue == app.bundle,
              data["system_alert"]?.boolValue != true,
              let source = data["source"]?.stringValue, !source.isEmpty else {
            throw ControlIssue("선택한 앱을 확인할 수 없거나 알림이 떠 있어요.")
        }
        let all = PageSource.parse(source)
        screen = all.first { $0.kind == "Application" || $0.kind == "Window" }?.frame
        guard !all.isEmpty, !all.contains(where: { ["SecureTextField", "Alert"].contains($0.kind) }) else {
            throw ControlIssue("보안 입력란이나 알림을 직접 확인해 주세요.")
        }
        keyboard = data["keyboard"]?["visible"]?.boolValue ?? all.contains { $0.kind == "Keyboard" }
        var keyboardDepth: Int?
        nodes = all.filter { node in
            if let depth = keyboardDepth, node.depth <= depth { keyboardDepth = nil }
            if node.kind == "Keyboard" { keyboardDepth = node.depth }
            return keyboardDepth == nil && Self.kinds.contains(node.kind) &&
                   node.frame.width > 0 && node.frame.height > 0
        }
    }

    var labels: [String] {
        var list = [String]()
        for item in nodes where !item.label.trimmed.isEmpty && item.label.count <= 72 {
            if !list.contains(item.label) { list.append(item.label) }
            if list.count == 24 { break }
        }
        return list
    }

    func match(_ label: String) throws -> PageNode {
        let matches = nodes.filter { $0.label.key == label.key }
        guard let first = matches.first else { throw ControlIssue("‘\(label)’ 항목을 찾지 못했어요.") }
        guard matches.allSatisfy({ $0.frame.intersection(first.frame) != nil }) else {
            throw ControlIssue("같은 이름이 여러 곳에 있어요.")
        }
        return matches.first { $0.kind == "Button" } ?? first
    }

    func input(search: Bool) throws -> PageNode {
        let fields = nodes.filter { search ? $0.kind == "SearchField" : ["SearchField","TextField","TextView"].contains($0.kind) }
        guard fields.count == 1, let field = fields.first,
              !Order.restricted(field.label), !Order.restricted(field.identifier) else {
            throw ControlIssue("일반 입력란이 하나만 보이는 화면에서 실행해 주세요.")
        }
        return field
    }

    func sameField(_ a: PageNode, _ b: PageNode) -> Bool {
        a.kind == b.kind && a.identifier == b.identifier && a.label == b.label
    }
}
