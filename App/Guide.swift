import SwiftUI

struct Guide: View {
    @ObservedObject var model: Controller
    @State private var showCursorGuide = false
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("화면 조작과 커서") {
                    Text("iCTRL은 이 iPhone에서 화면을 읽고 탭과 입력을 실행하는 별도 앱이에요. 설치 도우미가 Skyride와 함께 설치해요.")
                    Button("커서 미리 보기") { showCursorGuide = true }
                    Text("Live 중에는 알림 센터의 Skyride 알림을 길게 눌러 음소거하거나 중지할 수 있어요. 먼저 Skyride에서 알림을 허용하세요. 음소거 중에도 화면 공유와 조작은 계속돼요.")
                }
                Section("iPhone에서 바로 연결") {
                    Text("1. 개발자 모드를 켜고 개발 서명한 Skyride와 iCTRL 실행기를 설치해요. Mac에서 Xcode로 개발자 디스크 이미지(DDI)를 준비해요.")
                    Text("2. iCTRLUITests-Runner를 열고 알림을 허용해요. 기기 내부 연결만 사용해요. 원격 접근은 꺼 두세요.")
                    Text("3. Skyride에서 연결을 눌러요. iCTRL 알림을 길게 누른 뒤 직접 요청한 Skyride 연결만 허용해요.")
                    Text("연결은 10분 동안 유지돼요. 중지 후에는 iCTRL 실행기도 알림에서 종료해 주세요. 재시동하면 DDI 준비와 실행기 시작이 다시 필요해요.")
                    if model.saved {
                        Button("이 기기에서 페어링 정보 지우기", role: .destructive) {
                            model.removeCredentials()
                            dismiss()
                        }
                        Text("iCTRL에서도 승인한 클라이언트를 삭제해야 권한이 완전히 해제돼요.")
                    }
                }
                Section("명령 해석") {
                    if model.viaPhone {
                        Toggle("화면 글자 읽기", isOn: $model.allowOCR).disabled(model.running)
                        Text("‘스카이라이드, 화면 글자 읽어 줘’라고 하면 화면 한 장을 캡처해 기기에서 글자를 인식하고 소리 내 읽어요. 민감한 정보가 없는 화면에서만 사용하세요.")
                    }
                    if Planner.available {
                        Toggle("기기 내 AI로 화면 탐색", isOn: $model.useAI)
                            .disabled(model.running || model.state != .connected)
                        Text("기본 명령으로 해석되지 않는 요청에는 이 iPhone의 Apple Intelligence가 화면 이름을 읽고 다음 항목을 골라요. 설정의 일부 메뉴만 최대 3번 자동으로 이동해요. 그 밖에는 누르기 전 확인해요.")
                        if #available(iOS 27.0, *), model.viaPhone && model.useAI {
                            Toggle("화면 이미지도 함께 분석", isOn: $model.includeImage).disabled(model.running)
                            Text("요청할 때마다 iCTRL이 화면을 캡처해 기기 내 모델에 전달해요. 민감한 정보가 없는 화면에서만 켜세요.")
                        }
                    } else {
                        Text("이 iPhone에서는 기본 명령과 여러 단계 명령을 쓸 수 있어요. 자유로운 질문에는 한국어를 지원하는 기기 내 Apple Intelligence가 필요해요.")
                    }
                }
                Section("눌러서 명령 채우기") {
                    ForEach(["설정 열고 일반 눌러", "일반 누르고 정보 눌러", "화면 검색", "화면 읽어 줘", "아래로 스크롤", "오늘 할 일 입력"], id: \.self) { example in
                        Button(example) { model.draft = example; dismiss() }
                    }
                }
                Section("사용할 때") {
                    Text("설치된 앱을 골라 주세요. 검색은 검색란에 글자를 입력해요. 화면 읽기는 항목 이름을 소리 내 읽어요. Skyride로 돌아와 항목을 눌러 실행할 수 있어요.")
                    Text("iCTRL 연결 중에는 다른 앱을 열고 ‘스카이라이드, 이 앱 선택’이라고 말해요. 선택됐다는 말을 들은 뒤 명령해 주세요. 글자로 쓸 때는 ‘목록에 없는 앱 선택’을 눌러요. 일부 시스템·보안 앱은 선택할 수 없어요.")
                    Text("‘스카이라이드, 설정 열어’처럼 말해요. ‘스카이라이드 멈춰’로 듣기와 다음 동작을 중지해요. 이미 보낸 입력은 취소할 수 없어요.")
                    Text("iCTRL과 Xcode에 화면 내용이나 입력 기록이 남을 수 있어요. 비밀번호, 결제, 계정 작업은 직접 해 주세요.")
                    if model.viaPhone {
                        Button("연결을 끝내고 iCTRL 종료 요청", role: .destructive) {
                            model.finish()
                            dismiss()
                            if let url = URL(string: "ictrl://stop?callback=skyride://returned") { UIApplication.shared.open(url) }
                        }
                        Text("iCTRL 알림에서 종료를 승인하면 실행기가 꺼져요.")
                    }
                }
                Section("Mac 연결 방식") {
                    Text("Xcode에서 Skyride의 testSession을 실행하면 iCTRL 없이도 작동해요. 이때는 Mac 연결을 유지해요. 최대 1시간 동안 사용할 수 있어요.")
                }
                Section("오픈 소스") {
                    Text("Joyride · Thomas Dimson and contributors · MIT")
                    Text("WebRTC M159 · WebRTC project authors · BSD")
                    Text("Stardive RunnerClient · Daniel Ou · Apache 2.0")
                    NavigationLink("라이선스 및 고지") {
                        ScrollView {
                            ForEach(["Attribution", "Joyride-License", "WebRTC-License", "Stardive-Notice", "Stardive-License"], id: \.self) { name in
                                if let url = Bundle.main.url(forResource: name, withExtension: "txt"),
                                   let content = try? String(contentsOf: url, encoding: .utf8) {
                                    Text(content).font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding()
                                }
                            }
                        }
                    }
                }
            }.navigationTitle("사용 방법").navigationBarTitleDisplayMode(.inline)
                .sheet(isPresented: $showCursorGuide) { CursorGuide() }
                .toolbar { Button("닫기") { dismiss() } }
        }
    }
}
