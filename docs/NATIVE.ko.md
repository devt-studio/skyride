# Skyride 0.5.1 설치 가이드

[처음으로](../README.md) · [설치 스크립트](../install.sh) · [문제 해결](#help) · [구버전 설치](INSTALL.ko.md)

iOS 27 이상인 본인 소유의 iPhone에 Skyride 하나를 설치합니다. Mac과 iPhone을 처음 연결할 때 한 번, 설치한 Skyride에 iPhone 제어를 허용할 때 한 번 페어링합니다.

## 준비물

- **Apple Silicon Mac과 Xcode 27.3 이상**이 필요합니다. Xcode를 한 번 열어 iOS 개발 구성 요소를 설치하세요.
- Xcode의 **Settings → Apple Accounts**에서 로그인하세요. [Apple의 권한 표](https://developer.apple.com/help/account/reference/supported-capabilities-ios/)에서 Network extensions를 지원하는 개발 팀이 필요합니다. 무료 Personal Team으로는 로컬 VPN 확장을 서명할 수 없습니다.
- **iOS 27 이상인 iPhone과 Wi-Fi**를 준비하세요. 처음 연결하거나 무선에서 기기를 찾지 못할 때는 데이터 전송이 되는 USB 케이블이 편합니다.

<a id="developer-mode"></a>
## Mac과 연결하고 개발자 모드 켜기

![개발자 모드 설정 경로를 그린 안내도. 설정에서 개인정보 보호 및 보안을 선택하고 개발자 모드를 켠 다음 재시동합니다.](images/settings.png)

1. iPhone의 잠금을 풀고 USB로 Mac에 연결합니다. **이 컴퓨터를 신뢰하겠습니까?**가 뜨면 **신뢰**를 누릅니다.
2. Xcode에서 **Xcode → Open Developer Tool → Device Hub**를 열고 iPhone을 선택합니다. 무선으로 처음 연결하려면 두 기기를 같은 Wi-Fi에 연결하고 **+ → Pair Nearby Device**를 선택한 뒤 표시되는 안내를 따르세요.
3. iPhone에서 **설정 → 개인정보 보호 및 보안** 아래쪽의 **개발자 모드**를 켭니다. 재시동한 다음 잠금을 풀고 **켜기**를 눌러 기기 암호를 입력합니다.

**메뉴가 없으면** Device Hub에서 페어링을 시작한 상태로 iPhone의 설정 앱을 완전히 닫았다가 다시 여세요. 계속 안 보이면 USB로 연결해 신뢰 절차를 마치세요. [Apple의 기기 연결 안내](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub)와 [개발자 모드 안내](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)에서도 순서를 확인할 수 있습니다.

## 1. Mac 터미널에 붙여넣기

```sh
curl -fsSL https://raw.githubusercontent.com/devt-studio/skyride/main/install.sh | /bin/bash
```

![터미널 출력 예시. 선택한 iPhone과 개발 팀 ID를 확인하고 y를 입력합니다.](images/mac.png)

기기나 개발 팀이 여러 개라면 번호를 선택합니다. 표시된 기기와 팀을 확인하고 **y**를 입력하세요. Apple 계정 암호는 터미널에 입력하지 않습니다. Xcode가 필요한 기기와 앱 ID를 등록하고 프로필을 만들거나 갱신할 수 있습니다.

첫 실행 때는 GitHub에서 소스와 라이브러리를 받고 Rust와 XcodeGen을 준비합니다. 빌드가 끝나면 앱과 확장 두 개를 검사해 설치합니다. iPhone이 잠겨 있으면 자동 실행에 실패할 수 있으니 홈 화면에서 Skyride를 열어 보세요.

<a id="pair"></a>
## 2. iPhone에서 Skyride 승인하기

![왼쪽은 이 iPhone 페어링, 오른쪽은 승인 후 연결 확인 버튼의 위치입니다.](images/pair.png)

1. Wi-Fi에 연결한 상태에서 Skyride를 열고 **이 iPhone 페어링**을 누릅니다. 로컬 네트워크 접근을 허용합니다.
2. 페어링을 기다리는 동안 **설정 → 개인정보 보호 및 보안 → 개발자 모드**에서 방금 요청한 **Skyride**를 승인하세요. 재시동했다면 앱을 다시 여세요.
3. Skyride에서 **연결 확인**을 누르고 로컬 VPN 구성 추가를 허용합니다. 다른 VPN을 사용 중이라면 연결이 끊길 수 있습니다. 개발자 파일이 필요하면 앱에 표시된 안내를 따르세요. 이때 Apple에 기기 정보가 전송될 수 있습니다.

**로그인 없이 사용** 항목이 보이면 연결 확인이 끝난 상태입니다. 이제 Mac과 연결한 케이블을 빼도 됩니다.

<a id="demo"></a>
## 3. 로그인 없이 터치와 음성 시험하기

![첫 화면에서 터치 테스트를 열고 아래쪽 버튼을 누릅니다. 음성으로 앱 열기 화면에는 명령 듣기 버튼이 있습니다.](images/demo.png)

- **터치 테스트**를 열고 화면 아래의 **터치 테스트**를 누른 뒤 손을 떼세요. 가운데 버튼이 자동으로 눌리고 **터치가 확인됐어요**가 표시되면 성공입니다.
- **돌아가기 → 음성으로 앱 열기 → 명령 듣기**를 누르고 마이크를 허용하세요. 처음에는 한국어 인식 파일을 내려받을 수 있습니다. **듣고 있어요**가 나오면 “계산기 열어 줘” 또는 “스카이라이드, 시계 열어 줘”라고 말해 보세요.
- 마이크 없이도 **계산기 열기**를 누르거나 앱 이름을 입력해 실행할 수 있습니다.

이 모드에서 한국어 음성은 iPhone 안에서 처리합니다. 화면 공유와 ChatGPT 로그인이 필요 없습니다. 위 이미지는 iPhone 12 mini 크기의 시뮬레이터에서 설치 단계별 화면을 띄워 캡처했고, 터미널과 설정 경로는 예시로 그렸습니다.

<a id="help"></a>
## 업데이트와 문제 해결

업데이트할 때는 위 설치 명령을 다시 실행하고 **같은 개발 팀**을 선택하세요. 설치 스크립트는 `~/Library/Caches/ai.devt.skyride/source`에서 소스를 갱신하고 빌드 도구를 재사용합니다. 다른 곳에 직접 복제한 개발용 저장소는 건드리지 않습니다.

| 증상 | 확인할 곳 |
|---|---|
| Xcode를 찾지 못함 | Xcode → Settings → Locations → Command Line Tools에서 설치한 Xcode를 선택합니다. |
| iPhone을 찾지 못함 | 잠금을 풀고 USB로 연결한 뒤 Device Hub에서 신뢰와 페어링 상태를 확인하세요. 터미널에서 Return을 누르면 다시 찾습니다. |
| 서명 또는 프로필 오류 | Xcode의 Apple Accounts에서 팀과 개발 인증서를 확인하세요. Network Extensions를 지원하는 팀으로 앱과 확장 두 개를 모두 서명해야 합니다. |
| 설정에 Skyride가 보이지 않음 | 로컬 네트워크 접근과 Wi-Fi를 확인하고 앱에서 페어링을 다시 시작하세요. |
| 연결 확인이 끝나지 않음 | 잠금을 풀고 앱을 화면에 띄운 상태로 VPN 허용 창을 확인하세요. 실패하면 기존 VPN 상태와 Wi-Fi 연결을 확인하고 다시 시도하세요. |
| 명령 듣기가 끝나거나 반응이 없음 | 화면에 표시된 안내와 마이크 권한을 확인하세요. 한국어 음성 인식 파일을 준비하는 동안 Wi-Fi를 유지하세요. **계산기 열기**로 기기 제어만 따로 시험할 수 있습니다. |

## Skydive로 여러 단계 실행하기

**ChatGPT 로그인**을 마친 뒤 **음성으로 시작**을 누릅니다. 마이크를 켜고 **전체 화면 공유**를 선택한 다음 공유 창을 닫습니다. 홈 화면이 열리면 “계산기 열고 47 곱하기 29 계산해 줘”라고 말합니다. 결과가 1,363인지 확인합니다.

- 알림과 로그인 화면을 포함한 전체 화면과 음성이 OpenAI로 전송됩니다. 보안 입력란이 나타나도 공유가 계속됩니다. 앱을 전환하거나 Skyride로 돌아와도 통화가 유지됩니다. 공유를 끝내려면 **공유 중지**를 누릅니다.
- 한글은 화면 키보드를 눌러 입력하도록 설정했습니다. 실제 키보드가 보이는 상태에서 사용하세요. 지원하는 하드웨어 배열은 **키보드**에서 선택할 수 있습니다.
- 로그인 정보와 페어링은 이 기기의 키체인에 저장합니다. 앱에서 **로그아웃**과 **페어링 해제**를 실행하고 iOS 개발자 모드에서 Skyride를 삭제하면 연결을 정리할 수 있습니다.

<a id="build"></a>
## 빌드와 검증

```sh
./Install.command --native --check
Tools/verify_native.sh
python3 -m unittest Tools.test_bootstrap Tools.test_install_native Tools.test_install_device
```

첫 명령은 개발 팀과 기기를 사용하지 않고 iOS용 Release 앱을 빌드해 확장 두 개, 앱 ID, WebRTC와 라이선스 파일을 확인합니다. 두 번째 명령은 빌드에 사용한 Swift 코드로 앱 열기, 좌표 변환, 오래된 입력 폐기와 터치 판정을 검사합니다. 실기기 조작과 Skydive 서버 연결은 따로 검증해야 합니다.

[Mobile Dive 원본](https://github.com/PallavAg/mobile-dive/tree/90228cabfa31b87b09ef60d14ae821793fda962b)과 도구를 다운로드한 뒤 SHA-256을 확인합니다. `Tools/prepare_native.py`가 Rust 라이브러리와 Swift 소스를 준비하고 `Native/project.yml`로 프로젝트를 만듭니다. 음성 응답에는 iOS 음성 합성을 씁니다. 생성된 파일은 `.build` 아래에만 둡니다.

시뮬레이터에서는 `python3 Tools/prepare_native.py --simulator`를 실행하고 `.build/native-sim/Skyride.xcodeproj`를 엽니다. 페어링과 전체 화면 공유에는 실제 iPhone이 필요합니다.
