"""Set up Skyride and its separate iCTRL runner with the owner's local Xcode account."""
import argparse
import hashlib
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from Distribution import install
from Tools import build_kit

BUILD = ROOT / ".build"
RUNNER_DIR = "iCTRLUITests-Runner.app"
PLUGIN = "PlugIns/iCTRLUITests.xctest"


def run(*args, **kwargs):
    return subprocess.run(args, cwd=ROOT, check=True, **kwargs)


def development_teams():
    # A certificate's OU is the team ID. The text in parentheses in its
    # common name can be the developer's ID instead. Never export private keys.
    result = subprocess.run(["security", "find-certificate", "-a", "-c", "Apple Development", "-p"],
                            capture_output=True)
    teams = set()
    for pem in re.findall(rb"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----",
                          result.stdout, re.S):
        cert = subprocess.run(["/usr/bin/openssl", "x509", "-noout", "-subject", "-nameopt", "multiline",
                               "-checkend", "0"], input=pem, capture_output=True)
        if not cert.returncode:
            match = re.search(rb"(?m)^\s*(?:organizationalUnitName|OU)\s*=\s*([A-Z0-9]{10})\s*$", cert.stdout)
            if match:
                teams.add(match[1].decode())
    return sorted(teams)


def choose_team():
    while True:
        teams = development_teams()
        print("Xcode에 로그인한 본인의 개발 팀을 사용하세요. Apple 계정 암호를 터미널에 입력하지 마세요.")
        if teams:
            for i, team in enumerate(teams, 1):
                print(f"  {i}. {team}")
            if len(teams) == 1:
                return teams[0]
        else:
            print("Xcode → Settings → Accounts에서 로그인하고 Manage Certificates → + → Apple Development를 선택하세요.")
        choice = input("팀 번호 또는 Team ID를 입력하세요. Return을 누르면 다시 찾습니다. ").strip().upper()
        if choice.isdecimal() and len(choice) < 5 and 1 <= int(choice) <= len(teams):
            return teams[int(choice) - 1]
        if re.fullmatch(r"[A-Z0-9]{10}", choice):
            return choice


def select_device(tmp, *, wireless=False):
    while True:
        try:
            return install.device(tmp, require_ddi=False, wireless=wireless)
        except install.DeviceNotReady as issue:
            print(issue)
            print("iPhone의 설정 → 개인정보 보호 및 보안 → 개발자 모드를 확인하세요. 메뉴가 없으면 Xcode에서 먼저 페어링하세요.")
            if input("준비 후 Return으로 다시 찾거나 q로 취소하세요. ").strip().lower() == "q":
                sys.exit("취소했어요.")


def confirm(name, team):
    print(f"\n설치할 iPhone  {name}\n개발 팀  {team}")
    print("Xcode가 필요하면 이 팀에 기기와 앱 ID를 등록하고 개발 인증서 및 프로필을 만들거나 갱신합니다.")
    print("Skyride와 iCTRL 실행기 두 앱을 설치하고 실행합니다. 같은 ID의 앱은 업데이트될 수 있어요.")
    print("iCTRL은 다른 앱을 읽고 조작할 수 있습니다. 본인 소유 테스트 기기에서만 사용하세요.")
    return input("진행하려면 y를 입력하세요. [y/N] ").strip().lower() == "y"


def build(udid, team):
    # Stable team-specific IDs let subsequent installs refresh the same pair.
    suffix = ".t" + hashlib.sha256(team.encode("ascii")).hexdigest()[:12]
    app_id = "ai.devt.sonkkeut" + suffix
    runner_id = app_id + ".tests.xctrunner"
    derived = BUILD / ("quick" + suffix)
    destination = f"platform=iOS,id={udid}" if udid else "generic/platform=iOS"
    signing = (["-allowProvisioningUpdates", "-allowProvisioningDeviceRegistration",
                f"DEVELOPMENT_TEAM={team}"] if udid else
               ["DEVELOPMENT_TEAM=", "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO"])
    run("xcodebuild", "-project", "Sonkkeut.xcodeproj", "-scheme", "Sonkkeut",
        "-configuration", "Debug", "-destination", destination, "-destination-timeout", "60",
        "-derivedDataPath", derived, "-quiet", f"SKYRIDE_INSTALL_SUFFIX={suffix}",
        *signing, "build-for-testing")
    product = derived / "Build/Products/Debug-iphoneos"
    app = product / "Sonkkeut.app"
    host = product / "SonkkeutRunner-Runner.app"
    check_id(app, app_id)
    check_id(host, runner_id)
    if not (app / "Frameworks/WebRTC.framework/WebRTC").is_file():
        sys.exit("Skyride 빌드에 WebRTC가 없어요.")
    return app, host, app_id, runner_id


def check_id(bundle, expected):
    if plistlib.loads((bundle / "Info.plist").read_bytes())["CFBundleIdentifier"] != expected:
        sys.exit(f"{bundle.name}의 앱 식별자가 일치하지 않아 중지했어요.")


def prepare_runner(original, target, runner_id):
    # Adjust the two bundle IDs in a temporary copy. The pinned upstream IPA
    # stays unchanged. The signing helper signs the nested test before its host.
    base = f"Payload/{RUNNER_DIR}/"
    entries = {base + "Info.plist", base + PLUGIN + "/Info.plist"}
    with zipfile.ZipFile(original) as src, zipfile.ZipFile(target, "w") as dst:
        for item in src.infolist():
            data = src.read(item)
            if item.filename in entries:
                info = plistlib.loads(data)
                if info["CFBundleIdentifier"] != install.PACKAGES[build_kit.RUNNER]:
                    sys.exit("iCTRL 원본의 식별자를 확인할 수 없어요.")
                info["CFBundleIdentifier"] = runner_id
                data = plistlib.dumps(info, fmt=plistlib.FMT_BINARY)
                entries.remove(item.filename)
            dst.writestr(item, data)
    if entries:
        sys.exit("iCTRL 실행기 또는 내부 테스트 번들이 없어요.")


def sign_runner(tmp, ipa, profile, team):
    if not profile.is_file():
        sys.exit("Xcode에서 테스트 실행기 개발 프로필을 만들지 못했어요. 계정과 서명 설정을 확인하세요.")
    signed = tmp / "signed.ipa"
    run("/bin/bash", ROOT / "Distribution/ThirdParty/sign-ipa.sh", "-i", ipa,
        "-o", signed, "-p", profile, "-t", team)
    return signed


def setup(tmp, check):
    print("Skyride • iPhone 설치 도우미")
    version = run("xcodebuild", "-version", capture_output=True, text=True).stdout
    match = re.search(r"Xcode (\d+)", version)
    if not match or int(match[1]) < 27:
        sys.exit("Xcode 27 이상과 iOS SDK를 준비하세요.")
    if check:
        print("검사 모드 • 기기와 개발 계정에 접근하거나 앱을 설치하지 않습니다.")
        udid, team = None, "CHECKONLY0"
    else:
        print("잠금을 푼 iPhone을 USB로 연결하고 이 Mac을 신뢰하세요.")
        name, udid = select_device(tmp)
        team = choose_team()
        if not confirm(name, team):
            sys.exit("설치를 취소했어요.")
        print("개발자 디스크 이미지(DDI)를 준비합니다. iPhone 잠금을 풀어 두세요.")
        run("xcrun", "devicectl", "device", "info", "ddiServices", "--device", udid,
            "--auto-mount-ddis", "--timeout", "120", "--quiet")

    BUILD.mkdir(exist_ok=True)
    print("1/3  iCTRL과 WebRTC를 준비하고 다운로드한 파일을 검증합니다.")
    original = tmp / build_kit.RUNNER
    build_kit.get_runner(original)
    run("zsh", ROOT / "Tools/PrepareWebRTC.command")
    print("2/3  Skyride와 UI 테스트용 앱을 빌드합니다. 처음에는 몇 분 걸릴 수 있어요.")
    app, host, app_id, runner_id = build(udid, team)
    print("3/3  이 팀의 앱 식별자로 iCTRL 실행기를 준비합니다.")
    ipa = tmp / "runner.ipa"
    prepare_runner(original, ipa, runner_id)
    if not check:
        ipa = sign_runner(tmp, ipa, host / "embedded.mobileprovision", team)
    run("/usr/bin/ditto", "-x", "-k", ipa, tmp / "runner")
    runner = tmp / "runner/Payload" / RUNNER_DIR
    check_id(runner, runner_id)
    check_id(runner / PLUGIN, runner_id)
    if not (runner / PLUGIN / "iCTRLUITests").is_file():
        sys.exit("iCTRL UI 테스트 실행 파일이 없어요.")
    if check:
        print("빌드와 실행기 구성을 확인했어요. 개발 서명, 설치, 로그인은 실행하지 않았어요.")
        return

    for bundle in (runner, app):
        run("/usr/bin/codesign", "--verify", "--deep", "--strict", bundle)
    if not any(phone == udid for _, (phone, _) in install.connected_phones(tmp)):
        sys.exit("선택한 iPhone의 USB 연결이 끊겼어요. 다른 기기에는 설치하지 않습니다.")
    install.install_and_launch(udid, [runner, app], [runner_id, app_id])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Build and inspect without signing or installing.")
    parser.add_argument("--native", action="store_true", help="Build standalone Skyride for iOS 27.")
    args = parser.parse_args()
    if sys.platform != "darwin":
        sys.exit("Mac과 Xcode가 필요합니다.")
    with tempfile.TemporaryDirectory(prefix="skyride-") as folder:
        if args.native:
            from Tools.install_native import install_native
            install_native(Path(folder), args.check)
        else:
            setup(Path(folder), args.check)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, EOFError):
        sys.exit("\n취소했어요.")
    except subprocess.CalledProcessError as error:
        sys.exit(f"{Path(error.cmd[0]).name} 단계에서 중지했어요. 위 오류를 확인한 뒤 같은 설치 명령을 다시 실행하세요.")
    except (OSError, KeyError, ValueError, zipfile.BadZipFile) as error:
        sys.exit(f"설치 준비를 마치지 못했어요. {error}")
