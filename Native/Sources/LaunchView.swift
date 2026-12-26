import SwiftUI

struct LaunchView: View {
    @ObservedObject var phone: FlightModel
    let close: () -> Void
    @StateObject private var launcher = LocalLauncher()
    @Environment(\.scenePhase) private var scene
    @State private var name = ""
    @FocusState private var typing: Bool

    var body: some View {
        List {
            Section {
                Text("“스카이라이드, 계산기 열어 줘”")
                    .font(.title3.bold())
                Text("앱 이름을 바꿔 말해도 돼요. 화면을 공유하지 않고 이 iPhone에서 음성을 인식해요.")
                if launcher.listening {
                    Button("듣기 중지", action: launcher.stop)
                } else {
                    Button("명령 듣기") { typing = false; launcher.listen() }
                        .disabled(launcher.running)
                }
            }
            Section("직접 선택") {
                Button("계산기 열기") { launch("계산기") }
                TextField("앱 이름", text: $name)
                    .focused($typing)
                    .submitLabel(.go)
                    .onSubmit { launch(name) }
                Button("앱 열기") { launch(name) }
                    .disabled(LaunchRequest(name: name) == nil)
            }.disabled(launcher.running || launcher.listening)
            Section {
                Text(launcher.message)
                if launcher.running { Button("취소", role: .cancel, action: launcher.stop) }
                Button("돌아가기") { launcher.stop(); close() }.disabled(launcher.running)
            }
        }
        .navigationTitle("앱 열기")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { phone.busy = true }
        .onDisappear { launcher.stop(); phone.busy = false }
        .onChange(of: scene) { _, phase in
            if phase == .background { launcher.leftApp() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            launcher.stop()
        }
    }

    private func launch(_ text: String) {
        typing = false
        if let request = LaunchRequest(name: text) { launcher.launch(request) }
    }
}

@MainActor
private final class LocalLauncher: ObservableObject {
    @Published var message = "‘명령 듣기’를 누르고 말해 주세요."
    @Published var listening = false
    @Published var running = false
    private let voice = Voice()
    private var task: Task<Void, Never>?
    private var connector: FlightConnector?
    private var sending = false
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func listen() {
        guard !listening && !running else { return }
        listening = true
        message = "듣고 있어요."
        voice.onPartial = { [weak self] line in
            if !line.isEmpty { self?.message = line }
        }
        voice.onFailure = { [weak self] reason in
            self?.listening = false
            self?.message = reason
        }
        voice.onText = { [weak self] line in
            guard let self, listening else { return }
            voice.stop()
            listening = false
            guard let request = LaunchRequest(spoken: line) else {
                message = "‘스카이라이드, 계산기 열어 줘’처럼 말해 주세요."
                return
            }
            launch(request)
        }
        task = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await voice.start()
        }
    }

    func stop() {
        if listening { voice.stop(); listening = false; message = "듣기를 멈췄어요." }
        task?.cancel()
        connector?.driver.stop()
    }

    func leftApp() {
        if !sending { stop() }
    }

    func launch(_ request: LaunchRequest) {
        guard !running, !listening, UIApplication.shared.applicationState == .active else { return }
        running = true
        message = "‘\(request.name)’ 앱을 여는 중이에요."
        task = Task { [weak self] in await self?.perform(request) }
    }

    private func active(_ seconds: Double) async throws {
        var gate = StartGate()
        let until = now + seconds
        repeat {
            try Task.checkCancellation()
            if gate.sample(active: UIApplication.shared.applicationState == .active, at: now) { return }
            try await Task.sleep(for: .milliseconds(60))
        } while now < until
        throw FlightFault.panelOpen
    }

    private func perform(_ request: LaunchRequest) async {
        let path = FlightPath()
        let link = FlightConnector(route: RecoveryTunnel(), driver: FlightDriver(), path: path, host: .init(
            check: { try Task.checkCancellation() },
            waitActive: { [weak self] in try await self?.active($0) },
            say: { [weak self] in self?.message = $0 }))
        connector = link
        var background = UIBackgroundTaskIdentifier.invalid
        do {
            try Task.checkCancellation()
            let pairing = try PairStore.read()
            try await link.route.start(service: FlightPort.remembered() ?? FlightPort.usual)
            try await active(5)
            try await link.open(pairing)
            let target: String?
            if let known = request.knownBundle { target = known }
            else { target = await link.driver.resolve(request.name) }
            guard let target, target != Bundle.main.bundleIdentifier else {
                throw FlightFault.session("‘\(request.name)’ 앱을 찾지 못했어요. 홈 화면의 이름을 확인하세요.")
            }
            try Task.checkCancellation()
            guard UIApplication.shared.applicationState == .active, UIApplication.shared.isProtectedDataAvailable,
                  link.route.connected else { throw FlightFault.panelOpen }
            background = UIApplication.shared.beginBackgroundTask(withName: "Skyride local launch") { [weak self] in self?.stop() }
            sending = true
            let sent = await link.driver.issue(.open(request.name), app: target, before: now + 4)
            message = sent == .sent ? "‘\(request.name)’ 앱에 열기 요청을 보냈어요." : "앱을 열었는지 확인할 수 없어요."
        } catch is CancellationError {
            message = "앱 열기를 취소했어요."
        } catch {
            message = (error as? FlightFault)?.message ?? "기기 연결을 다시 확인해 주세요."
        }
        link.driver.stop()
        await link.driver.close()
        let closed = await Task { @MainActor in await link.route.close() }.value
        if !closed { message = "설정에서 Skyride Local VPN이 종료됐는지 확인하세요." }
        path.close()
        if background != .invalid { UIApplication.shared.endBackgroundTask(background) }
        connector = nil
        task = nil
        sending = false
        running = false
    }
}
