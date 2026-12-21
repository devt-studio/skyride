import SwiftUI
import Network

@MainActor
final class Controller: ObservableObject {
    enum State { case offline, connecting, connected }
    @Published var state = State.offline
    @Published var target = Destination.settings {
        didSet { if oldValue != target { items = []; result = ""; proposal = nil; taps = []; outcome = "" } }
    }
    @Published private(set) var items = [String]()
    @Published var draft = ""
    @Published var result = ""
    @Published var failure = false
    @Published var listening = false
    @Published var partial = ""
    @Published var running = false
    @Published var saved = Pairing.load() != nil
    @Published private(set) var viaPhone = false
    @Published private(set) var live = false
    @Published private(set) var stage = SkydiveCall.Stage.login
    @Published private(set) var muted = false
    @Published private(set) var notices = false
    @Published private(set) var deadline: Date?
    @Published private(set) var hasLogin = false
    @Published private(set) var outcome = ""
    @Published var showCursor = false
    @Published private(set) var previewFailed = false
    @Published private(set) var taps: [CursorMark] = []
    let preview = CallPreview()
    func clearTaps() { taps = [] }
    private func rememberTap(_ mark: CursorMark) {
        taps = Array((taps + [mark]).suffix(5))
    }
    private let controls = LiveControls()
    private var grant: LiveGrant?
    private var connectionEnd: ContinuousClock.Instant?
    private var call: SkydiveCall?
    func returnedToApp() { call?.returnedToApp() }
    func forgetLogin() { grant = nil; hasLogin = false }
    func interrupted() {
        if live { call?.stop("오디오 사용이 중단되어 화면과 음성 공유를 끝냈어요.", true) }
    }
    func enableNotices() async {
        notices = await controls.permitted(request: true)
        if !notices { report("설정에서 Skyride 알림과 알림 센터를 허용해 주세요.", failed: true) }
    }
    func mute(_ value: Bool) {
        guard let call, live else { return }
        call.setMuted(value)
        muted = value
        refreshControls()
    }
    private func refreshControls() {
        guard notices, live, stage == .sharing || stage == .paused else { return }
        controls.display(muted: muted, paused: stage == .paused) { [weak self] value in
            if let value { self?.mute(value) } else { self?.call?.stop() }
        }
    }
    func startLive(keepLogin: Bool = false) {
        if state == .offline && saved {
            connect(thenStart: true, keepLogin: keepLogin)
            return
        }
        guard let phone, state == .connected, !running, !listening, !live else { return }
        guard let connectionEnd, ContinuousClock.now < connectionEnd else { finish(); return }
        guard UIApplication.shared.applicationState == .active else {
            report("앱으로 돌아와 다시 시작해 주세요.", failed: true)
            return
        }
        cancel()
        let connection = SkydiveCall(driver: phone, target: target)
        call = connection
        taps = []
        previewFailed = false
        if showCursor {
            connection.preview = preview
            connection.previewUnavailable = { [weak self] in self?.previewFailed = true }
        }
        connection.onTap = { [weak self] mark in self?.rememberTap(mark) }
        stage = .login
        muted = false
        outcome = ""
        running = true
        live = true
        connection.changed = { [weak self] stage in
            self?.stage = stage
            self?.refreshControls()
        }
        connection.forgetLogin = { [weak self] in self?.forgetLogin() }
        if keepLogin {
            connection.authorized = { [weak self] grant in
                self?.grant = grant
                self?.hasLogin = true
            }
        }
        connection.show = { [weak self] in self?.report($0, failed: false) }
        connection.ended = { [weak self, weak connection] line, failed in
            guard let self, let connection, self.call === connection else { return }
            self.controls.dismiss()
            self.live = false
            self.call = nil
            self.running = false
            self.muted = false
            if connection.actions + connection.skipped > 0 {
                self.outcome = "실행한 조작 \(connection.actions)회 · 건너뛰거나 거절한 명령 \(connection.skipped)개"
            }
            self.report(line, failed: failed)
        }
        connection.begin(grant: grant)
    }
    @Published var useAI = false
    @Published var includeImage = false
    @Published var allowOCR = false
    @Published var proposal: String?
    @Published var candidate: Destination?
    @Published private var extra: Destination?
    var choices: [Destination] { Destination.allCases + (extra.map { [$0] } ?? []) }
    private var proposedScreen: [String] = []
    private let voice = Voice()
    private var channel: Channel?
    private var phone: PhoneDriver?
    private var job: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var generation = UUID()
    private var background = UIBackgroundTaskIdentifier.invalid
    private var pending: CheckedContinuation<Packet, Error>?

    init() {
        Task { [weak self] in
            guard let self else { return }
            self.notices = await self.controls.permitted()
        }
        voice.onPartial = { [weak self] in self?.partial = $0 }
        voice.onText = { [weak self] in self?.submit($0) }
        voice.onFailure = { [weak self] line in
            guard let self else { return }
            if self.listening && self.running { self.cancel() }
            self.listening = false
            self.partial = ""
            self.report(line, failed: !line.hasSuffix("마쳤어요."))
        }
        let env = ProcessInfo.processInfo.environment
        guard let port = env["SONKKEUT_PORT"].flatMap(NWEndpoint.Port.init),
              let token = env["SONKKEUT_SESSION"].flatMap(UUID.init(uuidString:)) else { return }
        state = .connecting
        let link = Channel(NWConnection(host: "127.0.0.1", port: port, using: Channel.parameters()))
        channel = link
        link.onMessage = { [weak self] packet in
            guard let self else { return }
            if case .ready = packet { self.state = .connected; return }
            self.pending?.resume(returning: packet)
            self.pending = nil
        }
        link.onClose = { [weak self] in
            self?.channel = nil
            self?.finish()
        }
        link.start()
        link.send(.hello(token))
    }

    func connect(thenStart: Bool = false, keepLogin: Bool = false) {
        guard state == .offline else { return }
        let selected = target
        let id = UUID()
        generation = id
        state = .connecting
        report(saved ? "저장된 연결을 확인해요." : "iCTRL 알림을 길게 눌러 Skyride 요청만 승인해 주세요.", failed: false)
        job = Task { [weak self] in
            guard let self else { return }
            let cached = Pairing.load()
            let client = RunnerClient(credentials: cached)
            do {
                if cached == nil {
                    let grant = try await client.pair(clientName: "Skyride")
                    try Task.checkCancellation()
                    try Pairing.save(grant)
                    self.saved = true
                }
                let phone = PhoneDriver(client: client)
                try await phone.ensureUnlocked()
                guard self.generation == id else { return }
                self.phone = phone
                self.viaPhone = true
                self.state = .connected
                self.deadline = Date().addingTimeInterval(600)
                self.connectionEnd = .now.advanced(by: .seconds(600))
                self.report("이 iPhone에 연결됐어요. 10분 동안 사용할 수 있어요.", failed: false)
                self.expiry = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(600))
                    if !Task.isCancelled {
                        self?.finish()
                        self?.report("10분이 지나 연결과 공유를 종료했어요.", failed: false)
                    }
                }
                if thenStart && selected == self.target { self.startLive(keepLogin: keepLogin) }
            } catch {
                guard self.generation == id else { return }
                self.state = .offline
                let message: String
                switch error {
                case RunnerError.pairingDenied: message = "연결 승인이 취소됐어요."
                case RunnerError.unauthorized: message = "저장된 연결을 지운 뒤 다시 승인해 주세요."
                case RunnerError.pairingBusy: message = "다른 승인 요청이 있어요. 잠시 후 다시 시도해 주세요."
                case is ControlIssue: message = error.localizedDescription
                default: message = "iCTRL 실행기를 켜고 개발자 디스크 이미지가 준비됐는지 확인해 주세요."
                }
                self.report(message, failed: true)
            }
        }
    }
    func removeCredentials() {
        finish()
        do { try Pairing.remove(); saved = false; result = "이 기기에서 연결 정보를 지웠어요." }
        catch { report(error.localizedDescription, failed: true) }
    }
    func report(_ text: String, failed: Bool) { result = text; failure = failed }
    func toggleVoice() async {
        if listening { stopVoice() }
        else if state == .connected { listening = true; await voice.start() }
    }
    func stopVoice() { voice.stop(); listening = false; partial = "" }

    func finish() {
        expiry?.cancel()
        cancel()
        forgetLogin()
        deadline = nil
        connectionEnd = nil
        taps = []
        previewFailed = false
        showCursor = false
        channel?.send(.finish)
        phone = nil
        viaPhone = false
        state = .offline
        useAI = false
        includeImage = false
        allowOCR = false
        if target == extra { target = .settings }
        extra = nil
        report("Skyride 연결이 끝났어요.", failed: false)
    }
    func forget() {
        if viaPhone || state == .connecting { finish() } else { cancel() }
        result = ""
    }
    func clearItems() { items = []; voice.silence() }
    func select(_ label: String) {
        guard items.contains(label) else { return }
        begin([Order(target: target, action: .tap(label))], recheck: items)
    }
    func acceptApp(_ app: Destination) {
        guard viaPhone, state == .connected else { return }
        if !Destination.allCases.contains(app) { extra = app }
        target = app
        candidate = nil
        let line = "\(app.rawValue) 앱을 선택했어요."
        report(line, failed: false)
        if listening { voice.speak(line) }
    }

    func chooseForeground(afterSwitch: Bool) {
        guard let phone, state == .connected, !running else { return }
        let id = UUID()
        generation = id
        if afterSwitch { stopVoice() }
        running = true
        proposal = nil
        clearItems()
        draft = ""
        report(afterSwitch ? "8초 안에 원하는 앱으로 이동하고 선택이 끝나면 Skyride로 돌아오세요." : "현재 앱을 확인해요.", failed: false)
        background = UIApplication.shared.beginBackgroundTask(withName: "앱 선택") { [weak self] in
            Task { @MainActor in if self?.generation == id { self?.cancel() } }
        }
        job = Task { [weak self] in
            guard let self else { return }
            defer { if self.generation == id { self.complete() } }
            do {
                if afterSwitch { try await Task.sleep(for: .seconds(8)) }
                let app = try await phone.foreground()
                try Task.checkCancellation()
                if afterSwitch {
                    self.candidate = app
                    self.report("이 기기에서 선택할 앱을 확인해 주세요.", failed: false)
                } else { self.acceptApp(app) }
            } catch {
                guard self.generation == id else { return }
                let line = "앱을 선택하지 못했어요. Skyride에서 다시 선택해 주세요."
                self.stopVoice()
                self.report(line, failed: true)
                self.voice.speak(line)
            }
        }
    }
    func submit(_ text: String) {
        guard state == .connected, !running, candidate == nil else { voice.resume(); return }
        if viaPhone, text.key == "이앱선택" {
            chooseForeground(afterSwitch: UIApplication.shared.applicationState != .background)
        } else if ["화면글자읽기", "화면글자읽어", "화면글자읽어줘", "글자읽어줘", "글자읽기"].contains(text.key) {
            guard viaPhone, allowOCR else {
                let line = "iCTRL 연결 후 사용 방법에서 화면 글자 읽기를 켜 주세요."
                report(line, failed: true)
                if listening { voice.speak(line) }
                return
            }
            begin([], recognizeText: true)
        } else if text.key == "계속", let label = proposal {
            begin([Order(target: target, action: .tap(label))], recheck: proposedScreen)
        } else if let orders = Commands.steps(text, selected: target) {
            begin(orders)
        } else if useAI && Planner.available && !text.trimmed.isEmpty && text.count <= 180 && !Order.restricted(text) {
            let (app, goal) = Order.split(text, selected: target)
            target = app
            begin([], goal: goal)
        } else {
            report("‘일반 눌러’처럼 말해 주세요. 전송·결제 등은 직접 진행해 주세요.", failed: true)
            if listening { voice.speak("명령을 확인해 주세요.") }
        }
    }

    func cancel() {
        call?.stop()
        generation = UUID()
        job?.cancel()
        job = nil
        stopVoice()
        if pending != nil {
            pending?.resume(throwing: CancellationError())
            pending = nil
            channel?.close()
        }
        items = []
        draft = ""
        proposal = nil
        candidate = nil
        proposedScreen = []
        outcome = ""
        complete()
        report("중지했어요. 이미 시작한 동작은 완료될 수 있어요.", failed: false)
    }

    private func begin(_ orders: [Order], goal: String? = nil, recheck: [String]? = nil, recognizeText: Bool = false) {
        guard state == .connected, !running, orders.allSatisfy(\.isAllowed) else { return }
        taps = []
        outcome = ""
        previewFailed = false
        let id = UUID()
        generation = id
        target = orders.first?.target ?? target
        proposal = nil
        proposedScreen = []
        clearItems()
        draft = ""
        running = true
        voice.resume()
        report("\(target.rawValue) 앱을 확인하고 있어요.", failed: false)
        background = UIApplication.shared.beginBackgroundTask(withName: "Skyride 명령") { [weak self] in
            Task { @MainActor in if self?.generation == id { self?.cancel() } }
        }
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(55))
            guard !Task.isCancelled, self?.generation == id else { return }
            self?.cancel()
        }
        job = Task { [weak self] in
            guard let self else { return }
            defer { if self.generation == id { self.complete() } }
            do {
                if recognizeText, let phone = self.phone, self.allowOCR {
                    _ = try await self.request(.init(target: self.target, action: .open), activate: true)
                    let page = try await phone.snapshot(self.target)
                    let data = try await phone.image(for: self.target, expecting: page.labels)
                    let text = try await ScreenText.recognize(data)
                    try Task.checkCancellation()
                    guard try await phone.foreground() == self.target else { throw ControlIssue("앱이 바뀌어 멈췄어요.") }
                    self.report(text, failed: false)
                    self.voice.speak(text)
                    return
                }
                if let goal { try await self.navigate(goal); return }
                if let recheck, try await self.read(true) != recheck { throw ControlIssue("화면이 바뀌어 멈췄어요.") }
                for (index, order) in orders.enumerated() {
                    let answer = try await self.request(order, activate: index == 0 && recheck == nil)
                    if index == orders.count - 1 { self.present(answer) }
                }
            } catch {
                guard self.generation == id else { return }
                let msg = (error as? ControlIssue)?.errorDescription ?? "실행 결과를 확인하지 못했어요. 화면과 연결 상태를 확인해 주세요."
                self.report(msg, failed: true)
                if self.listening { self.voice.speak(msg) }
            }
        }
    }

    private func request(_ order: Order, activate: Bool) async throws -> Packet {
        try Task.checkCancellation()
        let answer: Packet
        if let phone {
            let id = generation
            answer = try await phone.perform(order, activate: activate) { [weak self] mark in
                guard let self, self.generation == id, !self.live else { return }
                self.rememberTap(mark)
            }
        }
        else if let channel {
            answer = try await withCheckedThrowingContinuation { continuation in
                pending = continuation
                channel.send(activate ? .run(order) : .follow(order))
            }
        } else { throw ControlIssue("실행기와 연결해 주세요.") }
        try Task.checkCancellation()
        if case .result(let msg, false) = answer { throw ControlIssue(msg) }
        return answer
    }
    private func present(_ answer: Packet) {
        switch answer {
        case .result(let message, let ok): report(message, failed: !ok); voice.resume()
        case .items(let labels): items = labels; result = ""; voice.speak(labels.joined(separator: ", "))
        default: break
        }
    }
    private func read(_ activate: Bool) async throws -> [String] {
        let answer = try await request(.init(target: target, action: .read), activate: activate)
        guard case .items(let labels) = answer else { throw ControlIssue("화면을 읽지 못했어요.") }
        return labels
    }

    private func navigate(_ goal: String) async throws {
        var history: [String] = []
        for step in 0...3 {
            let labels = try await read(step == 0)
            let image = includeImage ? try await phone?.image(for: target, expecting: labels) : nil
            let (choice, message) = try await Planner.next(goal: goal, labels: labels, image: image, history: history)
            try Task.checkCancellation()
            guard let label = choice else {
                report(message, failed: false)
                voice.speak(message)
                return
            }
            // Automatic model actions are limited to navigation in known system menus.
            guard target == .settings, ["일반", "정보", "디스플레이 및 밝기", "손쉬운 사용", "배터리", "화면 밝기", "검색"].contains(label), step < 3 else {
                proposal = label
                proposedScreen = labels
                let question = "‘\(label)’ 항목을 누를까요? ‘스카이라이드 계속’이라고 말하거나 Skyride에서 확인해 주세요."
                report(question, failed: false)
                voice.speak(question)
                return
            }
            guard try await read(false) == labels else { throw ControlIssue("화면이 바뀌어 멈췄어요.") }
            _ = try await request(.init(target: target, action: .tap(label)), activate: false)
            history.append(label)
        }
    }

    private func complete() {
        timeout?.cancel()
        running = false
        if background != .invalid {
            UIApplication.shared.endBackgroundTask(background)
            background = .invalid
        }
    }
}
