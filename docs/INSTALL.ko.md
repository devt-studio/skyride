# Skyride 설치와 첫 실행

[처음으로](../README.md) · [English](README.en.md) · [Mac에서 빌드](DEVELOPMENT.md)

이 문서는 iCTRL 버전용입니다. iOS 27에서 앱 하나만 설치하려면 [단독 실행판 안내](NATIVE.ko.md)를 보세요.

**처음 설정하는 iPhone에는 컴퓨터와 USB 케이블이 필요합니다.** Mac과 Xcode를 쓸 수 있으면 아래 한 줄로 시작하세요. 이미 SideStore가 있고 개발자 디스크 이미지(DDI)를 마운트할 수 있다면 [iPhone에서 설치](#build)로 이동하세요. 두 앱의 개발 서명과 실행기 준비가 끝나면 사용 중에는 Mac 연결이 필요하지 않습니다.

이 안내는 iOS 17 이상인 본인 소유 테스트 기기를 기준으로 합니다. 실제 기기와 ChatGPT 계정에서 처음부터 끝까지 검증하지 못한 실험판입니다. UI 테스트 실행기는 다른 앱의 화면과 입력을 다룰 수 있으니 개인 계정과 중요한 자료가 없는 기기를 권합니다.

<a id="quick"></a>
## Mac에서 한 줄로 설치하기

Mac에서 Xcode 27 이상을 한 번 실행하고 iOS 개발 구성 요소를 설치하세요. Xcode의 **Settings → Accounts**에서 본인 Apple 계정으로 로그인합니다. iPhone을 USB로 연결하고 잠금을 푼 뒤 터미널에서 실행하세요.

```sh
git clone --depth 1 https://github.com/devt-studio/skyride.git && ./skyride/Install.command
```

이미 저장소를 받은 경우에는 그 폴더의 **Install.command**를 더블클릭하거나 그 안에서 `./Install.command`를 실행하세요. 기존 폴더의 파일을 덮어쓰지 않도록 처음 한 줄은 `skyride` 폴더가 없는 위치에서만 실행됩니다.

1. **iPhone에서 신뢰와 개발자 모드 승인**을 마치세요. 재시동했다면 잠금을 풀고 Mac에서 Return을 눌러 다시 찾습니다. 개발자 모드가 보이지 않으면 [Apple의 안내](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)에 따라 Xcode에서 기기를 페어링하세요.
2. **기기와 개발 팀**을 확인하세요. USB로 연결된 기기나 팀이 여러 개면 번호로 선택합니다. 팀이 표시되지 않으면 Xcode의 해당 계정에서 **Manage Certificates → + → Apple Development**로 개발 인증서를 준비한 뒤 Return을 누르세요. Apple 계정 암호는 터미널에 입력하지 마세요.
3. **`y`를 입력하면** Xcode가 필요에 따라 기기와 앱 ID를 등록하고 인증서와 개발 프로필을 만들거나 갱신합니다. 도우미는 DDI 마운트, 의존성 검증, 두 앱의 개발 서명, 설치와 실행을 차례로 진행합니다. 기존에 같은 ID로 설치된 앱이 업데이트될 수 있습니다.
4. iPhone에서 iCTRL 실행기의 권한을 확인하고 알림을 허용합니다. **iCTRL Server Ready → This device only**를 확인한 뒤 터미널에서 Return을 누르세요. Skyride에서 **이 iPhone의 iCTRL 연결**을 누르고 방금 요청한 페어링을 알림에서 승인합니다. 이제 [실시간 연결](#live)로 넘어가세요.

**설치 후**에는 케이블을 뽑아도 됩니다. 재시동했다면 [DDI를 다시 마운트](#reboot)하고 두 앱을 엽니다. [무료 개발 계정](https://developer.apple.com/help/account/basics/about-your-developer-account)은 기기당 앱 3개, 개발 프로필 7일 제한이 있습니다. 이 방식은 앱 두 자리를 사용합니다. 서명 갱신은 같은 팀으로 **Install.command**를 다시 실행하세요. 무료 팀을 포함한 실제 서명과 설치 성공 여부는 아직 실기기에서 확인하지 못했습니다.

**문제가 생기면** Xcode가 iPhone을 준비 완료로 표시하는지, 선택한 개발 팀에 기기 등록 권한이 있는지, 앱과 App ID 한도를 넘지 않았는지 확인하세요. 아래 SideStore 방식은 별도 설치 경로입니다. 기존 SideStore 설치와 한 줄 설치는 앱 ID가 다를 수 있습니다.

## 대안으로 SideStore 이용하기

| 필요한 것 | 역할 |
|---|---|
| `Skyride.ipa` | 화면을 읽고 기기 내 명령 또는 Skydive 연결을 관리하는 앱 |
| `iCTRLUITests-Runner.ipa` | UI 테스트를 통해 화면 확인과 탭·입력·스크롤을 수행하는 앱 |
| 개발자 모드와 DDI | iOS에서 UI 테스트 실행기를 구동하기 위한 환경 |
| SideStore 또는 개발용 서명 도구 | 소유자의 Apple 계정으로 두 IPA를 개발 서명하고 설치 |

<a id="build"></a>
## 1. 두 IPA 준비하기

**이미 설치 묶음을 받았다면** 파일 앱에서 ZIP을 한 번 탭해 압축을 풉니다. 폴더에 두 IPA가 있는지 확인하고 2단계로 이동하세요. GitHub의 **Code → Download ZIP**은 소스 파일입니다.

**설치 묶음이 없다면** GitHub 계정과 브라우저로 직접 만들 수 있습니다.

1. [Skyride 저장소](https://github.com/devt-studio/skyride)에서 **Fork → Create fork**를 선택하세요. 기본 브랜치만 복사해도 됩니다.
2. 본인 포크에서 **Actions**를 열고, 처음이라면 워크플로 내용을 검토한 후 실행을 활성화하세요. iPhone에서 메뉴가 숨겨지면 Safari의 데스크톱 웹 사이트 요청을 이용하세요.
3. **Build Skyride → Run workflow**를 누르고 `main`에서 실행합니다.
4. 완료된 실행을 열고 **Artifacts**의 `Skyride-kit.zip`을 내려받아 파일 앱에서 압축을 풉니다. GitHub에 로그인해야 하며 결과물은 하루 동안 유지됩니다.
5. 두 IPA와 `START-HERE.txt`가 들어 있는지 확인하세요. Apple 인증서와 계정 비밀번호를 GitHub에 넣지 마세요. 이 단계는 설치 파일만 만듭니다.

[빌드 설정](../.github/workflows/build.yml)은 포크에서만 결과물을 저장합니다. 원본 저장소에서는 빌드와 무결성 검사까지만 실행합니다. GitHub Actions 사용 가능 여부와 비용은 계정 정책을 따릅니다. [GitHub 수동 실행 안내](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)

## 2. SideStore와 개발자 모드 준비하기

이미 SideStore를 설정했다면 개발자 모드와 갱신 상태만 확인하세요.

1. [SideStore 준비물](https://docs.sidestore.io/docs/installation/prerequisites)과 [설치 절차](https://docs.sidestore.io/docs/installation/install)를 확인합니다. Windows, macOS 또는 Linux에서 iLoader를 준비합니다. iPhone에는 LocalDevVPN이 필요합니다.
2. 잠금을 해제한 iPhone을 USB로 연결하고 컴퓨터를 신뢰하세요. iLoader에서 본인 계정으로 SideStore를 설치하고 페어링을 끝냅니다. 페어링 파일은 외부로 공유하지 마세요.
3. **설정 → 일반 → VPN 및 기기 관리**에서 본인이 설치한 개발자 인증서를 확인합니다.
4. **설정 → 개인정보 보호 및 보안 → 개발자 모드**를 켜고 재시동한 뒤 다시 확인합니다. 메뉴가 없다면 컴퓨터와 기기 페어링을 먼저 확인하세요. [Apple 개발자 모드 안내](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
5. LocalDevVPN을 연결하고 SideStore에 로그인한 뒤 **My Apps**에서 SideStore 자체를 먼저 갱신합니다.

## 3. 두 앱 서명 및 설치

1. 최신 SideStore에서 **My Apps → +**를 눌러 `iCTRLUITests-Runner.ipa`를 선택합니다.
2. 같은 방법으로 `Skyride.ipa`를 설치하세요. iCTRL의 관리 앱인 `iCTRL.ipa`는 실행기와 별개의 앱입니다.
3. 두 앱이 **My Apps**에 있는지 확인하세요. 실행기에는 내부 `.xctest` 번들이 있어 오래된 서명 도구에서는 실행 직후 꺼질 수 있습니다.

**무료 Apple 계정**은 기기당 앱 3개가 한도이고 개발 프로필은 발급 후 7일에 만료됩니다. SideStore, 실행기, Skyride가 세 자리를 모두 사용합니다. SideStore에서 만료 전에 갱신하세요. [Apple 개발 계정 제한](https://developer.apple.com/help/account/basics/about-your-developer-account) · [SideStore FAQ](https://docs.sidestore.io/docs/faq)

**유료 개발 팀을 사용하는 Mac**에서는 개발용 와일드카드 프로필과 Apple Development 인증서, 개인 키, 등록한 기기가 이미 준비돼 있다면 설치 묶음에서 `Install.command`를 실행할 수 있습니다. 대상과 팀을 확인하고 ‘설치’를 입력하세요. 소스 저장소의 `Distribution` 폴더에는 IPA가 포함되지 않습니다. [빌드 및 서명 안내](DEVELOPMENT.md)

<a id="reboot"></a>
## 4. DDI 준비와 재시동

DDI는 iOS에서 UI 테스트 서비스를 실행하는 데 필요합니다. **처음 실행하기 전과 iPhone을 재시동할 때마다** 준비하세요.

- **Mac과 Xcode가 있는 경우** iPhone을 연결한 뒤 Xcode의 기기 관리 화면에서 개발 준비가 끝날 때까지 기다립니다. 무료 계정으로 위의 세 앱을 쓰는 경우에 적합합니다.
- **iPhone에서 마운트하는 경우** 호환되는 iCTRL 관리 앱 또는 StikDebug와 적합한 페어링 파일이 이미 준비돼 있다면 [iCTRL의 DDI 안내](https://github.com/OpenMinis/iCTRL#step-2--mount-the-ddi)를 따르세요. 이 도구를 별도로 사이드로드하려면 앱 한 자리가 더 필요할 수 있습니다. iOS 버전과 페어링 형식도 확인하세요.

Windows나 Linux에서 SideStore 설치를 완료해도 DDI가 준비됐다는 뜻은 아닙니다. 먼저 이용할 수 있는 마운트 방법을 확인하세요. 재부팅 후 앱 서명이 유효하다면 두 IPA를 새로 설치할 필요는 없습니다.

## 5. 기기 내부에서 연결하기

1. **iCTRLUITests-Runner**를 엽니다. iOS가 요청하는 기기 인증을 직접 처리하고 알림을 허용하세요. 로컬 네트워크 권한은 [실행기 안내](https://github.com/OpenMinis/iCTRL#step-3--launch-the-runner)를 확인하세요.
2. **iCTRL Server Ready** 알림에서 **This device only**를 확인합니다. 원격 접근과 주변 기기 검색은 꺼 두세요.
3. Skyride에서 **이 iPhone의 iCTRL 연결**을 누르고, 곧바로 표시되는 본인의 요청을 길게 눌러 **Allow**를 선택하세요. 다른 요청은 거절하세요.
4. **iPhone 연결됨**이 보이면 설정 앱 첫 화면을 열었다가 Skyride로 돌아옵니다. `설정 열고 일반 눌러`로 기기 내 조작을 먼저 시험하세요. 이 검사는 한국어 설정 화면을 기준으로 합니다.

<a id="live"></a>
## 6. Skydive Live 사용하기

**실제 서버 접속은 미검증입니다.** [OpenAI의 공식 지원 환경](https://learn.chatgpt.com/docs/features/skydive)은 데스크톱입니다. 이 실험판은 Joyride처럼 공개 OAuth 클라이언트 ID를 사용하므로 Codex라는 이름으로 권한을 요청할 수 있고, 서버에는 세션 플랫폼을 macOS로 표시합니다. 해당 동작을 원하지 않으면 취소하세요.

**처음에는** 첫 화면의 **커서 미리 보기**로 표시 예시를 확인할 수 있습니다. [Joyride와의 차이](JOYRIDE.ko.md)도 참고하세요.

1. 개인 알림과 민감한 화면을 닫고 조작할 앱을 선택하세요. 원하면 **커서 작은 창**과 **알림 센터에서 음소거·중지 사용**을 켜세요. 작은 창이 화면에 잡히거나 조작할 대상을 가릴 수 있습니다.
2. **ChatGPT 로그인 및 실시간 연결**을 누르고 공유 범위를 확인하세요. **한 번만 로그인하고 시작** 또는 **이번 연결 동안 로그인 유지**를 고르고 시스템 브라우저에서 로그인하세요. 연결을 유지할 때도 매번 화면 공유를 직접 승인합니다. 로그인 URL과 인증 코드를 전달하지 마세요.
3. 서비스가 실시간 세션을 수락하면 화면과 마이크 음성이 OpenAI로 전송되고 선택한 앱이 열립니다. ‘일반을 열어 줘’처럼 요청해 보세요. 기기 내 명령에 쓰는 ‘스카이라이드’ 호출어는 Live에 필요하지 않습니다.
4. 선택한 앱 안에서는 작은 창의 화살표로 AI가 가리킨 곳을, 원으로 탭한 위치를 확인하세요. 점선은 추정 위치입니다. 알림을 허용했다면 알림 센터에서 Skyride 알림을 길게 눌러 음소거하거나 중지하세요. 음소거는 내 목소리 전송만 끕니다.
5. 공유를 중단하려면 Skyride로 돌아오거나 **공유 중지**를 누르세요. 최대 10분 동안 작동하며 iCTRL 연결 만료 시 더 일찍 끝날 수 있습니다. 최근 5개 탭 위치를 확인하거나 지울 수 있습니다. **연결 종료** 후 실행기 알림의 **Stop Server**로 실행기도 종료합니다.
6. 페어링이 저장된 경우 다음에는 첫 화면에서 바로 실시간 연결을 선택할 수 있습니다. 기기 내 명령만 필요하다면 **iPhone에만 다시 연결**을 누르세요.

## 문제가 생기면

| 증상 | 확인할 내용 |
|---|---|
| 압축을 풀어도 IPA가 없음 | 소스 ZIP인지 확인하세요. 본인 포크에서 성공한 실행의 Artifacts를 사용합니다. |
| 실행기가 바로 사라짐 | 준비 알림이 있다면 백그라운드에서 실행 중입니다. 없다면 개발 서명, 개발자 모드, DDI와 알림 권한을 확인하세요. |
| 작은 창이 없음 | Live 전용 선택 기능입니다. 기기 지원과 iOS의 화면 속 화면 설정을 확인하세요. 공유를 마치면 Skyride에서 최근 탭 위치를 볼 수 있습니다. |
| 사용량 한도에 도달함 | 서버가 반환한 한도 안내입니다. 한도가 갱신된 뒤 다시 시도하세요. 자동으로 연결을 재시도하지 않습니다. |
| 페어링이 거절됨 | 새 요청이 있는지 확인하고, 오래된 연결 정보는 Skyride의 사용 방법과 실행기 양쪽에서 삭제하세요. |
| 실시간 로그인 또는 서버 접속 실패 | 계정의 Skydive 사용 가능 여부와 앱의 오류 문구를 확인하세요. 기기 내 명령 성공만으로 서버 접속을 확인할 수 없습니다. |
| 사용 중 작업이 멈춤 | 화면 전환, 잠금, 팝업 또는 같은 이름의 항목 여러 개가 원인일 수 있습니다. 화면을 직접 확인하세요. |

문제 제보에는 iOS 버전, 설치 경로, 멈춘 단계, 개인 정보를 가린 오류 문구만 남겨 주세요. 페어링 파일, 계정 정보, 인증 URL, 서명 파일, 전체 기기 로그는 올리지 마세요.
