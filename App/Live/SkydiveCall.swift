import Foundation
import AVFAudio
import UIKit
import WebRTC

@MainActor final class SkydiveCall {
    enum Stage: String {
        case login = "ChatGPT 로그인"
        case joining = "서버 연결 중"
        case opening = "앱 확인 중"
        case sharing = "화면 공유 중"
        case paused = "안전 확인 중"
    }
    private(set) var stage: Stage = .login {
        didSet { if oldValue != stage { changed(stage) } }
    }
    private(set) var muted = false
    private(set) var actions = 0
    private(set) var skipped = 0
    var changed: (Stage) -> Void = { _ in }
    var authorized: (LiveGrant) -> Void = { _ in }
    var forgetLogin: () -> Void = {}
    var preview: CallPreview?
    var previewUnavailable: () -> Void = {}
    var onTap: (CursorMark) -> Void = { _ in }
    private let driver: PhoneDriver
    private let target: Destination
    private let login = SkyrideLogin()
    private var peer: LivePeer?
    private var wire: LiveProtocol?
    private var screen = Frame(x: 0, y: 0, width: 0, height: 0)
    private var pictures: [Int64: LivePicture] = [:]
    private var offered: (stamp: Int64, page: ScreenPage, taken: ContinuousClock.Instant, jpeg: Data?)?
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
    func setMuted(_ value: Bool) {
        guard !stopped else { return }
        muted = value
        updateAudio()
    }
    private func updateAudio() {
        peer?.microphone(started && !stopped && wire?.hold == nil, muted: muted)
    }
    private var acting = false
    var show: (String) -> Void = { _ in }
    var ended: (String, Bool) -> Void = { _, _ in }

    init(driver: PhoneDriver, target: Destination) {
        self.driver = driver
        self.target = target
    }
    func begin(grant: LiveGrant? = nil) {
        guard work == nil, !stopped else { return }
        show(grant == nil ? "시스템 브라우저에서 로그인해 주세요." : "이번 연결에서 승인한 계정을 사용해요.")
        work = Task { [weak self] in
            guard let self else { return }
            do {
                let bearer: LiveGrant
                if let grant { bearer = grant }
                else { bearer = try await self.login.authorize() }
                try Task.checkCancellation()
                guard await AVAudioApplication.requestRecordPermission() else {
                    throw ControlIssue("실시간 음성에는 마이크 권한이 필요해요.")
                }
                try Task.checkCancellation()
                for _ in 0..<25 where UIApplication.shared.applicationState == .inactive {
                    try await Task.sleep(for: .milliseconds(60))
                }
                guard UIApplication.shared.applicationState == .active else {
                    throw ControlIssue("Skyride를 열어 둔 상태에서 연결해 주세요.")
                }
                self.stage = .joining
                self.show("화면과 음성은 아직 공유하지 않아요.")
                self.limit(35, "실시간 연결 시간이 초과됐어요.", true)
                let pc = try LivePeer(microphone: true)
                self.attach(pc)
                let sdp = try await pc.description(offer: true)
                try Task.checkCancellation()
                let answer = try await SkydiveService.exchange(sdp: sdp, bearer: bearer)
                try Task.checkCancellation()
                self.wire = LiveProtocol(session: answer.id)
                try await pc.setRemote(answer.sdp)
                try Task.checkCancellation()
                self.authorized(bearer)
            } catch { self.fail(error) }
        }
    }

    private func attach(_ pc: LivePeer) {
        peer = pc
        pc.onClosed = { [weak self] in self?.stop("실시간 연결이 끊겼어요.", true) }
        pc.onData = { [weak self] in self?.receive($0) }
        pc.onPicture = { [weak self] stamp, width, height in
            guard let self, let pending = self.offered, pending.stamp == stamp,
                  !self.stopped, !self.acting, self.wire?.hold == nil else { return }
            self.offered = nil
            self.pictures = self.pictures.filter { $0.value.taken.duration(to: .now) < .seconds(3) }
            self.pictures[stamp] = LivePicture(stamp: stamp, width: width, height: height,
                                               page: pending.page, taken: pending.taken, preview: pending.jpeg)
            if let jpeg = pending.jpeg {
                self.preview?.draw(jpeg)
                for key in self.pictures.keys.sorted().dropLast(4) { self.pictures[key]?.preview = nil }
            }
            if self.stage != .sharing {
                self.stage = .sharing
                self.show("\(self.target.rawValue) 화면을 공유하고 있어요. Skyride로 돌아오면 종료돼요.")
            }
        }
    }

    #if targetEnvironment(simulator)
    func startLoopback(_ pc: LivePeer, session: String) {
        attach(pc)
        wire = LiveProtocol(session: session)
    }
    #endif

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
        preview?.closed = {}
        preview?.stop()
        preview = nil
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
        guard !stopped else { return }
        if let issue = error as? LiveIssue {
            if issue == .access { forgetLogin() }
            stop(issue.localizedDescription, true)
        } else if error is RunnerError {
            stop("iCTRL 응답을 확인하지 못했어요. 실행기 알림과 기기 연결을 확인해 주세요.", true)
        } else if error is LivePeer.Failure || error is URLError {
            stop("실시간 통신이 끊겼어요. 네트워크를 확인하고 다시 시작해 주세요.", true)
        } else {
            stop((error as? ControlIssue)?.errorDescription ?? "실시간 연결에 실패해 공유를 중단했어요.", true)
        }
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
            case .label(let text): if started && wire?.hold == nil { show("Skydive · " + text) }
            case .reply(let packet): try send(packet)
            case .pause:
                interrupt()
                preview?.clear()
                updateAudio()
                stage = .paused
                show("화면과 마이크 전송을 일시 중지했어요.")
            case .resume:
                stage = .opening
                updateAudio()
                show("선택한 앱을 다시 확인하고 있어요.")
            case .commands(let steps):
                if let end = steps.first(where: { $0.kind == "computer.hangup" }) {
                    interrupt()
                    try send(end.receipt("succeeded"))
                    stop()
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
                self.stage = .opening
                self.show("세션이 열렸어요. \(self.target.rawValue) 앱을 확인해요.")
                #if !targetEnvironment(simulator)
                guard UIApplication.shared.applicationState == .active else {
                    throw ControlIssue("다른 앱으로 전환되어 연결을 종료했어요.")
                }
                #endif
                self.started = true
                self.updateAudio()
                let opening = self.revision
                if let preview = self.preview {
                    preview.closed = { [weak self] in self?.stop() }
                    let opened = await preview.start()
                    try Task.checkCancellation()
                    guard self.revision == opening, self.wire?.hold == nil else { throw LiveProtocol.bad }
                    if !opened { self.previewUnavailable() }
                }
                _ = try await self.driver.perform(.init(target: self.target, action: .open), activate: true)
                guard opening == self.revision else { throw LiveProtocol.bad }
                var transitions = 0
                while !self.stopped {
                    try Task.checkCancellation()
                    guard peer.open && peer.peer.connectionState == .connected else { throw LiveProtocol.bad }
                    if self.wire?.hold == nil && !self.acting {
                        let version = self.revision
                        let taken = ContinuousClock.now
                        let nextFrame = try await self.driver.liveFrame(self.target)
                        // A concurrent action invalidates this sample, including
                        // its transition signal. Keep the confirmed tap visible.
                        guard version == self.revision, !self.acting, !self.stopped, self.wire?.hold == nil else { continue }
                        guard let (page, jpeg) = nextFrame else {
                            transitions += 1
                            guard transitions <= 3 else { throw ControlIssue("화면이 계속 바뀌어 공유를 끝냈어요.") }
                            self.forgetFrames()
                            self.preview?.clear()
                            try await Task.sleep(for: .milliseconds(130))
                            continue
                        }
                        transitions = 0
                        let stamp = PictureClock.ntp()
                        self.offered = (stamp, page, taken, self.preview?.enabled == true ? jpeg : nil)
                        try await peer.transmit(jpeg, stamp: stamp) {
                            !self.stopped && self.revision == version && self.wire?.hold == nil &&
                                taken.duration(to: .now) < .seconds(3)
                        }
                        if self.offered?.stamp == stamp { throw ControlIssue("화면 전송이 지연되어 공유를 끝냈어요.") }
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
                    if step.kind == "computer.stop" {
                        self.forgetFrames()
                        try self.send(step.receipt("succeeded"))
                        continue
                    }
                    let status = try await self.apply(step)
                    try Task.checkCancellation()
                    if status != "succeeded" { self.skipped += 1 }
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
            if let jpeg = picture.preview, let mark = CursorMark(x: Double(x), y: Double(y),
                in: Frame(x: 0, y: 0, width: Double(picture.width), height: Double(picture.height)), kind: .aim) {
                preview?.draw(jpeg, mark: mark)
            }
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
            if let text = cmd["text"]?.stringValue { show("Skydive · " + String(text.prefix(320))) }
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
        let actionRevision = revision
        _ = try await driver.perform(order, activate: false, matching: picture.page, screen: screen) { [weak self] mark in
            guard let self, self.revision == actionRevision, !self.stopped, self.wire?.hold == nil else { return }
            self.onTap(mark)
            if let jpeg = picture.preview { self.preview?.draw(jpeg, mark: mark) }
        }
        actions += 1
        return "succeeded"
    }
}
