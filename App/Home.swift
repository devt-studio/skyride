import SwiftUI
import AVFAudio

@main
struct Skyride: App {
    var body: some Scene { WindowGroup { Home() } }
}

struct Home: View {
    @StateObject private var model = Controller()
    @State private var details = false
    @State private var cursorGuide = false
    @State private var voiceConsent = false
    @State private var shareConsent = false
    @State private var requestedRunner: Date?
    @State private var pickApp = false
    @FocusState private var typing: Bool
    @Environment(\.colorScheme) private var scheme
    private let ink = Color(red: 0.025, green: 0.23, blue: 0.21)
    private let lime = Color(red: 0.8, green: 0.99, blue: 0.59)
    private var accent: Color { scheme == .dark ? lime : ink }
    private var online: Bool { model.state == .connected }
    private var badge: String {
        switch model.state {
        case .offline: "연결 방법"
        case .connecting: "연결 중"
        case .connected: model.viaPhone ? "iPhone 연결됨" : "Mac 연결됨"
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                HStack {
                    Label("Skyride", systemImage: "waveform")
                        .font(.title2.bold()).foregroundStyle(accent)
                    Spacer()
                    Button { details = true } label: {
                        Label(badge, systemImage: online ? "link" : "questionmark.circle")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(accent.opacity(0.08), in: Capsule())
                    }.accessibilityIdentifier("connection")
                }
                controlPanel
                if !model.live && model.previewFailed {
                    Text("작은 창을 시작하지 못했어요. 탭이 있었다면 아래 위치를 확인하세요.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if !model.live && !model.taps.isEmpty { tapSummary }
                if canStart && !model.live && !model.running {
                    Toggle(isOn: $model.showCursor) {
                        Label("커서 작은 창", systemImage: "pip.enter").font(.subheadline.bold())
                        Text(CallPreview.supported ? "Live 중 공유 화면에 화살표와 탭 표시를 띄워요. 창이 가리면 옮겨 주세요." : "이 기기에서는 조작 후 탭 위치를 확인할 수 있어요.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }.disabled(!CallPreview.supported).accessibilityIdentifier("cursor")
                }
                if !model.result.isEmpty && !model.live && model.state != .connecting {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(model.result, systemImage: model.failure ? "exclamationmark.circle" : model.running ? "clock" : "checkmark.circle")
                            .font(.subheadline).foregroundStyle(model.failure ? Color.orange : accent)
                            .textSelection(.enabled).accessibilityIdentifier("result")
                        if !model.outcome.isEmpty { Text(model.outcome).font(.footnote).foregroundStyle(.secondary) }
                    }
                }
                if model.state == .offline {
                    if model.saved {
                        Button("iPhone에만 다시 연결") { model.connect() }.accessibilityIdentifier("pair")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("처음 연결할 때").font(.headline)
                            Spacer()
                            Button("커서 미리 보기") { cursorGuide = true }
                                .accessibilityIdentifier("cursor-guide").frame(minHeight: 44)
                        }
                        Label("실행기 알림에서 ‘This device only’를 확인하세요.", systemImage: "1.circle")
                        Label("직접 요청한 페어링 알림을 길게 눌러 Allow를 선택하세요.", systemImage: "2.circle")
                        HStack {
                            Button("iCTRL 실행기 열기") {
                                requestedRunner = .now
                                if let url = URL(string: "ictrl://start?callback=skyride://returned") {
                                    UIApplication.shared.open(url) { opened in
                                        if !opened {
                                            requestedRunner = nil
                                            model.report("iCTRL 실행기를 설치하고 개발자 모드를 확인해 주세요.", failed: true)
                                        }
                                    }
                                }
                            }.accessibilityIdentifier("runner")
                            Spacer()
                            Button("준비 방법 보기") { details = true }
                        }.fontWeight(.semibold).frame(minHeight: 44)
                    }.font(.subheadline).padding(.horizontal, 5)
                } else if online && model.running && !model.live {
                    Button("작업 중지", role: .destructive) { model.cancel() }
                        .frame(minHeight: 44)
                } else if online && !model.live {
                    if model.viaPhone {
                        if !model.notices {
                            Button { Task { await model.enableNotices() } } label: {
                                Label("알림 센터에서 음소거·중지 사용", systemImage: "bell.badge")
                            }.frame(minHeight: 44)
                        }
                        HStack {
                            Button("목록에 없는 앱 선택") { pickApp = true }
                            Spacer()
                            Button("앱 열기") { model.submit("열기") }.accessibilityIdentifier("open")
                            if model.hasLogin { Button("로그인 지우기") { model.forgetLogin() } }
                        }
                    }
                    HStack {
                        Button { details = true } label: {
                            Label(model.useAI ? "기기 내 AI 사용 중" : "사용 방법", systemImage: model.useAI ? "sparkles" : "book.closed")
                        }
                        Spacer()
                        Button("연결 종료") { model.finish() }
                    }.font(.subheadline)
                }
                if !model.live && online {
                    HStack {
                        Text("기기 내 명령").font(.headline)
                        Spacer()
                        Button {
                            typing = false
                            if model.listening { model.cancel() }
                            else { voiceConsent = true }
                        } label: {
                            Label(model.listening ? "듣기 중지" : "음성 명령", systemImage: model.listening ? "stop.fill" : "mic.fill")
                        }.disabled(model.running && !model.listening)
                    }
                    if model.listening { Text(model.partial.isEmpty ? "“스카이라이드, 화면 읽어 줘”" : model.partial).font(.subheadline) }
                    commandBox
                }
                if let proposed = model.proposal {
                    HStack {
                        Button("‘\(proposed)’ 누르기") { model.submit("계속") }
                        Spacer()
                        Button("취소") { model.cancel() }
                    }
                }
                if !model.items.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("읽은 항목").font(.headline)
                            Spacer()
                            Button("지우기") { model.clearItems() }.font(.subheadline)
                        }
                        Text("항목을 누르면 선택한 앱에서 다시 찾아요.").font(.footnote).foregroundStyle(.secondary)
                        ForEach(model.items, id: \.self) { item in
                            Button { model.select(item) } label: {
                                HStack {
                                    Text(item).multilineTextAlignment(.leading).lineLimit(2)
                                    Spacer()
                                    Image(systemName: "hand.tap")
                                }.padding(.horizontal, 13).frame(minHeight: 46)
                                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13))
                            }.accessibilityIdentifier("item-" + item).disabled(!online || model.running || !Order(target: model.target, action: .tap(item)).isAllowed)
                        }
                    }
                }
                if online && !model.live { quickActions }
            }.padding(.horizontal, 19).padding(.top, 10).padding(.bottom, 24)
        }
        .background((scheme == .dark ? Color(white: 0.07) : Color(red: 0.95,green: 0.964,blue: 0.945)).ignoresSafeArea())
        .tint(accent)
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $details) { Guide(model: model) }
        .sheet(isPresented: $cursorGuide) { CursorGuide() }
        .alert("화면과 마이크를 OpenAI에 공유할까요?", isPresented: $shareConsent) {
            Button("취소", role: .cancel) {}
            if model.hasLogin {
                Button("공유 시작") { model.startLive() }
                Button("다른 계정으로 로그인") { model.forgetLogin(); model.startLive() }
            } else {
                Button("한 번만 로그인하고 시작") { model.startLive() }
                Button("이번 연결 동안 로그인 유지") { model.startLive(keepLogin: true) }
            }
        } message: {
            Text("비공식 연결입니다. 로그인에 Codex가 표시될 수 있고 세션은 macOS로 요청해요. 최대 10분간 \(model.target.rawValue) 화면과 마이크 음성을 OpenAI에 보내며 탭·스크롤·입력이 가능해요. \(model.showCursor ? "커서 작은 창도 캡처될 수 있어요. " : "")로그인 유지를 선택하면 현재 기기 연결 동안만 메모리에 보관해요. Skyride로 돌아오면 공유가 끝나요.")
        }
        .onOpenURL { url in
            guard url.absoluteString == "skyride://returned", let requestedRunner,
                  Date().timeIntervalSince(requestedRunner) < 45, model.state == .offline else { return }
            self.requestedRunner = nil
            model.connect()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
            if let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
               raw == AVAudioSession.InterruptionType.began.rawValue { model.interrupted() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            model.returnedToApp()
        }
        .alert("다른 앱 선택", isPresented: $pickApp) {
            Button("취소", role: .cancel) {}
            Button("시작") { model.chooseForeground(afterSwitch: true) }
        } message: {
            Text("시작 후 원하는 앱을 열어 두세요. 8초 뒤 앞에 열린 앱의 식별자만 확인해요. Skyride에 돌아와 선택을 마쳐 주세요.")
        }
        .alert("이 앱을 선택할까요?", isPresented: Binding(get: { model.candidate != nil }, set: { if !$0 { model.candidate = nil } }), presenting: model.candidate) { app in
            Button("취소", role: .cancel) { model.cancel() }
            Button("선택") { model.acceptApp(app) }
        } message: { app in
            Text("\(app.bundle)\n이번 연결에서 이 앱에 화면 읽기, 누르기, 입력 명령을 보낼 수 있어요.")
        }
        .alert("10분 동안 명령 듣기", isPresented: $voiceConsent) {
            Button("취소", role: .cancel) {}
            Button("듣기 시작") { Task { await model.toggleVoice() } }
        } message: {
            Text("다른 앱에서도 마이크를 사용해요. “스카이라이드, 일반 눌러”처럼 Skyride로 시작하면 바로 실행해요. “스카이라이드, 멈춰”라고 말하거나 여기서 중지할 수 있어요.")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            model.forget()
        }
    }

    private var canStart: Bool {
        model.viaPhone || (model.state == .offline && model.saved)
    }
    private var headline: String {
        if model.live { return model.stage.rawValue }
        if model.state == .connecting { return "iPhone 연결 중" }
        if online && !model.viaPhone { return "기기 내 명령" }
        return "Skydive Live"
    }
    private var prompt: String {
        if model.live || model.state == .connecting { return model.result }
        if canStart { return "선택한 앱의 화면과 마이크 음성을 OpenAI에 공유해요." }
        if online { return "Mac 테스트 연결에서는 기기 내 명령을 사용할 수 있어요." }
        return "이 iPhone에서 화면을 읽고 탭을 실행하는 iCTRL 앱을 연결하세요."
    }
    private var controlPanel: some View {
        VStack(spacing: 16) {
            if canStart || online {
                HStack {
                    Menu {
                        Picker("조작할 앱", selection: $model.target) {
                            ForEach(model.choices) { app in
                                Label(app.rawValue, systemImage: app.symbol).tag(app)
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: model.target.symbol)
                            Text(model.target.rawValue).fontWeight(.semibold).lineLimit(1)
                            Image(systemName: "chevron.down").font(.caption.bold())
                        }.padding(.horizontal, 14).frame(minHeight: 44)
                            .background(.white.opacity(0.13), in: Capsule())
                    }.disabled(model.running).accessibilityLabel("조작할 앱, \(model.target.rawValue)")
                    Spacer()
                    if let until = model.deadline {
                        HStack(spacing: 5) {
                            Image(systemName: "timer")
                            Text(timerInterval: Date.distantPast...until, countsDown: true, showsHours: false)
                                .monospacedDigit().frame(width: 54)
                        }.font(.subheadline).accessibilityLabel("기기 연결 남은 시간")
                    } else if online {
                        Button { model.submit("열기") } label: {
                            Label("열기", systemImage: "arrow.up.right").font(.subheadline.bold()).frame(minHeight: 44)
                        }.disabled(model.running).accessibilityIdentifier("open")
                    }
                }
            }
            if !online || model.viaPhone {
                ZStack {
                    Circle().fill(lime.opacity(0.08))
                    Circle().stroke(lime.opacity(0.19), lineWidth: 1).padding(8)
                    Circle().fill(LinearGradient(colors: [lime, Color(red: 0.37, green: 0.9, blue: 0.69)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .padding(16).shadow(color: lime.opacity(0.19), radius: 14)
                    if model.state == .connecting || (model.live && [.login,.joining,.opening].contains(model.stage)) {
                        ProgressView().tint(ink).controlSize(.large)
                    } else {
                        Image(systemName: model.muted ? "mic.slash.fill" : model.stage == .paused && model.live ? "pause.fill" : "waveform")
                            .font(.system(size: 36, weight: .bold)).foregroundStyle(ink)
                    }
                }.frame(width: 115, height: 115).accessibilityHidden(true)
                    .background(CallAnchor(preview: model.preview).allowsHitTesting(false))
            }
            VStack(spacing: 7) {
                Text(headline).font(.title.bold())
                Text(prompt).font(.subheadline).foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }.multilineTextAlignment(.center)
            if model.live {
                HStack(spacing: 10) {
                    Button { model.mute(!model.muted) } label: {
                        Label(model.muted ? "음소거 해제" : "음소거", systemImage: model.muted ? "mic.slash.fill" : "mic.fill")
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(.white.opacity(0.14), in: Capsule())
                    }.accessibilityIdentifier("mute")
                    Button { model.cancel() } label: {
                        Label("공유 중지", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Color(red: 0.78, green: 0.14, blue: 0.2), in: Capsule())
                    }.accessibilityIdentifier("live-stop")
                }.font(.subheadline.bold())
            } else if canStart {
                Button {
                    typing = false
                    shareConsent = true
                } label: {
                    Label(model.hasLogin ? "실시간 다시 시작" : "ChatGPT 로그인 및 실시간 연결", systemImage: "mic.fill")
                        .font(.subheadline.bold()).foregroundStyle(ink)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(lime, in: Capsule())
                }.disabled(model.running || model.listening)
                    .opacity(model.running || model.listening ? 0.55 : 1).accessibilityIdentifier("live-start")
            } else if !online {
                Button {
                    if model.state == .connecting { model.finish() } else { requestedRunner = nil; model.connect() }
                } label: {
                    Label(model.state == .connecting ? "연결 취소" : "이 iPhone의 iCTRL 연결", systemImage: "iphone.gen3")
                        .font(.body.weight(.semibold)).foregroundStyle(ink).frame(maxWidth: .infinity, minHeight: 52)
                        .background(lime, in: Capsule())
                }.accessibilityIdentifier("pair")
            }
        }.frame(maxWidth: .infinity).foregroundStyle(.white).tint(.white).padding(20)
        .background(LinearGradient(colors: [Color(red: 0.05, green: 0.41, blue: 0.34), ink],
                                   startPoint: .topLeading,endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 27))
    }

    private var tapSummary: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(ink)
                GeometryReader { area in
                    ForEach(Array(model.taps.enumerated()), id: \.offset) { index, mark in
                        Circle().strokeBorder(lime, style: StrokeStyle(lineWidth: 2,
                            dash: mark.kind == .estimated ? [3, 2] : []))
                            .overlay(Circle().fill(lime).padding(5))
                            .frame(width: 16, height: 16)
                            .opacity(index == model.taps.count - 1 ? 1 : 0.38)
                            .position(x: mark.x * area.size.width, y: mark.y * area.size.height)
                    }
                }.padding(8)
            }.frame(width: 79, height: 132).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("최근 탭 위치").font(.headline)
                if let mark = model.taps.last {
                    Text(mark.kind == .reported ? "실행기가 알려 준 위치" : "버튼 중앙으로 추정한 위치")
                    Text("왼쪽에서 \(Int(mark.x * 100))% · 위에서 \(Int(mark.y * 100))%")
                        .foregroundStyle(.secondary)
                }
                Button("위치 지우기") { model.clearTaps() }.frame(minHeight: 40)
            }.font(.footnote)
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    private var commandBox: some View {
        HStack(spacing: 6) {
            TextField("‘일반 눌러’처럼 입력", text: $model.draft, axis: .vertical)
                .lineLimit(1...3).focused($typing).autocorrectionDisabled()
                .accessibilityIdentifier("command")
            Button {
                typing = false
                model.submit(model.draft)
            } label: {
                Image(systemName: "arrow.up").font(.body.bold()).frame(width: 44, height: 44)
                    .background(online && !model.draft.trimmed.isEmpty ? lime : Color(white: 0.9), in: Circle())
                    .foregroundStyle(ink)
            }
            .disabled(!online || model.draft.trimmed.isEmpty || model.running)
            .accessibilityIdentifier("send").accessibilityLabel("명령 실행")
        }.padding(.leading, 17).padding(.trailing, 8).padding(.vertical, 8)
            .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 22))
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("바로 실행").font(.headline)
            if model.viaPhone && model.allowOCR {
                Button { model.submit("화면 글자 읽기") } label: {
                    Label("화면 글자 읽기", systemImage: "text.viewfinder")
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 17))
                }.disabled(model.running)
            }
            LazyVGrid(columns: [.init(.flexible()), .init(.flexible())],spacing: 9) {
                ForEach(["화면 읽기", "뒤로 가기", "아래로", "위로"], id: \.self) { title in
                    Button {
                        typing = false
                        model.submit(title)
                    } label: {
                        Label(title, systemImage: ["화면 읽기":"speaker.wave.2", "뒤로 가기":"arrow.uturn.backward", "아래로":"arrow.down"][title] ?? "arrow.up")
                            .font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 54)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 17))
                    }.accessibilityIdentifier("quick-" + title).disabled(!online || model.running)
                }
            }
            Button { details = true } label: {
                Label("명령 예시와 사용 방법", systemImage: "book.closed").font(.subheadline).padding(.vertical, 6)
            }
        }
    }
}
