<p align="center">
  <img src="App/Assets.xcassets/AppIcon.appiconset/Icon.png" width="86" alt="Skyride">
</p>

<h1 align="center">Skyride</h1>
<p align="center">한국어로 iPhone 앱의 화면을 읽고, 항목을 누르고, 글자를 입력하는 실험용 앱</p>
<p align="center"><a href="docs/INSTALL.ko.md">설치 안내</a> · <a href="docs/README.en.md">English</a> · <a href="docs/DEVELOPMENT.md">Build &amp; tests</a> · <a href="LICENSE">License</a></p>

## iOS 27 단독 실행판 · 0.5.1

iCTRL을 따로 설치하지 않고 Skyride 하나로 앱을 전환하고, 탭하고, 길게 누르고, 드래그할 수 있습니다. [Mobile Dive](https://github.com/PallavAg/mobile-dive)의 기기 제어 엔진을 사용합니다. 로그인 없이 “스카이라이드, 계산기 열어 줘”라고 말해 앱을 열 수 있습니다. Skydive를 시작하면 알림을 포함한 전체 화면과 마이크 음성이 OpenAI로 전송되고, 보안 입력란이 보여도 공유가 계속됩니다.

Apple Silicon Mac에서 Xcode와 Network Extension을 지원하는 개발 팀을 준비하고 저장소 폴더에서 실행하세요.

```sh
./Install.command --native
```

[단독 실행판 설치와 터치 테스트](docs/NATIVE.ko.md) · iPhone 12 mini에서 0.5의 페어링과 터치 테스트를 확인했습니다. Skydive 서버 연결은 아직 검증하지 못했습니다.

## iCTRL 실행기 버전 · 0.4

**iOS 17 이상 · 개발자 모드 필요** · [Joyride와의 차이 및 검증 결과](docs/JOYRIDE.ko.md)

Skyride는 [Joyride](https://github.com/fundotinc/joyride)의 실시간 음성 조작 방식을 iPhone에 적용하는 오픈 소스 프로젝트입니다. Skyride가 음성 연결과 명령 확인을 맡고, 같은 iPhone에 설치하는 [iCTRL](https://github.com/OpenMinis/iCTRL) 실행기가 화면을 읽고 실제로 탭하고 입력합니다. 한 줄 설치에 두 앱이 모두 포함됩니다.

> [!IMPORTANT]
> **실제 Skydive 연결은 아직 검증하지 못했습니다.** iPhone용 빌드와 시뮬레이터의 로컬 WebRTC 영상·명령 교환을 확인했습니다. 실기기 설치, ChatGPT 로그인, 서버의 세션 수락, 마이크로 명령해 앱을 제어하는 전 과정은 미검증입니다. [OpenAI 공식 Skydive 안내](https://learn.chatgpt.com/docs/features/skydive)는 Mac과 Windows를 대상으로 합니다. 이 프로젝트는 비공식입니다.

## Mac에서 한 줄로 설치하기

**Mac에 Xcode 27 이상을 설치하고 Xcode에 Apple 계정으로 로그인하세요.** 본인 소유의 iPhone을 USB로 연결하고 잠금을 푼 뒤, 처음 설치할 때 터미널에 아래 한 줄을 붙여 넣으세요.

```sh
git clone --depth 1 https://github.com/devt-studio/skyride.git && ./skyride/Install.command
```

1. Mac 신뢰와 [개발자 모드](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)를 승인합니다. 도우미가 기다리고 있다면 준비가 끝났을 때 Return을 누르세요.
2. 표시된 기기와 개발 팀을 확인하고 `y`를 입력하세요. Xcode가 필요한 기기 등록과 개발 서명을 진행합니다. 도우미는 개발자 디스크 이미지(DDI)를 준비하고 Skyride와 iCTRL 실행기를 빌드 또는 다운로드해 설치합니다.
3. iPhone에서 실행기 알림을 허용하고 **This device only**를 확인한 뒤 Mac에서 Return을 누르세요. Skyride가 열리면 **이 iPhone의 iCTRL 연결**을 누르고 직접 요청한 페어링만 승인하세요.

**업데이트**는 처음 명령을 실행했던 위치에서 다음 한 줄로 진행합니다. 같은 개발 팀을 선택하세요.

```sh
git -C skyride pull --ff-only && ./skyride/Install.command
```

같은 버전의 서명만 갱신하려면 받은 `skyride` 폴더의 **Install.command**를 더블클릭하세요. 평소에는 iPhone에서 두 앱을 열면 됩니다. 이 경로에는 SideStore, GitHub 포크, 별도 IPA 준비가 필요 없습니다.

[서명·갱신과 문제 해결](docs/INSTALL.ko.md#quick) · [도우미 코드 확인](Tools/install_device.py)

## iPhone만으로 설치할 수 있나요?

| 지금 상태 | 할 일 |
|---|---|
| 아무 설정도 안 한 iPhone | Mac에서는 위 한 줄을 사용하세요. [SideStore 최초 설정](https://docs.sidestore.io/docs/installation/install)에도 컴퓨터와 USB 케이블이 필요합니다. |
| 이미 SideStore와 개발자 디스크 이미지(DDI)가 준비됨 | iPhone에서 [설치 파일 만들기](docs/INSTALL.ko.md#build) → 파일 앱에서 압축 풀기 → SideStore에서 두 IPA를 각각 설치합니다. |
| 다른 기기에 설치할 IPA가 필요함 | [로컬 빌드](docs/DEVELOPMENT.md)로 설치 묶음을 만들 수 있습니다. |
| 설치 후 재부팅함 | DDI를 다시 마운트하고 실행기를 여세요. [재시동 안내](docs/INSTALL.ko.md#reboot)를 참고하세요. |

**[SideStore 설치 안내 열기 →](docs/INSTALL.ko.md#build)**

GitHub의 **Code → Download ZIP**에는 소스만 들어 있습니다. 설치할 파일은 `iCTRLUITests-Runner.ipa`와 `Skyride.ipa` 두 개입니다. 두 파일 모두 설치할 사람의 개발 서명이 필요합니다.

## 첫 실행

<img src="docs/skyride-home.png" alt="Skyride 첫 화면. 이 iPhone의 iCTRL 연결 버튼이 보입니다." align="right" width="212">

1. 홈 화면에서 **iCTRLUITests-Runner**를 열고 알림을 허용합니다. 준비 알림에서 **This device only**를 확인합니다.
2. Skyride에서 **이 iPhone의 iCTRL 연결**을 누릅니다. 방금 요청한 Skyride 페어링 알림만 길게 눌러 승인합니다.
3. 설정 앱 첫 화면을 열었다가 Skyride로 돌아옵니다. **기기 내 명령**에 `설정 열고 일반 눌러`를 입력합니다. 기기 언어가 한국어일 때 설정의 ‘일반’ 화면이 열리는지 확인합니다.
4. 실시간 연결을 시험할 때는 앱을 선택하고 **ChatGPT 로그인 및 실시간 연결**을 누릅니다. 아래 주의 사항을 확인하고 직접 승인합니다.

**멈추려면** 실시간 공유 중 Skyride로 돌아오거나 **공유 중지**를 누릅니다. **연결 종료** 후 iCTRL 알림에서 **Stop Server**까지 눌러 실행기를 끄세요. 이미 보낸 입력은 완료될 수 있습니다.

<br clear="right">

## 클릭 위치는 어떻게 보이나요?

<img src="docs/skyride-cursor.png" alt="로그인 없이 볼 수 있는 커서 예시. 왼쪽은 AI가 가리킨 곳, 오른쪽은 실행기가 보고한 탭 위치입니다." align="right" width="212">

로그인 전에 첫 화면의 **커서 미리 보기**를 눌러 보세요. 오른쪽은 시뮬레이터에서 촬영한 예시 화면입니다.

- **Live를 시작하기 전**에 **커서 작은 창**을 켜세요. 지원 기기에서는 공유 영상의 축소판을 iOS 화면 속 화면(PiP)으로 띄우도록 구현했습니다. 다른 앱의 버튼 위에 직접 그리는 Android 방식과 차이가 있습니다. 실기기에서 작은 창이 열리는지는 아직 확인하지 못했습니다.
- **화살표**는 AI가 가리킨 위치입니다. **실선 원**은 iCTRL이 보고한 탭 좌표이고, **점선 원**은 좌표가 없을 때 버튼 중앙으로 추정한 위치입니다. 실제 대상이 가려지면 작은 창을 옮기세요. 작은 창 자체가 공유 화면에 잡힐 수 있습니다.
- **Skyride로 돌아오면** 공유가 끝나고 최근 탭 최대 5개의 위치가 모식도에 표시됩니다. 좌표만 메모리에 두고 화면 사진은 기록하지 않습니다. 작은 창이 없어도 이용할 수 있습니다.
- **알림 센터에서 음소거·중지 사용**을 허용하면 Live 중 Skyride 알림을 길게 눌러 제어할 수 있습니다. 음소거 중에도 화면 공유와 조작은 계속됩니다.

<br clear="right">

## 두 가지 사용 방식

**Skydive Live**는 선택한 앱의 화면과 마이크 음성을 OpenAI로 보내고, 수신한 명령을 화면의 항목과 대조합니다. 이름으로 식별할 수 있는 탭, 수직 스크롤, 일반 입력란을 다룹니다. 보안 입력란이 보여도 공유가 이어집니다. 다른 앱으로 전환하면 공유를 끝냅니다. 프레임 속도는 iCTRL의 화면 조회 속도에 따라 달라집니다.

**기기 내 명령**은 ChatGPT 로그인이 필요 없습니다. 글자로 입력하거나 음성 명령을 켜고 ‘스카이라이드’로 시작하세요. 한 앱에서 최대 다섯 동작을 이어서 요청할 수 있습니다.

| 입력 예시 | 동작 |
|---|---|
| `화면 읽기` | 현재 화면의 접근성 이름을 읽습니다. |
| `일반 누르고 정보 눌러` | 해당 이름과 일치하는 항목을 순서대로 찾습니다. |
| `아래로 스크롤` | 현재 목록을 내립니다. |
| `서울역 검색` | 검색란에 ‘서울역’을 적습니다. 제출은 직접 합니다. |
| `“주말 계획” 입력` | 일반 입력란이 하나 보일 때 글자를 넣습니다. |
| `스카이라이드 멈춰` | 기본 음성 듣기와 대기 중인 작업을 중지합니다. |

iCTRL에 연결하면 **목록에 없는 앱 선택**을 누른 후 8초 안에 다른 앱을 열어 둘 수 있습니다. Skyride로 돌아와 식별자를 확인하세요. **화면 글자 읽기**는 사용 방법에서 켤 수 있습니다. 일부 기기에서는 한국어 Apple Intelligence로 화면 탐색 제안을 받을 수 있습니다.

## 로그인과 개인정보

- 본인이 소유한 테스트 기기에서 민감한 앱과 알림 미리보기를 닫고 사용하세요. iCTRL은 기기를 조작할 수 있는 권한을 가집니다. 원격 접근은 꺼 두세요.
- Live는 Joyride와 같은 공개 OAuth 클라이언트 ID를 사용합니다. 승인 화면에 Codex가 표시될 수 있으며 세션 요청의 플랫폼 값은 `macos`입니다. HTTP 요청은 Skyride iOS로 식별합니다. 이 동작에 동의하지 않으면 로그인을 취소하세요. 서버 수락이나 지속적인 호환성을 보장하지 않습니다.
- Live가 시작되면 최대 10분 동안 선택한 화면과 주변 소리가 전송됩니다. 화면 변경 감지가 늦을 수 있습니다. 비밀번호·송금·결제·계정 변경은 직접 처리하세요.
- 로그인을 유지하도록 선택한 경우에만 현재 iCTRL 연결 동안 접근 토큰을 메모리에서 재사용합니다. 잠금·연결 종료·앱 종료 시 지우며 새로고침 토큰을 보관하지 않습니다. iCTRL 페어링 정보는 이 기기 키체인에 저장합니다. 로그와 페어링 파일, 인증 코드, 계정 화면을 이슈에 올리지 마세요.

## 출처와 라이선스

Skyride의 새 코드는 [Apache-2.0](LICENSE)으로 공개합니다. [Stardive](https://github.com/DanielOu1208/stardive)의 iCTRL 클라이언트, [Joyride](https://github.com/fundotinc/joyride)의 실시간 프로토콜, [iCTRL](https://github.com/OpenMinis/iCTRL)과 [WebRTC](https://github.com/stasel/WebRTC)의 원본 고지와 조건은 [NOTICE](NOTICE)에서 확인할 수 있습니다.
