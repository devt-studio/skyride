"""Mac helper for the owner's previously registered development devices."""
import datetime
import hashlib
import json
import pathlib
import plistlib
import subprocess
import sys
import tempfile
import zipfile

HERE = pathlib.Path(__file__).resolve().parent
PACKAGES = {"iCTRLUITests-Runner.ipa": "com.openminis.ictrl.uitests.xctrunner",
            "Skyride.ipa": "ai.devt.sonkkeut"}
RUNNER_SHA = "67450de1524837b137b1ba0175ed16c8850b951ef0127c7c765aa8f3c4702652"


def verify():
    manifest = {}
    for line in (HERE / "SHA256SUMS").read_text().splitlines():
        digest, name = line.split("  ", 1)
        manifest[name] = digest
    for name, bundle in PACKAGES.items():
        path = HERE / name
        checksum = hashlib.sha256(path.read_bytes()).hexdigest()
        if checksum != manifest.get(name) or (name.startswith("iCTRL") and checksum != RUNNER_SHA):
            sys.exit(f"{name} 파일 검증에 실패했어요.")
        with zipfile.ZipFile(path) as z:
            files = [f for f in z.namelist() if f.endswith(".app/Info.plist") and f.count("/") == 2]
            if len(files) != 1 or plistlib.loads(z.read(files[0]))["CFBundleIdentifier"] != bundle:
                sys.exit("다른 앱이 들어 있어 설치를 중지했어요.")
            if z.testzip() or any("mobileprovision" in f or ".." in f.split("/") or f.startswith("/") for f in z.namelist()):
                sys.exit("설치 파일 구조를 확인하지 못했어요.")
            if name.startswith("iCTRL") and not any(f.endswith(".xctest/iCTRLUITests") for f in z.namelist()):
                sys.exit("테스트 실행기가 없어요.")
    print("Skyride와 iCTRL 1.98.16 설치 파일을 확인했어요.")


def select(items, label):
    if len(items) == 1:
        return items[0]
    for i, pair in enumerate(items, 1):
        print(i, pair[0])
    index = input(f"{label} 번호를 입력해 주세요. ").strip()
    if not index.isdecimal() or not 1 <= int(index) <= len(items):
        sys.exit("선택을 취소했어요.")
    return items[int(index) - 1]


def connected_phones(tmp, *, wireless=False):
    out = tmp / "devices.json"
    subprocess.run(["xcrun", "devicectl", "list", "devices", "--timeout", "12", "--json-output", out],
                   check=True, stdout=subprocess.DEVNULL)
    phones = []
    for item in json.loads(out.read_bytes())["result"]["devices"]:
        fields = item.get("properties", {})
        link = {**fields.get("connection", {}), **item.get("connectionProperties", {})}
        hw = {**fields.get("hardware", {}), **item.get("hardwareProperties", {})}
        props = {**fields.get("software", {}), **fields.get("state", {}), **item.get("deviceProperties", {})}
        transport = link.get("transportType")
        available = transport in ("wired", "usb") or (
            wireless and transport in ("localNetwork", "wifi") and link.get("tunnelState") != "unavailable")
        if (available and link.get("pairingState") == "paired"
                and hw.get("productType", "").startswith("iPhone") and hw.get("udid")
                and not hw.get("isVirtual", False) and hw.get("fidelity") != "simulated"):
            name = "".join(c for c in props.get("name", "iPhone") if c.isprintable())
            title = f'{name} ({hw["productType"]}, {hw["udid"][-4:]})'
            if wireless:
                title += " · " + ("USB" if transport in ("wired", "usb") else "Wi-Fi")
            phones.append((title, (hw["udid"], props)))
    return phones


class DeviceNotReady(SystemExit):
    """The user can plug in, pair or enable Developer Mode and retry."""


def device(tmp, require_ddi=True, *, wireless=False):
    phones = connected_phones(tmp, wireless=wireless)
    if not phones:
        if wireless:
            raise DeviceNotReady("iPhone의 잠금을 풀고 USB로 연결하세요. 이미 페어링했다면 같은 Wi-Fi에서도 사용할 수 있어요.")
        raise DeviceNotReady("설치할 iPhone을 USB로 연결하고 Mac 신뢰와 페어링을 마쳐 주세요.")
    name, (udid, props) = select(phones, "기기")
    if wireless and props.get("developerModeStatus") != "enabled":
        # CoreDevice can cache a disabled state across the Developer Mode restart.
        subprocess.run(["xcrun", "devicectl", "device", "info", "lockState", "--device", udid,
                        "--timeout", "12", "--quiet"], capture_output=True)
        props = next((p for _, (u, p) in connected_phones(tmp, wireless=True) if u == udid), {})
    if props.get("developerModeStatus") != "enabled":
        raise DeviceNotReady("iPhone에서 개발자 모드를 켜고 재시동한 뒤 승인해 주세요.")
    if require_ddi and not props.get("ddiServicesAvailable"):
        sys.exit("Xcode의 기기 관리 화면에서 iPhone을 선택해 개발자 디스크 이미지 준비를 마쳐 주세요.")
    if int(props["osVersionNumber"].split(".")[0]) < 17:
        sys.exit("iOS 17 이상에서 사용할 수 있어요.")
    return name, udid


def profile(udid):
    profiles = []
    for sub in ["Developer/Xcode/UserData/Provisioning Profiles", "MobileDevice/Provisioning Profiles"]:
        for p in (pathlib.Path.home() / "Library" / sub).glob("*.mobileprovision"):
            result = subprocess.run(["security", "cms", "-D", "-i", p], capture_output=True)
            if result.returncode:
                continue
            info = plistlib.loads(result.stdout)
            ent = info.get("Entitlements", {})
            team = ent.get("com.apple.developer.team-identifier")
            if not team or ent.get("application-identifier") != team + ".*" or not ent.get("get-task-allow"):
                continue
            if udid not in info.get("ProvisionedDevices", []) or info["ExpirationDate"] <= datetime.datetime.utcnow():
                continue
            profiles.append((f'{info["TeamName"]} · {team} · {info["ExpirationDate"].date()}', p))
    if not profiles:
        sys.exit("이 iPhone을 포함한 와일드카드(*) 개발 프로필이 없어요. Xcode에서 개발팀과 기기 등록을 먼저 확인해 주세요.")
    return select(profiles, "개발 프로필")


def install_and_launch(udid, apps, identifiers):
    for app in apps:
        subprocess.run(["xcrun", "devicectl", "device", "install", "app", "--device", udid, app], check=True)
    for index, identifier in enumerate(identifiers):
        subprocess.run(["xcrun", "devicectl", "device", "process", "launch", "--device", udid, identifier], check=True)
        if index == 0:
            input("iPhone에서 실행기 알림을 허용하고 ‘This device only’를 확인한 뒤 Return을 누르세요. ")
    print("Skyride에서 ‘이 iPhone의 iCTRL 연결’을 누르고, iCTRL 알림에서 Skyride 요청을 승인해 주세요.")


def main():
    verify()
    if sys.argv[1:] == ["--check"]:
        return
    if sys.argv[1:]:
        sys.exit("파일만 검사하려면 --check 옵션을 사용해 주세요.")
    with tempfile.TemporaryDirectory(prefix="sonkkeut-") as temp:
        tmp = pathlib.Path(temp)
        name, udid = device(tmp)
        title, path = profile(udid)
        print(f"기기  {name}\n개발 팀  {title}")
        print("Skyride와 별도의 iCTRL 실행기를 개발 서명해 설치하고 실행해요. 같은 ID의 기존 앱은 업데이트될 수 있어요.")
        print("iCTRL은 화면과 입력을 제어할 수 있어요. 직접 시작한 연결만 승인해 주세요.")
        if input("본인 소유의 테스트 기기라면 ‘설치’를 입력해 주세요. ").strip() != "설치":
            sys.exit("설치하지 않았어요.")
        apps = []
        for name in PACKAGES:
            subprocess.run(["/bin/bash", HERE / "ThirdParty/sign-ipa.sh", "-i", HERE / name,
                            "-o", tmp / name, "-p", path], check=True)
            staging = tmp / (name + ".stage")
            subprocess.run(["/usr/bin/ditto", "-x", "-k", tmp / name, staging], check=True)
            app, = (staging / "Payload").glob("*.app")
            subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", app], check=True)
            apps.append(app)
        install_and_launch(udid, apps, PACKAGES.values())


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError, ValueError, KeyError) as exc:
        sys.exit(f"중지했어요. 마지막 안내를 확인해 주세요. {exc}")
