"""Build, inspect and optionally install Skyride with its own iOS 27 extensions."""
import hashlib
import plistlib
import sys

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
        name, udid = select_device(tmp)
        props = next((p for _, (u, p) in install.connected_phones(tmp) if u == udid), None)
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

    project = prepare()
    derived = BUILD / ("derived-native" + suffix)
    run("xcodebuild", "-project", project / "Skyride.xcodeproj", "-scheme", "Skyride",
        "-configuration", "Release", "-destination", destination, "-derivedDataPath", derived,
        "-quiet", f"SKYRIDE_INSTALL_SUFFIX={suffix}", *signing, "build")
    app = derived / "Build/Products/Release-iphoneos/Skyride.app"
    bundle = "ai.devt.skyride" + suffix
    verify(app, bundle)
    if check:
        print("Skyride와 두 확장을 확인했어요. 서명하거나 설치하지 않았어요.")
        return
    run("codesign", "--verify", "--deep", "--strict", app)
    if not any(udid == u for _, (u, _) in install.connected_phones(tmp)):
        sys.exit("선택한 iPhone의 USB 연결이 끊겼어요.")
    run("xcrun", "devicectl", "device", "install", "app", "--device", udid, app)
    run("xcrun", "devicectl", "device", "process", "launch", "--device", udid, bundle)
    print("Skyride에서 ‘이 iPhone 페어링’을 눌러 주세요.")
