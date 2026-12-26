import SwiftUI
import AVFAudio

enum SharePanel {
    static let steps = ["마이크를 켜세요.", "전체 화면 공유를 선택하세요.", "창 바깥을 눌러 닫으세요."]
}

enum SpeechChoice {
    static let speaks = "flight.speaks"
    static var aloud: Bool { UserDefaults.standard.bool(forKey: speaks) }
    static var open: Bool { true }
}

@main
struct Skyride: App {
    init() { UserDefaults.standard.register(defaults: [TypingLayout.preference: TypingLayout.screen.id]) }

    var body: some Scene {
        WindowGroup { NativeHome(live: ControlHost.live, phone: ControlHost.setup) }
    }
}

struct NativeHome: View {
    @ObservedObject var live: FlightLive
    @ObservedObject var phone: FlightModel
    @Environment(\.scenePhase) private var scene
    @AppStorage("flight.completedSetup") private var completed = false
    @AppStorage(SpeechChoice.speaks) private var speaks = false
    @AppStorage(TypingLayout.preference) private var layout = TypingLayout.screen.id
    @State private var login: AuthorizationPage?
    @State private var testing = false
    @State private var local = false
    @State private var draft = ""
    @State private var forget = false
    @State private var micDenied = false
    @Environment(\.colorScheme) private var scheme
    private var idle: Bool { live.phase == .idle && !live.signingIn && !phone.pairing && !phone.busy }
    private var repair: Bool { live.needsPairing || phone.repairSuggested || fault?.fix == .pair }
    private var ready: Bool { phone.paired && !repair && (completed || live.readyForLogin) }
    private var fault: FlightFault? { phone.fault ?? live.fault }

    var body: some View {
        NavigationStack {
            Group {
                if local {
                    LaunchView(phone: phone) { local = false }
                } else if testing {
                    TouchTest(phone: phone) { testing = false }
                } else {
                    List {
                        if idle, let fault {
                            Section(fault.label) {
                                Text(fault.message)
                                ForEach(fault.steps, id: \.self) { Text(.init($0)) }
                                if fault.fix == .appSettings { settings }
                            }
                        }
                        if idle && ready {
                            Section("로그인 없이 사용") {
                                Button("음성으로 앱 열기") { local = true }
                                    .accessibilityIdentifier("native.local")
                                Button("터치 테스트") { phone.dismissFault(); live.clear(); testing = true }
                            }
                        }
                        if idle { setup } else { running }
                        if idle && phone.paired { options }
                    }
                }
            }
            .navigationTitle("Skyride")
            .tint(scheme == .dark ? Color.mint : Color(red: 0.02, green: 0.32, blue: 0.27))
        }
        .onChange(of: scene, initial: true) { _, phase in
            if phase == .active {
                micDenied = AVAudioApplication.shared.recordPermission == .denied
                live.foreground()
            } else { phone.leaving() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            phone.stop()
            live.locked()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
            live.controls.publish()
        }
        .onChange(of: live.phase) { _, phase in
            if phase == .idle {
                draft = ""
                if live.checked && live.readyForLogin && live.fault == nil { completed = true }
            }
        }
        .onChange(of: phone.pairingRevision) { _, _ in resetSetup() }
        .onChange(of: phone.paired) { _, paired in if !paired { resetSetup() } }
        .onChange(of: live.needsPairing) { _, needed in if needed { completed = false } }
        .onChange(of: live.account.browserURL) { _, url in login = url.map { AuthorizationPage(url: $0) } }
        .sheet(item: $login, onDismiss: {
            if live.account.browserURL != nil { live.cancelSignIn() }
        }) { LoginSheet(url: $0.url).ignoresSafeArea() }
        .onChange(of: CallRequest.shared.asked != nil && scene == .active, initial: true) { _, waiting in
            guard waiting, let action = CallRequest.shared.take() else { return }
            if live.phase == .live && action == .toggle { live.stop() }
            else if idle && ready && live.signedIn && !testing && !local && !forget { start() }
        }
    }

    private var progressText: String {
        switch live.phase {
        case .sharing: return "마이크와 전체 화면을 공유해 주세요."
        case .connecting: return "Skydive에 연결 중이에요. 홈 화면으로 이동할 때까지 기다려 주세요."
        case .stopping: return "연결을 정리하고 있어요."
        default:
            if live.status == "Checking controls…" {
                return live.checking ? "개발자 서비스를 확인하고 있어요." : "화면 제어를 준비하고 있어요."
            }
            return live.checking ? "기기 연결을 확인하고 있어요." : "이 iPhone에 연결하고 있어요."
        }
    }

    private func resetSetup() {
        completed = false
        live.pairingChanged()
    }

    private func start() {
        phone.dismissFault()
        completed = true
        live.start()
    }

    private var settings: some View {
        Button("설정 열기") {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        }
    }

    @ViewBuilder private var setup: some View {
        if !phone.paired || repair {
            Section {
                Label("이 iPhone을 음성으로 조작해요", systemImage: "iphone.gen3")
                    .font(.headline)
                Text("Wi-Fi에 연결하고 로컬 네트워크 접근을 허용하세요. 설정에서 Skyride를 승인하면 다른 앱도 조작할 수 있어요.")
                Button(phone.paired ? "다시 페어링" : "이 iPhone 페어링") {
                    live.clear()
                    phone.pair()
                }.accessibilityIdentifier("native.pair")
            }
        } else if live.supportStep == .offer || !ready {
            Section("기기 연결") {
                Text("로컬 VPN을 허용하세요. 기존 VPN은 끊길 수 있어요. 필요한 경우 개발자 파일 20.5MB를 내려받고 Apple에 기기 정보를 보내 설치해요.")
                if live.supportStep == .offer {
                    Button("개발자 파일 설치", action: live.prepareControls)
                } else {
                    Button("연결 확인", action: check).accessibilityIdentifier("native.check")
                }
            }
        } else if !live.signedIn {
            Section("Skydive") {
                Text("Skydive를 쓸 수 있는 ChatGPT 계정으로 로그인하세요. 로그인 화면에 Codex라고 표시될 수 있어요.")
                Button("ChatGPT 로그인") { phone.dismissFault(); live.signIn(.skydive) }
            }
        } else {
            Section("Skydive") {
                Text("마이크를 켜고 전체 화면을 공유하세요. 알림을 포함한 화면과 목소리가 OpenAI로 전송돼요. 다른 앱으로 이동해도 공유가 이어져요.")
                if micDenied { settings }
                else { Button("음성으로 시작", action: start).accessibilityIdentifier("native.start") }
            }
            if let answer = live.lastAnswer { Section("마지막 답변") { Text(answer) } }
        }
    }

    private func check() {
        completed = false
        phone.dismissFault()
        live.checkConnection()
    }

    @ViewBuilder private var options: some View {
        Section("조작 설정") {
            if ready {
                Toggle("답변 읽어 주기", isOn: $speaks)
                Picker("키보드", selection: $layout) {
                    Text("화면 키보드 · 한글").tag(TypingLayout.screen.id)
                    ForEach(TypingLayout.layouts) { Text($0.name).tag($0.id) }
                }
                Button("연결 다시 확인", action: check)
            }
            if live.signedIn { Button("로그아웃", action: live.signOut) }
            Button("페어링 해제", role: .destructive) { forget = true }
                .confirmationDialog("로컬 VPN과 페어링 정보를 삭제할까요?", isPresented: $forget) {
                    Button("페어링 해제", role: .destructive, action: phone.forget)
                } message: { Text("iOS 설정의 개발자 모드에서도 Skyride를 삭제하세요.") }
        }
    }

    @ViewBuilder private var running: some View {
        if phone.pairing {
            Section("페어링 중") {
                Text(phone.listed ? "설정 → 개인정보 보호 및 보안 → 개발자 모드에서 Skyride를 승인하세요. 재시동하면 앱을 다시 열어 주세요." : "로컬 네트워크 접근을 허용하세요.")
                Button("취소", action: phone.stop)
            }
        } else if live.signingIn {
            Button("로그인 취소", action: live.cancelSignIn)
        } else if phone.busy {
            Text("기기 연결을 정리하고 있어요.")
        } else {
            Section {
                if live.phase == .live {
                    Text("음성으로 조작하려면 홈 화면이나 원하는 앱으로 이동하세요.")
                    Text("공유 중 · \(live.activeSeconds)초").monospacedDigit()
                } else if let progress = live.supportStep.progress {
                    ProgressView("기기 준비 중", value: progress)
                } else {
                    Text(progressText)
                    ForEach(live.todo, id: \.self) { Text(.init($0)) }
                }
                Button(live.phase == .live ? "공유 중지" : "취소", role: .destructive, action: live.stop)
                    .disabled(live.phase == .stopping || live.supportStep == .installing)
            }
            if let ask = live.ask {
                Section {
                    Text(ask.text)
                    Button("허용") { live.allow(true) }
                    Button("거절", role: .destructive) { live.allow(false) }
                }
            } else if live.phase == .live {
                Section {
                    if let answer = live.lastAnswer { Text(answer) }
                    TextField("답장", text: $draft)
                    Button("답장 보내기") { if live.reply(draft) { draft = "" } }
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
