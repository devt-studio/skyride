<p align="center"><img src="docs/images/hero.png" width="760" alt="Skyride에서 ‘계산기 열어 줘’라고 말해 앱을 여는 예시"></p>

# Skyride · iPhone을 한국어로 조작하기

**iOS 27 단독 실행판 0.5.1**은 iPhone에서 한국어 음성을 인식해 앱을 엽니다. 로그인 없이 음성 명령과 터치 테스트를 써 볼 수 있습니다. 설치가 끝나면 Mac을 분리해도 됩니다.

[이미지로 따라 하기](docs/NATIVE.ko.md)　·　[설치 스크립트](install.sh)　·　[English](docs/README.en.md)　·　[iOS 17 이상 구버전](docs/ICTRL.ko.md)

## Mac 터미널에서 설치하기

Apple Silicon Mac에 **Xcode 27.3 이상**을 설치하고, [Network Extensions를 사용할 수 있는 개발 팀](https://developer.apple.com/help/account/reference/supported-capabilities-ios/)의 Apple 계정으로 Xcode에 로그인하세요. 무료 Personal Team으로는 이 버전을 서명할 수 없습니다.

```sh
curl -fsSL https://raw.githubusercontent.com/devt-studio/skyride/main/install.sh | /bin/bash
```

1. 잠금을 푼 iPhone을 Mac에 연결하세요. 이미 페어링했다면 같은 Wi-Fi에서도 설치할 수 있습니다.
2. iPhone에서 **설정 → 개인정보 보호 및 보안 → 개발자 모드**를 켜고 재시동 후 승인하세요. [메뉴가 보이지 않을 때](docs/NATIVE.ko.md#developer-mode)
3. 터미널에서 기기와 개발 팀을 확인하고 `y`를 입력하세요. Mac에서 소스를 빌드하고 본인 개발 서명으로 설치합니다. **업데이트할 때도 같은 명령과 개발 팀을 사용하세요.**

## 첫 실행

[![Skyride에서 이 iPhone 페어링을 누르고 설정에서 승인한 뒤 연결 확인을 누르는 순서](docs/images/pair.png)](docs/NATIVE.ko.md#pair)

**연결 확인**이 끝나면 **음성으로 앱 열기 → 명령 듣기**를 누르세요. “듣고 있어요”가 나오면 **“계산기 열어 줘”**라고 말해 보세요. 마이크 없이 시험하려면 **계산기 열기**를 누르면 됩니다.

[터치 테스트와 음성 명령 가이드](docs/NATIVE.ko.md#demo)　·　[문제 해결](docs/NATIVE.ko.md#help)　·　[빌드와 검증](docs/NATIVE.ko.md#build)

## 화면 공유와 권한

페어링한 Skyride는 다른 앱을 열고 화면을 조작할 수 있습니다. 로컬 VPN을 켜면 기존 VPN이 끊길 수 있습니다. **음성으로 앱 열기**는 기기 안에서 음성을 처리하며 화면을 공유하지 않습니다.

선택 기능인 **Skydive**는 ChatGPT 로그인 후 사용자가 공유를 시작하면 알림과 로그인 화면을 포함한 전체 화면과 마이크 음성을 OpenAI에 보냅니다. 보안 입력란에서도 공유가 이어집니다. 종료하려면 **공유 중지**를 누르세요. 비공식 연동이며 실제 서버 연결은 검증하지 못했습니다.

## 개발 및 라이선스

[Mobile Dive](https://github.com/PallavAg/mobile-dive)의 기기 제어 엔진을 사용합니다. 이전 [iCTRL 실행기 버전](docs/ICTRL.ko.md)은 별도 앱을 설치합니다. Skyride의 새 코드는 [Apache-2.0](LICENSE)으로 공개합니다. 각 프로젝트의 저작권과 라이선스는 [NOTICE](NOTICE)에서 확인하세요.

[개발 문서](docs/DEVELOPMENT.md)　·　[기기 제어 방식 비교](docs/JOYRIDE.ko.md)
