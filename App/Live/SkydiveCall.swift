import Foundation
import AVFAudio
import UIKit
import WebRTC

@MainActor final class SkydiveCall {
    private let driver: PhoneDriver
    private let target: Destination
    private let login = SkyrideLogin()
    private var peer: LivePeer?
    private var wire: LiveProtocol?
    private var screen = Frame(x: 0, y: 0, width: 0, height: 0)
    private var pictures: [Int64: LivePicture] = [:]
    private var offered: (stamp: Int64, page: ScreenPage)?
    private var pointer: (x: Int, y: Int, stamp: Int64)?
    private var work: Task<Void, Never>?
    private var media: Task<Void, Never>?
    private var dispatch: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?
    private var backlog: [LiveProtocol.Step] = []
    private var revision = 0
    private var stopped = false
    private var started = false
    func returnedToApp() { if started { stop() } }
    private var acting = false
    var show: (String) -> Void = { _ in }
    var ended: (String, Bool) -> Void = { _, _ in }

    init(driver: PhoneDriver, target: Destination) {
        self.driver = driver
        self.target = target
    }
    func begin() {
        guard work == nil, !stopped else { return }
        show("Skyride에서 ChatGPT 로그인을 확인해요.")
        work = Task { [weak self] in
            guard let self else { return }
            do {
                let bearer = try await self.login.authorize()
                try Task.checkCancellation()
                guard await AVAudioApplication.requestRecordPermission() else {
                    throw ControlIssue("실시간 음성에는 마이크 권한이 필요해요.")
                }
                try Task.checkCancellation()
                self.show("Skydive 세션을 요청하고 있어요. 화면과 음성은 아직 공유하지 않아요.")
                self.limit(35, "실시간 연결 시간이 초과됐어요.", true)
                let pc = try LivePeer(microphone: true)
                self.peer = pc
                pc.onClosed = { [weak self] in self?.stop("실시간 연결이 끊겼어요.", true) }
                pc.onData = { [weak self] in self?.receive($0) }
                pc.onPicture = { [weak self] stamp, width, height in
                    guard let self, let pending = self.offered, pending.stamp == stamp,
                          !self.stopped, !self.acting, self.wire?.hold == nil else { return }
                    self.offered = nil
                    self.pictures = self.pictures.filter { $0.value.taken.duration(to: .now) < .seconds(3) }
                    self.pictures[stamp] = LivePicture(stamp: stamp, width: width, height: height, page: pending.page)
                }
                let sdp = try await pc.description(offer: true)
                try Task.checkCancellation()
                let answer = try await SkydiveService.exchange(sdp: sdp, bearer: bearer)
                try Task.checkCancellation()
                self.wire = LiveProtocol(session: answer.id)
                try await pc.setRemote(answer.sdp)
            } catch { self.fail(error) }
        }
    }

    private func limit(_ seconds: Int, _ text: String, _ failure: Bool) {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.stop(text, failure) }
        }
    }
    func stop(_ text: String = "실시간 공유를 종료했어요.", _ failed: Bool = false) {
        guard !stopped else { return }
        stopped = true
        work?.cancel()
        login.cancel()
        watchdog?.cancel()
        media?.cancel()
        interrupt()
        if wire?.active == true { try? send(["type":"session.close","event_id":.string(UUID().uuidString)]) }
        peer?.close()
        peer = nil
        wire = nil
        ended(text, failed)
    }
    private func fail(_ error: Error) {
        stop((error as? ControlIssue)?.errorDescription ?? "Skydive 실시간 연결에 실패했어요. 화면과 음성 공유를 중단했어요.", true)
    }
    private func send(_ fields: Fields) throws {
        guard let peer else { throw LiveProtocol.bad }
        try peer.send(JSONEncoder().encode(fields))
    }
    private func receive(_ data: Data) {
        guard !stopped else { return }
        do {
            guard let event = try wire?.ingest(data) else { throw LiveProtocol.bad }
            switch event {
            case .start:
                limit(600, "10분이 지나 실시간 공유를 종료했어요.", false)
                stream()
            case .ignore: break
            case .end: stop()
            case .label(let text): show(text)
            case .reply(let packet): try send(packet)
            case .pause: interrupt(); peer?.microphone(false); show("안전 확인을 기다리는 중이에요.")
            case .resume: if started { peer?.microphone(true) }
            case .commands(let steps):
                if let end = steps.first(where: { ["computer.hangup", "computer.stop"].contains($0.kind) }) {
                    interrupt()
                    try send(end.receipt("succeeded"))
                    if end.kind == "computer.hangup" { stop() }
                    return
                }
                guard backlog.count + steps.count <= 128 else { throw LiveProtocol.bad }
                backlog += steps
                drain()
            }
        } catch { fail(error) }
    }
    private func forgetFrames() { pointer = nil; pictures.removeAll(); offered = nil; revision += 1 }
    private func interrupt() {
        dispatch?.cancel()
        dispatch = nil
        backlog.removeAll()
        acting = false
        forgetFrames()
    }
    private func stream() {
        guard let peer, media == nil else { return }
        media = Task { [weak self] in
            guard let self else { return }
            do {
                let info = try await self.driver.rpc("device_info", [:])
                guard let w = info["point_width"]?.doubleValue, let h = info["point_height"]?.doubleValue,
                      w > 0, h > 0, self.wire?.hold == nil else { throw LiveProtocol.bad }
                self.screen = Frame(x: 0, y: 0, width: w, height: h)
                try Task.checkCancellation()
                self.show("Skydive에 연결됐어요. \(self.target.rawValue) 앱만 공유해요.")
                peer.microphone(true)
                self.started = true
                _ = try await self.driver.perform(.init(target: self.target, action: .open), activate: true)
                while !self.stopped {
                    try Task.checkCancellation()
                    guard peer.open && peer.peer.connectionState == .connected else { throw LiveProtocol.bad }
                    if self.wire?.hold == nil && !self.acting {
                        let version = self.revision
                        let page = try await self.driver.snapshot(self.target)
                        let jpeg = try await self.driver.image(for: self.target, expecting: page.labels)
                        guard version == self.revision, !self.acting, !self.stopped, self.wire?.hold == nil else { continue }
                        let stamp = PictureClock.ntp()
                        self.offered = (stamp, page)
                        try await peer.transmit(jpeg, stamp: stamp)
                    }
                    try await Task.sleep(for: .milliseconds(130))
                }
            } catch { self.fail(error) }
        }
    }

    private func drain() {
        guard dispatch == nil else { return }
        dispatch = Task { [weak self] in
            guard let self else { return }
            do {
                while !self.backlog.isEmpty {
                    let step = self.backlog.removeFirst()
                    try Task.checkCancellation()
                    let status = try await self.apply(step)
                    try Task.checkCancellation()
                    try self.send(step.receipt(status))
                }
                self.dispatch = nil
            } catch { if !Task.isCancelled { self.fail(error) } }
        }
    }

    private func apply(_ step: LiveProtocol.Step) async throws -> String {
        guard let stamp = step.stamp, let picture = pictures[stamp],
              picture.taken.duration(to: .now) < .seconds(3), !acting, wire?.hold == nil else { return "skipped" }
        let cmd = step.body
        var action: Action
        switch step.kind {
        case "computer.move":
            func axis(_ node: JSONValue?, _ origin: Int?) -> Int? {
                if let absolute = LiveProtocol.integer(node?["absolute"]), node?["relative"] == nil { return Int(absolute) }
                if let relative = LiveProtocol.integer(node?["relative"]), node?["absolute"] == nil,
                   let origin, pointer?.stamp == stamp { return origin + Int(relative) }
                return nil
            }
            guard let x = axis(cmd["x"], pointer?.x), let y = axis(cmd["y"], pointer?.y),
                  (0..<picture.width).contains(x), (0..<picture.height).contains(y)
            else { pointer = nil; return "failed" }
            pointer = (x, y, stamp)
            return "succeeded"
        case "computer.click":
            guard cmd["button"] == "left", cmd["x"] == nil, cmd["y"] == nil, let pointer, pointer.stamp == stamp,
                  let name = try? picture.tap(x: pointer.x, y: pointer.y, screen: screen) else { return "failed" }
            action = .tap(name)
        case "computer.scroll":
            guard let value = LiveProtocol.integer(cmd["dy"]), value != 0, cmd["dx"] == 0 else { return "failed" }
            action = value < 0 ? .scrollDown : .scrollUp
        case "computer.text":
            guard picture.page.keyboard, let text = cmd["text"]?.stringValue else { return "failed" }
            action = .type(text)
        case "computer.sleep":
            guard let interval = LiveProtocol.integer(cmd["ms"]), (0...1500).contains(interval) else { return "failed" }
            try await Task.sleep(for: .milliseconds(interval))
            return "succeeded"
        case "computer.label":
            if let text = cmd["text"]?.stringValue { show(String(text.prefix(320))) }
            return "succeeded"
        case "computer.wait": return "succeeded"
        default: return "failed"
        }
        let order = Order(target: target, action: action)
        guard order.isAllowed else { return "failed" }
        acting = true
        forgetFrames()
        defer { acting = false }
        guard picture.matches(try await driver.snapshot(target)), try await driver.foreground() == target,
              picture.taken.duration(to: .now) < .seconds(3) else { return "skipped" }
        try Task.checkCancellation()
        _ = try await driver.perform(order, activate: false, matching: picture.page)
        return "succeeded"
    }
}
