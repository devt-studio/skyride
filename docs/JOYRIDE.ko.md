# Joyride와 Skyride의 사용 경험 비교

[처음으로](../README.md) · [설치와 첫 실행](INSTALL.ko.md) · [개발자 안내](DEVELOPMENT.md)

**결론**　Skyride 0.4는 한 앱 안에서 음성으로 조작을 요청하고 탭 위치를 확인한 뒤 멈추는 흐름을 구현했습니다. Joyride처럼 화면 전체에서 커서가 손가락처럼 움직이고 여러 앱을 오가는 수준에는 도달하지 못했습니다. 특히 실제 계정의 Skydive 세션 수락과 실기기에서의 음성 대화는 아직 확인해야 합니다.

비교 대상은 [Joyride 0.1.27](https://github.com/fundotinc/joyride/releases/tag/v0.1.27)입니다. Android 쪽은 해당 태그의 안내, 화면 예시와 소스 코드를 분석했습니다. iOS 쪽은 소스 분석, iPhone용 빌드, iPhone SE 시뮬레이터와 로컬 WebRTC 시험을 사용했습니다. 두 실기기를 나란히 놓고 성능을 측정한 결과는 없습니다.

## iCTRL의 역할

[OpenMinis의 iCTRL](https://github.com/OpenMinis/iCTRL#installation)은 iPhone에서 오래 실행되는 UI 테스트 프로그램입니다. Skyride가 사용자의 승인을 받아 같은 기기의 실행기에 연결합니다. 실행기는 화면의 접근성 정보와 이미지를 제공하고 대상 항목을 찾아 탭·입력·스크롤을 수행합니다. 기기 제어 권한이 크므로 본인의 테스트 기기에서 **This device only**를 유지하세요.

- **Live**에서 Skyride가 선택한 화면과 음성을 OpenAI로 전송하고, 응답에 포함된 동작을 그 앱에서 수행할 수 있는지 확인합니다. iCTRL은 AI 계정이나 로그인 처리를 맡지 않습니다.
- **기기 내 명령**에서 한국어로 정해진 동작을 요청할 수 있습니다. 이 경로로 탭에 성공해도 Skydive 로그인이나 실시간 연결이 검증되는 것은 아닙니다.
- **종료** 시 Skyride의 연결과 실행기 자체는 별개입니다. 사용을 마친 뒤에는 iCTRL 알림에서 **Stop Server**를 누르세요.

## 사용자가 체감하는 차이

| 단계 | Joyride 0.1.27 | Skyride 0.4와 남은 차이 |
|---|---|---|
| 설치 | Android APK 설치 후 접근성 서비스 승인 | Mac에서 한 줄로 설치를 시작합니다. 두 앱의 개발 서명, 신뢰, 개발자 모드와 페어링이 필요합니다. 재부팅 뒤 DDI를 다시 준비합니다. |
| 첫 실행 | 소개, ChatGPT 로그인, 앱 접근 설정, Start | iCTRL 연결이 먼저입니다. 로그인 전에도 첫 화면에서 커서 예시를 볼 수 있습니다. |
| 반복 사용 | 로그인과 작업 공간을 관리하며 위젯·빠른 설정으로도 시작 | 저장된 페어링으로 Live 시작과 기기 재연결을 이어서 진행합니다. 로그인을 유지하더라도 현재 iCTRL 연결 동안만 유효합니다. 홈 위젯과 제어 센터 버튼은 없습니다. |
| 대상 선택 | Android 화면과 활성 창을 추적하며 앱 간 작업 지원 | 허용한 앱 하나로 제한합니다. 화면이 잠기거나 다른 앱·경고창·보안 입력란이 감지되면 중지합니다. 감지 지연이 있을 수 있습니다. |
| 실시간 응답 | 미디어와 명령을 WebRTC로 교환 | 같은 유형의 음성 세션, 영상과 명령 전송을 구현했습니다. [공식 Skydive 지원 환경](https://learn.chatgpt.com/docs/features/skydive)은 macOS와 Windows입니다. iOS에서의 접근 승인은 미검증입니다. |
| 화면과 포인터 | [접근성 오버레이](https://github.com/fundotinc/joyride/blob/v0.1.27/kernel/service/src/inc/fun/joyride/skydive/SkydiveOverlays.kt)에 [움직이는 커서와 탭 효과](https://github.com/fundotinc/joyride/blob/v0.1.27/kernel/service/src/inc/fun/joyride/skydive/SkydivePointer.kt)를 직접 표시 | [Apple의 영상 통화용 PiP](https://developer.apple.com/documentation/avkit/adopting-picture-in-picture-for-video-calls)로 작은 공유 영상 안에 표시합니다. 실제 앱 위의 동일 위치에 겹쳐 보이지 않습니다. 작은 창 지원 여부와 지연은 기기에서 확인해야 합니다. |
| 동작 범위 | [Android 어댑터](https://github.com/fundotinc/joyride/blob/v0.1.27/kernel/runtime/skydive/android.mjs)가 키, 드래그, 펜, 주석 등도 처리 | 이름과 위치를 재확인할 수 있는 탭, 일반 입력란, 수직 스크롤 위주입니다. 캔버스 임의 좌표, 복잡한 키 조합, 드래그, 그림은 지원하지 않습니다. |
| 음소거와 중지 | 통화 메뉴에서 음소거, 화면 위 중지, 빠른 설정에서 종료 | 앱 안의 버튼과 선택적으로 [알림 동작](https://developer.apple.com/documentation/usernotifications/declaring-your-actionable-notification-types)을 사용합니다. 음소거해도 화면·조작과 상대 음성 재생은 계속됩니다. Skyride에 돌아오면 공유가 종료됩니다. |
| 시간과 복구 | 통화는 최대 10분이며 사용량 제한을 따로 표시 | iCTRL 연결부터 10분이므로 로그인 시간이 길면 남은 통화 시간이 짧아집니다. 접근 거부, 한도 초과, 통신 실패를 구분합니다. 자동 재시도는 하지 않습니다. |

## 커서를 읽는 법

<img src="skyride-cursor.png" width="280" alt="로컬 예제의 화살표와 탭 결과 원을 비교하는 화면">

위 이미지는 **커서 미리 보기**의 예시입니다. 실제 서비스 통화나 실기기 PiP를 촬영한 화면이 아닙니다.

1. AI의 이동 명령 좌표를 전송 영상 크기로 나누고, 해당 장면의 작은 영상 위에 화살표를 표시합니다.
2. 탭 요청은 먼저 연관된 장면에서 하나의 이름으로 식별되는지 검사합니다. 현재 화면을 다시 확인한 뒤 iCTRL이 반환한 요소 참조로 실행합니다. 화살표 자체가 탭 권한을 주지는 않습니다.
3. [iCTRL의 탭 처리](https://github.com/OpenMinis/iCTRL/blob/bd053710b614963fe9dfd50862b596ec791bc7f6/iCTRLUITests/ActionHandler.swift#L1680-L1749)는 요소를 다시 찾아 내부의 한 점을 선택합니다. 그래서 화살표와 결과 원의 위치가 다를 수 있습니다. 응답에서 유효한 좌표를 확인하면 실선, 확인하지 못하면 요소 중앙에 점선을 그립니다. 좌표는 실행기의 보고값이며 사용자가 원한 결과까지 보장하지 않습니다.
4. 조작 후 Skyride에서는 최근 탭 위치 최대 5개를 단순한 도식으로 보여 줍니다. 위치만 메모리에 두며 대상 변경, 다음 작업 또는 연결 종료 시 지웁니다. 예시와 실제 화면을 구분하세요.

작은 창이 입력 대상을 가리면 옆으로 옮기세요. 미리 보기에는 검증한 영상만 사용하고 표시를 합성한 영상을 직접 송신하지 않습니다. 운영체제가 이후 화면 캡처에 작은 창과 알림을 포함할 가능성은 남습니다. 민감한 화면·알림을 닫고 사용하세요.

## 움직임과 응답 속도

Joyride는 [영상 송신 코드](https://github.com/fundotinc/joyride/blob/v0.1.27/kernel/service/src/inc/fun/joyride/skydive/SkydiveVideo.kt)에서 짧은 변 540픽셀, 최대 30 FPS를 목표로 합니다. [공개 벤치마크](https://github.com/fundotinc/joyride/blob/v0.1.27/docs/benchmark.md)는 로컬 디코딩 실험입니다.

Skyride는 [화면 캡처 전후에 UI와 대상 앱을 재확인](../App/Device/PhoneDriver.swift)합니다. 전송 뒤 130ms를 기다리고 개별 인코딩 확인에도 100ms 이상이 들어갑니다. 즉, 정상 경로에서 RPC와 인코딩 비용을 빼고도 새 화면은 이론상 초당 약 4.3회 이하입니다. 같은 장면의 반복 전송은 새 화면으로 세지 않습니다. 이 수치는 실기기 측정값이 아닙니다. 빠르게 스크롤하거나 애니메이션 중인 화면에서는 커서가 늦거나 장면이 건너뛰어질 수 있습니다.

0.4에서는 같은 앱에서 캡처 도중 화면이 변하면 그 장면을 버리고 최대 3번 더 확인합니다. 앱 변경과 보안 화면은 재시도하지 않습니다. [발화 종료 처리](../App/Live/LiveProtocol.swift)는 같은 묶음에서 앞선 동작을 살리고, 경계 뒤의 동작과 이전 발화의 미완성 명령을 버립니다. 사용자 중지나 통화 종료가 오면 남은 작업을 취소합니다. 기기에 이미 전달한 탭은 완료될 수 있습니다.

## 확인한 범위

| 검사 | 결과 |
|---|---|
| `./Install.command --check` | iPhone용 앱과 실행기 구성 확인. 계정 등록과 실제 개발 서명은 생략 |
| iPhone SE 시뮬레이터 UI | 로그인 전 예시 열기, 두 이미지 표시, 닫기와 홈 복귀 통과 |
| [로컬 WebRTC 검사](../Tools/VerifyMedia.swift) | 양방향 이벤트와 H.264 영상 전달, 모의 iCTRL 탭 1회, 발화 종료 뒤 명령 건너뛰기, 안전 확인 뒤 음소거 상태 유지, 앱 변경 시 종료 확인 |
| 커서 렌더링 | 360 × 640 시험 영상에서 요청 지점과 보고 지점을 다르게 지정하고 픽셀을 검사함 |
| [프로토콜 검사](../Tools/VerifyLive.swift) | 세션 ID, 중복·지연 명령, 잘못된 좌표, 사용량 한도, 제한된 조작 검사 통과 |

**실기기 검증이 남았습니다.** 두 앱 서명과 페어링, ChatGPT 로그인과 Skydive 세션 수락, 마이크 송수신, 제어 대상 탭, PiP 표시와 실제 위치 일치, 알림 센터 제어, 통화 중단·잠금·재부팅 복구를 확인해야 합니다. 이 검증이 끝나기 전에는 실제 계정으로 끝까지 동작한다고 판단할 수 없습니다.
