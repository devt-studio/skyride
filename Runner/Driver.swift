import XCTest

@MainActor
enum Driver {
    static func perform(_ order: Order, activate: Bool = true) -> Packet {
        guard order.isAllowed, Destination.allCases.contains(order.target) else {
            return .result("이 명령은 직접 실행해 주세요.", false)
        }
        let app = XCUIApplication(bundleIdentifier: order.target.bundle)
        // iOS can briefly report both apps in front while a transition is in progress.
        if !activate && XCUIApplication().state == .runningForeground {
            return .result("Skyride로 돌아와서 작업을 멈췄어요.", false)
        }
        if app.state != .runningForeground {
            guard activate else { return .result("앱이 바뀌어서 멈췄어요.", false) }
            app.activate()
        }
        guard app.wait(for: .runningForeground, timeout: 4) else {
            return .result("선택한 앱을 열 수 없어요.", false)
        }
        let controller = XCUIApplication()
        if activate && controller.state == .runningForeground {
            _ = controller.wait(for: .runningBackground, timeout: 1.5)
        }
        guard !app.alerts.firstMatch.exists, !app.secureTextFields.firstMatch.exists else {
            return .result("알림이나 보안 입력란이 있어요. 직접 확인해 주세요.", false)
        }
        guard app.state == .runningForeground, controller.state != .runningForeground else {
            return .result("앱 전환 중에는 입력하지 않아요.", false)
        }
        switch order.action {
        case .open: return .result("\(order.target.rawValue) 앱을 열었어요.", true)
        case .read: return read(app)
        case .tap(let name): return tap(name, in: app)
        case .search(let text): return enter(text, in: app, search: true)
        case .type(let text): return enter(text, in: app, search: false)
        case .scrollDown: app.swipeUp()
        case .scrollUp: app.swipeDown()
        case .back:
            let back = app.navigationBars.buttons.matching(NSPredicate(
                format: "identifier == 'Back' OR label IN %@", ["뒤로", "Back"]
            )).firstMatch
            guard back.exists, back.isHittable else {
                return .result("뒤로 가는 버튼을 찾지 못했어요.", false)
            }
            back.tap()
        }
        return .result("화면을 이동했어요.", true)
    }

    private static func tap(_ name: String, in app: XCUIApplication) -> Packet {
        // Never click an approximate match. Keep the original query until the tap.
        let predicate = NSPredicate(format: "label ==[c] %@ OR placeholderValue ==[c] %@", name, name)
        let matches = app.descendants(matching: .any).matching(predicate).allElementsBoundByIndex
        let permitted: [XCUIElement.ElementType] = [.button, .cell, .staticText, .link, .searchField, .textField, .textView]
        var hits: [XCUIElement] = []
        for item in matches.prefix(15) where item.exists && item.isEnabled && item.isHittable {
            guard permitted.contains(item.elementType),
                  !Order.restricted(item.label), !Order.restricted(item.identifier) else { continue }
            if hits.allSatisfy({ !$0.frame.intersects(item.frame) }) { hits.append(item) }
        }
        guard hits.count == 1, matches.count <= 15, let item = hits.first else {
            return .result(hits.isEmpty ? "‘\(name)’ 항목을 찾지 못했어요. 화면에 보이는 이름을 확인해 주세요." : "같은 이름이 여러 개라서 멈췄어요.", false)
        }
        guard app.state == .runningForeground, item.exists, item.isHittable,
              item.label.key == name.key || item.placeholderValue?.key == name.key else {
            return .result("화면이 바뀌었어요. 다시 확인해 주세요.", false)
        }
        item.tap()
        return .result("‘\(name)’ 항목을 눌렀어요.", true)
    }

    private static func enter(_ text: String, in app: XCUIApplication, search: Bool) -> Packet {
        let groups = search ? [app.searchFields] : [app.textFields, app.textViews, app.searchFields]
        let fields = groups.flatMap { $0.allElementsBoundByIndex }
            .filter { $0.exists && $0.isEnabled && $0.isHittable }
        guard fields.count == 1, let field = fields.first else {
            return .result(fields.isEmpty ? "보이는 입력란이 없어요. 먼저 입력란을 열어 주세요." : "입력란이 여러 개라서 멈췄어요.", false)
        }
        guard !Order.restricted(field.label), !Order.restricted(field.placeholderValue ?? ""),
              app.state == .runningForeground else {
            return .result("이 입력란은 직접 확인해 주세요.", false)
        }
        field.tap()
        guard app.state == .runningForeground, field.exists, field.isHittable,
              !app.secureTextFields.firstMatch.exists else {
            return .result("입력란이 바뀌었어요. 내용을 확인해 주세요.", false)
        }
        field.typeText(text)
        let verified = (field.value as? String)?.contains(text) == true
        return .result(verified ? "글자를 입력했어요." : "입력 결과를 화면에서 확인해 주세요.", verified)
    }

    private static func read(_ app: XCUIApplication) -> Packet {
        guard let root = try? app.snapshot() else { return .result("화면을 읽지 못했어요.", false) }
        var labels = [String]()
        func collect(_ node: XCUIElementSnapshot) {
            guard labels.count < 16, node.elementType != .keyboard, node.elementType != .secureTextField,
                  node.frame.intersects(root.frame) else { return }
            if [.button, .staticText, .link, .cell, .searchField].contains(node.elementType) {
                let name = String(node.label.trimmed.prefix(52))
                if !name.isEmpty, !labels.contains(name) { labels.append(name) }
            }
            for child in node.children { collect(child) }
        }
        collect(root)
        guard !labels.isEmpty else { return .result("읽을 수 있는 항목이 없어요.", false) }
        return .items(labels)
    }
}
