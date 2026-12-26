# Skyride 0.5 단독 실행판

iOS 27에서 Skyride 하나를 설치합니다. 로컬 VPN과 제어 센터 확장이 앱에 포함됩니다. 기존 [iCTRL 버전](INSTALL.ko.md)과 앱 ID가 달라 두 버전을 함께 설치할 수 있습니다. 접근성 이름으로 항목을 찾는 기기 내 명령과 커서 미리 보기는 iCTRL 버전에 있습니다.

## 설치

1. Apple Silicon Mac에 Xcode 27.3 이상을 설치하고 Apple 계정으로 로그인합니다. 개발 팀이 Network Extension과 Keychain Sharing을 지원해야 합니다.
2. 본인 소유의 iPhone을 USB로 연결합니다. Mac 신뢰를 승인하고 설정 → 개인정보 보호 및 보안 → 개발자 모드에서 개발자 모드를 켭니다. 재시동 뒤 승인합니다.
3. 저장소 폴더에서 `./Install.command --native`를 실행합니다. 기기와 개발 팀을 확인하고 설치합니다. 도우미가 필요한 Rust 도구와 XcodeGen을 프로젝트의 `.build` 안에 준비합니다.
4. Wi-Fi에서 **이 iPhone 페어링**을 누릅니다. 로컬 네트워크 접근을 허용하고 iOS 설정의 개발자 모드에서 Skyride를 승인합니다.
5. 앱으로 돌아와 **연결 확인**을 누릅니다. 로컬 VPN이 기존 VPN을 끊을 수 있습니다. 개발자 디스크 이미지가 필요하면 파일을 내려받아 Apple에 기기 정보를 보내고 설치합니다.
6. **터치 테스트**를 열고 테스트를 시작합니다. 손을 대지 않은 상태에서 가운데 버튼이 눌려야 합니다. 이 단계에는 ChatGPT 로그인이 필요 없습니다.

## 음성 조작

**ChatGPT 로그인**을 마친 뒤 **음성으로 시작**을 누릅니다. 마이크를 켜고 **전체 화면 공유**를 선택한 다음 공유 창을 닫습니다. 홈 화면이 열리면 “계산기 열고 47 곱하기 29 계산해 줘”라고 말합니다. 결과가 1,363인지 확인합니다.

- 알림과 로그인 화면을 포함한 전체 화면과 음성이 OpenAI로 전송됩니다. 보안 입력란이 나타나도 공유가 계속됩니다. 앱을 전환하거나 Skyride로 돌아와도 통화가 유지됩니다. 공유를 끝내려면 **공유 중지**를 누릅니다.
- 한글은 화면 키보드를 눌러 입력하도록 설정했습니다. 실제 키보드가 보이는 상태에서 사용하세요. 지원하는 하드웨어 배열은 **키보드**에서 선택할 수 있습니다.
- 로그인 정보와 페어링은 이 기기의 키체인에 저장합니다. 앱에서 **로그아웃**과 **페어링 해제**를 실행하고 iOS 개발자 모드에서 Skyride를 삭제하면 연결을 정리할 수 있습니다.

## 빌드와 검증

```sh
./Install.command --native --check
Tools/verify_native.sh
python3 -m unittest Tools.test_install_native Tools.test_install_device
```

첫 명령은 개발 팀과 기기를 사용하지 않고 iOS용 Release 앱을 빌드해 확장 두 개, 앱 ID, WebRTC와 라이선스 파일을 확인합니다. 두 번째 명령은 빌드에 사용한 Swift 코드로 앱 열기, 좌표 변환, 오래된 입력 폐기와 터치 판정을 검사합니다. 실기기 조작과 Skydive 서버 연결은 따로 검증해야 합니다.

[Mobile Dive 원본](https://github.com/PallavAg/mobile-dive/tree/90228cabfa31b87b09ef60d14ae821793fda962b)과 도구를 다운로드한 뒤 SHA-256을 확인합니다. `Tools/prepare_native.py`가 Rust 라이브러리와 Swift 소스를 준비하고 `Native/project.yml`로 프로젝트를 만듭니다. 음성 응답에는 iOS 음성 합성을 씁니다. 생성된 파일은 `.build` 아래에만 둡니다.

시뮬레이터에서는 `python3 Tools/prepare_native.py --simulator`를 실행하고 `.build/native-sim/Skyride.xcodeproj`를 엽니다. 페어링과 전체 화면 공유에는 실제 iPhone이 필요합니다.
