import Foundation

@main
enum VerifyPhone {
    static let target = Destination.settings
    static let list = """
    Application, label: '설정', {{0, 0}, {375, 667}}
      Button, label: '일반', id: 'general', {{0, 200}, {375, 42}}
      SecureTextField, label: '암호', {{0, 400}, {375, 42}}
        StaticText, label: '숨긴 값', {{0, 400}, {100, 42}}
      SearchField, label: '검색', id: 'q', {{0, 610}, {375, 44}}
    """
    static func page(_ source: String) -> Fields {
        ["bundle_id": .string(target.bundle), "source": .string(source)]
    }
    static func denied(_ action: () async throws -> Void) async throws {
        do { try await action(); fatalError("The blocked operation succeeded") }
        catch is ControlIssue { return }
    }
    static func main() async throws {
        let orders = Commands.steps("설정 열고 일반 누르고 정보 눌러", selected: .clock)
        precondition(orders?.map(\.action) == [.open,.tap("일반"),.tap("정보")])
        precondition(Commands.steps("메모 열고 보내기 눌러", selected: .settings) == nil)
        precondition(Commands.steps("설정 열고 시계 열어", selected: .settings) == nil)
        precondition(Commands.steps("일반 누르고 정보 누르고 화면 누르고 정보 누르고 정보 누르고 정보 눌러", selected: .settings) == nil)
        precondition(Commands.steps("카카오맵에서 서울역 검색", selected: .notes)?.first == .init(target: .kakaoMaps, action: .search("서울역")))
        precondition(Commands.steps("메모 열고 “설정 열고 일반 눌러” 입력", selected: .clock)?.map(\.action) == [.open,.type("설정 열고 일반 눌러")])
        precondition(Commands.steps("“가을” 눌러", selected: .clock)?.first?.action == .tap("가을"))
        precondition(Destination.foreground("com.apple.springboard") == nil)
        precondition(Destination.foreground("com.apple.Preferences") == .settings)
        precondition(Destination.foreground("com.openminis.ictrl.uitests.xctrunner") == nil)
        precondition(Destination.foreground("com.sample.test")?.bundle == "com.sample.test")
        var actions = [String]()
        var changed = false, locked = false, typed = false, focused = false, alternate = false
        let driver = PhoneDriver { method, params in
            actions.append(method)
            switch method {
            case "is_locked": return ["locked": .bool(locked)]
            case "device_info": return ["system": ["foreground_app": .string(target.bundle), "screen_locked": .bool(locked)]]
            case "page_source":
                let source = typed ? list.replacingOccurrences(of: "id: 'q'", with: "value: '한글', id: 'q'") : list
                var screen = page(source)
                screen["login_wall"] = true
                screen["keyboard"] = ["visible": .bool(focused)]
                if changed && actions.contains("find_element") { screen["bundle_id"] = "another.app" }
                return screen
            case "find_element":
                let isField = params["element_id"] == "q"
                var hit: Fields = ["ref": isField ? "ef" : "eg", "label": isField ? "검색" : "일반",
                                    "hittable": true, "element_type": isField ? "SearchField" : "Button"]
                if alternate { hit["alternatives"] = .array(["another"]) }
                return hit
            case "screenshot": return ["data": "AQI="]
            case "tap": focused = params["ref"] == "ef"; return [:]
            case "type":
                precondition(focused && params["text"] == "한글" && params["submit"] == false)
                typed = true; return [:]
            case "launch_app": precondition(params["bundle_id"]?.stringValue == target.bundle); return [:]
            default: fatalError("unexpected request")
            }
        }
        let order = Order(target: target, action: .tap("일반"))
        _ = try await driver.perform(order, activate: true)
        precondition(actions.last == "tap" && actions.filter { $0 == "tap" }.count == 1)
        actions.removeAll()
        changed = true
        try await denied { _ = try await driver.perform(order, activate: false) }
        precondition(!actions.contains("tap") && !actions.contains("launch_app"))
        changed = false; alternate = true
        try await denied { _ = try await driver.perform(order, activate: false) }
        precondition(!actions.contains("tap"))
        alternate = false; locked = true
        try await denied { _ = try await driver.perform(order, activate: true) }
        precondition(!actions.contains("launch_app"))
        locked = false
        let selected = try await driver.foreground()
        precondition(selected == target)
        _ = try await driver.perform(.init(target: target, action: .search("한글")), activate: false)
        precondition(typed)
        let frame = try await driver.liveFrame(target)
        precondition(frame?.0.labels == ["일반", "검색"] && frame?.1 == Data([1, 2]))
        _ = try await driver.perform(order, activate: false, matching: frame?.0)
        precondition(actions.last == "tap")
        try await denied {
            var data = page(list)
            data["system_alert"] = true
            _ = try ScreenPage(data, app: target)
        }
        try await denied {
            _ = try ScreenPage(page(list + "\n  Alert, {{0, 0}, {42, 42}}"), app: target)
        }
        print("PASS command chaining, targeted taps, Korean input, app switch, ambiguity, lock, secure fields and alerts")
    }
}
