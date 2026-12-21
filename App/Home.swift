import SwiftUI

@main
struct Skyride: App {
    var body: some Scene { WindowGroup { Home() } }
}

struct Home: View {
    @StateObject private var model = Controller()
    @State private var details = false
    @State private var voiceConsent = false
    @State private var shareConsent = false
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
                if model.live {
                    Button("실시간 공유 중지", role: .destructive) { model.cancel() }
                        .buttonStyle(.borderedProminent).tint(.red)
                }
                if !online {
                    Button {
                        if model.state == .connecting { model.finish() } else { model.connect() }
                    } label: {
                        Label(model.state == .connecting ? "연결 취소" : model.saved ? "이 iPhone에 다시 연결" : "이 iPhone의 iCTRL 연결",
                              systemImage: "iphone.gen3")
                            .font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 50)
                            .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 17))
                    }.accessibilityIdentifier("pair")
                    if model.state == .offline {
                        HStack {
                            Button("iCTRL 실행기 열기") {
                                if let url = URL(string: "ictrl://start?callback=skyride://returned") {
                                    UIApplication.shared.open(url) { opened in
                                        if !opened { model.report("iCTRL 실행기를 설치하고 개발자 모드를 확인해 주세요.", failed: true) }
                                    }
                                }
                            }
                            Spacer()
                            Button("준비 방법 보기") { details = true }
                        }.font(.subheadline)
                    }
                } else if model.running && !model.live {
                    Button("작업 중지", role: .destructive) { model.cancel() }
                        .frame(minHeight: 44)
                } else if !model.live {
                    HStack {
                        Button { details = true } label: {
                            Label(model.useAI ? "기기 내 AI 사용 중" : "기본 명령", systemImage: model.useAI ? "sparkles" : "text.bubble")
                        }
                        Spacer()
                        Button("연결 종료") { model.finish() }
                    }.font(.subheadline)
                    if model.viaPhone {
                        Button("목록에 없는 앱 선택") { pickApp = true }.font(.subheadline)
                    }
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
                if !model.result.isEmpty && !model.live {
                    Label(model.result, systemImage: model.failure ? "exclamationmark.circle" : model.running ? "clock" : "checkmark.circle")
                        .font(.subheadline).foregroundStyle(model.failure ? Color.orange : accent)
                        .textSelection(.enabled).accessibilityIdentifier("result")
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
        .alert("화면과 마이크를 OpenAI에 공유할까요?", isPresented: $shareConsent) {
            Button("취소", role: .cancel) {}
            Button("로그인하고 공유 시작") { model.startLive() }
        } message: {
            Text("Joyride 방식의 비공식 iOS 실험판입니다. 로그인 화면에는 Codex가 표시될 수 있고 세션의 플랫폼은 macOS로 요청합니다. 승인하면 최대 10분간 \(model.target.rawValue) 화면과 마이크 음성이 OpenAI에 전송되고 탭·스크롤·입력이 가능합니다. Skyride로 돌아오면 공유가 끝납니다.")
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

    private var controlPanel: some View {
        VStack(alignment: .leading, spacing: 22) {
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
                    }
                    .padding(.horizontal, 14).frame(minHeight: 42)
                    .background(.white.opacity(0.13), in: Capsule())
                }.disabled(model.running || !online).accessibilityLabel("조작할 앱, \(model.target.rawValue)")
                Spacer()
                Button { model.submit("열기") } label: {
                    Label("열기", systemImage: "arrow.up.right").font(.subheadline.bold()).frame(minHeight: 44)
                }.disabled(!online || model.running).accessibilityIdentifier("open")
            }
            VStack(alignment: .leading, spacing: 8) {
                Label("Skydive Live", systemImage: "waveform")
                    .font(.title2.bold())
                Text(model.live ? model.result : model.viaPhone
                    ? "선택한 앱의 화면과 마이크 음성을 OpenAI에 공유합니다."
                    : "iPhone에서 iCTRL을 연결하고 실시간 음성 조작을 시작하세요.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.86))
            }
            if model.viaPhone && !model.live {
                Button {
                    typing = false
                    shareConsent = true
                } label: {
                    Label("ChatGPT 로그인 및 실시간 연결", systemImage: "mic.fill")
                        .font(.subheadline.bold()).foregroundStyle(ink)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(lime, in: RoundedRectangle(cornerRadius: 16))
                }.disabled(model.running || model.listening)
                    .opacity(model.running || model.listening ? 0.55 : 1)
            }
        }
        .foregroundStyle(.white).padding(20)
        .background(LinearGradient(colors: [Color(red: 0.05, green: 0.41, blue: 0.34),ink],
                                   startPoint: .topLeading,endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 27))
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
