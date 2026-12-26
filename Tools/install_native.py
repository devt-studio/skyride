"""Build, inspect and optionally install Skyride with its own iOS 27 extensions."""
import hashlib
import plistlib
import sys
import subprocess

from Distribution import install
from Tools.install_device import BUILD, check_id, choose_team, run, select_device
from Tools.prepare_native import prepare
from Tools.native_signing import signing_options


def verify(app, bundle):
    check_id(app, bundle)
    for name, suffix in [("SkyrideRoute", ".route"), ("SkyrideControls", ".Controls")]:
        check_id(app / "PlugIns" / (name + ".appex"), bundle + suffix)
    info = plistlib.loads((app / "Info.plist").read_bytes())
    if info["UIDeviceFamily"] != [1] or "screen-capture" not in info["UIBackgroundModes"]:
        sys.exit("기기 또는 화면 공유 설정을 확인하세요.")
    if not info["DiveControlGroup"].endswith(bundle + ".Controls"):
        sys.exit("제어 센터 그룹이 맞지 않아요.")
    for item in ["Skyride", "Frameworks/WebRTC.framework/WebRTC", "KeyboardLayouts.json",
                 "MobileDive-LICENSE.txt", "MobileDive-NOTICE.txt", "RoamRun-LICENSE.txt",
                 "iphone-control-LICENSE.txt", "Context-LICENSE.txt", "THIRD-PARTY-LICENSES.txt"]:
        if not (app / item).is_file():
            sys.exit(f"빌드에 {item} 파일이 없어요.")


def install_native(tmp, check):
    print("Skyride 0.5.1 • iOS 27 단독 실행판")
    suffix = ""
    destination = "generic/platform=iOS"
    signing = ["CODE_SIGNING_ALLOWED=NO"]
    if not check:
        print("잠금을 푼 iPhone을 USB로 연결하거나 페어링한 Mac과 같은 Wi-Fi에 연결하세요.")
        name, udid = select_device(tmp, wireless=True)
        props = next((p for _, (u, p) in install.connected_phones(tmp, wireless=True) if u == udid), None)
        if not props or int(props["osVersionNumber"].split(".")[0]) < 27:
            sys.exit("iOS 27 이상인 iPhone을 연결하세요.")
        team = choose_team()
        print(f"{name}에 {team} 팀으로 Skyride와 로컬 VPN·제어 센터 확장을 설치해요.")
        print("Xcode가 기기와 앱 ID를 등록하거나 프로필을 갱신할 수 있어요.")
        if input("설치하려면 y를 입력하세요. [y/N] ").strip().lower() != "y":
            sys.exit("설치를 취소했어요.")
        suffix = ".t" + hashlib.sha256(team.encode("ascii")).hexdigest()[:12]
        destination = "platform=iOS,id=" + udid
        signing = [f"DEVELOPMENT_TEAM={team}", *signing_options("ai.devt.skyride" + suffix, team, udid)]

    print("1/3  설치 도구와 라이브러리를 준비합니다. 첫 빌드에는 몇 분이 걸릴 수 있어요.")
    project = prepare()
    print("2/3  Skyride와 확장 두 개를 빌드합니다.")
    derived = BUILD / ("derived-native" + suffix)
    run("xcodebuild", "-project", project / "Skyride.xcodeproj", "-scheme", "Skyride",
        "-configuration", "Release", "-destination", destination, "-derivedDataPath", derived,
        "-quiet", f"SKYRIDE_INSTALL_SUFFIX={suffix}", *signing, "build")
    app = derived / "Build/Products/Release-iphoneos/Skyride.app"
    bundle = "ai.devt.skyride" + suffix
    print("3/3  빌드 결과를 검사합니다.")
    verify(app, bundle)
    if check:
        print("Skyride와 두 확장을 확인했어요. 서명하거나 설치하지 않았어요.")
        return
    run("codesign", "--verify", "--deep", "--strict", app)
    if not any(udid == u for _, (u, _) in install.connected_phones(tmp, wireless=True)):
        sys.exit("선택한 iPhone이 연결되어 있지 않아요. 다른 기기에는 설치하지 않아요.")
    run("xcrun", "devicectl", "device", "install", "app", "--device", udid, app)
    print("설치가 끝났어요. iPhone에서 Skyride를 엽니다.")
    try:
        run("xcrun", "devicectl", "device", "process", "launch", "--device", udid, bundle)
    except subprocess.CalledProcessError:
        print("자동 실행하지 못했어요. 잠금을 풀고 홈 화면에서 Skyride를 여세요.")
    print("처음이라면 ‘이 iPhone 페어링’을 누르세요. 설치 가이드 https://github.com/devt-studio/skyride/blob/main/docs/NATIVE.ko.md")
