#!/usr/bin/env python3
"""Build two IPAs for device-owner signing, without a developer account."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / ".build"
RUNNER = "iCTRLUITests-Runner.ipa"
VERSION = "v1.98.16"
RUNNER_URL = f"https://github.com/OpenMinis/iCTRL/releases/download/{VERSION}/{RUNNER}"
RUNNER_SHA256 = "67450de1524837b137b1ba0175ed16c8850b951ef0127c7c765aa8f3c4702652"


def run(*argv, cwd=ROOT):
    subprocess.run(argv, cwd=cwd, check=True)


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def get_runner(destination):
    cache = BUILD / f"iCTRL-{VERSION}.ipa"
    if not cache.exists() or sha256(cache) != RUNNER_SHA256:
        run("curl", "--fail", "--location", "--proto", "=https", "--proto-redir", "=https",
            "--retry", "2", "--max-time", "180", RUNNER_URL, "-o", destination)
        if sha256(destination) != RUNNER_SHA256:
            sys.exit("iCTRL download failed SHA-256 verification.")
        shutil.copyfile(destination, cache)
    else:
        shutil.copyfile(cache, destination)


def build_skyride(staging, destination):
    run("zsh", ROOT / "Tools/PrepareWebRTC.command")
    derived = BUILD / "kit-derived"
    run("xcodebuild", "-project", "Sonkkeut.xcodeproj", "-scheme", "Sonkkeut",
        "-configuration", "Release", "-destination", "generic/platform=iOS",
        "-derivedDataPath", derived, "-quiet", "DEVELOPMENT_TEAM=",
        "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "build")
    app = staging / "Payload/Sonkkeut.app"
    app.parent.mkdir()
    run("ditto", "--noextattr", "--norsrc", derived / "Build/Products/Release-iphoneos/Sonkkeut.app", app)
    run("xcrun", "strip", "-S", "-x", app / "Sonkkeut")
    # Local integrity signatures only. The owner must sign again for iOS.
    for item in (app / "Frameworks/WebRTC.framework", app):
        run("codesign", "--force", "--sign", "-", "--timestamp=none", item)
    run("codesign", "--verify", "--deep", "--strict", app)
    run("zip", "-qry", destination, "Payload", cwd=staging)


def main():
    if sys.platform != "darwin":
        sys.exit("Use a Mac with Xcode 27 or the manual GitHub Actions build.")
    BUILD.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=BUILD) as tmp:
        staging = Path(tmp)
        kit = staging / "Skyride-kit"
        kit.mkdir()
        dist = ROOT / "Distribution"
        for filename in ("Install.command", "install.py", "START-HERE.txt"):
            shutil.copy2(dist / filename, kit / filename)
        third = kit / "ThirdParty"
        third.mkdir()
        for name in ("Attribution.txt", "Runner.txt", "Joyride-License.txt", "WebRTC-License.txt",
                     "Stardive-License.txt", "Stardive-Notice.txt", "iCTRL-LICENSE.txt", "iCTRL-NOTICE.md", "sign-ipa.sh"):
            shutil.copy2(dist / "ThirdParty" / name, third / name)
        for name in ("LICENSE", "NOTICE"):
            shutil.copy2(ROOT / name, kit / name)
        get_runner(kit / RUNNER)
        build_skyride(staging, kit / "Skyride.ipa")
        manifest = "".join(f"{sha256(kit / name)}  {name}\n" for name in ["Skyride.ipa", RUNNER])
        (kit / "SHA256SUMS").write_text(manifest)
        run(sys.executable, kit / "install.py", "--check")
        output = staging / "Skyride-kit.zip"
        with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            for f in sorted(kit.rglob("*")):
                if f.is_file():
                    archive.write(f, f.relative_to(staging))
        os.replace(output, BUILD / output.name)
        print(manifest, end="")
        print("Built .build/Skyride-kit.zip. Both IPAs require development signing.")


if __name__ == "__main__":
    main()
