#if targetEnvironment(simulator)
import XCTest

final class Verification: XCTestCase {
    @MainActor
    func testCursorGuideWithoutLogin() {
        continueAfterFailure = false
        let client = XCUIApplication()
        client.launch()
        let preview = client.buttons["cursor-guide"]
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        capture("Skyride-Home")
        preview.tap()
        for i in 0..<2 {
            let image = client.images["cursor-frame-\(i)"]
            XCTAssertTrue(image.waitForExistence(timeout: 6))
            XCTAssertTrue(image.isHittable)
        }
        capture("Skyride-Cursor")
        client.buttons["close-cursor"].tap()
        XCTAssertTrue(client.buttons["pair"].waitForExistence(timeout: 3))
    }

    func testCommands() {
        XCTAssertEqual(Order.parse("설정에서 일반 눌러 줘", selected: .notes), Order(target: .settings, action: .tap("일반")))
        XCTAssertEqual(Order.parse("오늘 할 일 입력", selected: .notes)?.action, .type("오늘 할 일"))
        XCTAssertEqual(Order.parse("시계 열어", selected: .notes)?.target, .clock)
        XCTAssertNil(Order.parse("보내기 눌러", selected: .notes))
        XCTAssertNil(Order.parse("한 줄\n입력해요 입력", selected: .notes))
        XCTAssertNil(Order.parse("입력", selected: .notes))
        XCTAssertNil(Order.parse("잘못된 동작", selected: .settings))
    }

    @MainActor
    func testKoreanFromPhone() async throws {
        continueAfterFailure = false
        let session = Session()
        defer { session.stop() }
        let client = try await session.launch()
        let settings = XCUIApplication(bundleIdentifier: Destination.settings.bundle)
        if settings.state != .notRunning { settings.terminate() }
        let command = client.descendants(matching: .any).matching(identifier: "command").firstMatch
        XCTAssertTrue(command.waitForExistence(timeout: 5))
        command.tap()
        command.typeText("화면 검색")
        client.buttons["send"].tap()
        for _ in 0..<100 where session.completed == 0 { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(session.completed, 1)
        XCTAssertEqual(settings.state, .runningForeground)
        XCTAssertEqual(settings.searchFields.firstMatch.value as? String, "화면")
        client.activate()
        XCTAssertTrue(client.buttons["connection"].isEnabled)
    }

    @MainActor
    func testReadThenSelect() async throws {
        continueAfterFailure = false
        let session = Session()
        defer { session.stop() }
        let client = try await session.launch()
        let settings = XCUIApplication(bundleIdentifier: Destination.settings.bundle)
        if settings.state != .notRunning { settings.terminate() }
        client.buttons["quick-화면 읽기"].tap()
        for _ in 0..<100 where session.completed < 1 { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(session.completed, 1)
        client.activate()
        let item = client.buttons.matching(NSPredicate(format: "identifier IN %@", ["item-일반", "item-General"])).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        let selectedName = String(item.identifier.dropFirst("item-".count))
        if !item.isHittable { client.swipeUp() }
        item.tap()
        // A second read checks that the screen the user picked is still current.
        for _ in 0..<130 where session.completed < 3 { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(session.completed, 3)
        let bar = settings.navigationBars[selectedName]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        client.activate()
    }

    @MainActor
    func testRollingCommands() async throws {
        continueAfterFailure = false
        let session = Session()
        defer { session.stop() }
        let app = try await session.launch()
        let settings = XCUIApplication(bundleIdentifier: Destination.settings.bundle)
        if settings.state != .notRunning { settings.terminate() }
        let text = app.textFields["command"]
        XCTAssertTrue(text.waitForExistence(timeout: 4))
        text.tap()
        text.typeText("설정 열고 일반 눌러")
        app.buttons["send"].tap()
        for _ in 0..<130 where session.completed < 2 { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(session.completed, 2)
        XCTAssertTrue(settings.navigationBars["일반"].waitForExistence(timeout: 4))
        app.activate()
        guard case .result(_, false) = Driver.perform(.init(target: .settings, action: .scrollUp), activate: false) else {
            return XCTFail("An app switch must stop a pending step")
        }
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testSettings() async throws {
        continueAfterFailure = false
        let session = Session()
        defer { session.stop() }
        let client = try await session.launch()
        let settings = XCUIApplication(bundleIdentifier: Destination.settings.bundle)
        if settings.state != .notRunning { settings.terminate() }
        let button = client.buttons["open"]
        XCTAssertTrue(button.waitForExistence(timeout: 5) && button.isEnabled)
        button.tap()
        for _ in 0..<70 where session.completed == 0 { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(session.completed, 1)
        XCTAssertEqual(settings.state, .runningForeground)
        let read = Driver.perform(.init(target: .settings, action: .read))
        guard case .items(let summary) = read else { return XCTFail("settings unreadable") }
        let general = summary.contains("일반") ? "일반" : "General"
        let tap = Driver.perform(.init(target: .settings, action: .tap(general)))
        guard case .result(_, true) = tap else { return XCTFail("tap failed \(tap)") }
        XCTAssertTrue(settings.navigationBars[general].waitForExistence(timeout: 5))
        settings.terminate()
        settings.activate()
        let search = settings.searchFields.firstMatch
        if !search.exists || !search.isHittable { settings.swipeDown() }
        if !search.exists || !search.isHittable {
            let name = settings.buttons["검색"].exists ? "검색" : "Search"
            let response = Driver.perform(.init(target: .settings, action: .tap(name)))
            guard case .result(_, true) = response else { return XCTFail("search not available \(response)") }
        }
        let response = Driver.perform(.init(target: .settings, action: .search("Bluetooth")))
        guard case .result(_, true) = response else { return XCTFail("input failed \(response)") }
        XCTAssertEqual(search.value as? String, "Bluetooth")
        client.activate()
    }
}
#endif
