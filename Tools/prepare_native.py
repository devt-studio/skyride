"""Build the pinned Mobile Dive runtime and assemble the Skyride Xcode project."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from Tools import native_tools

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / ".build"
DIVE = BUILD / "dive"
PIN = "90228cabfa31b87b09ef60d14ae821793fda962b"
DIGEST = "c6adb0fe0e246bde5f9354f262253490be59b4f298884281b5cc1a2fdc3df790"
FLIGHT = DIVE / "build/TestFlight"
RUNTIME = """
Brain BrowserLogin CallControl CallMemory Capture CaptureAudio Channel Consent
ControlRecovery FlightAssets FlightConnector FlightDriver FlightFault FlightLive FlightModel
FlightOpening FlightPath FlightPolicy FlightPort FlightSupport GlideAccount LaunchName LiveVoice
OwnerAsk PhoneCall PhoneMove PhoneSession PilotAction RecoveryTunnel RouterAccount RouterCall
RouterModels RouterProbe RouterSetup ScreenFrame ScreenPatch ScreenPose ScreenScope SelfPair
SessionNotices SkydiveRenderer SpokenReply StartAction StartGate TapReceipt TypingLayout
""".split()


def command(*args, cwd=ROOT, **env):
    subprocess.run(args, cwd=cwd, env={**os.environ, **env}, check=True)


def download():
    archive = BUILD / f"dive-{PIN}.tar.gz"
    if not archive.exists():
        partial = archive.with_suffix(".download")
        command("curl", "-fsSL", "--proto", "=https", "--retry", "2",
                f"https://codeload.github.com/PallavAg/mobile-dive/tar.gz/{PIN}", "-o", partial)
        partial.replace(archive)
    if hashlib.sha256(archive.read_bytes()).hexdigest() != DIGEST:
        archive.unlink()
        sys.exit("Mobile Dive 소스 검증에 실패했어요.")
    DIVE.mkdir(exist_ok=True)
    command("tar", "xzf", archive, "--strip-components", "1", "-C", DIVE)


def adapt(source, dest):
    # Do not alter the downloaded source or its notices.
    text = source.read_text()
    for old, new in [("Mobile Dive", "Skyride"), ("MobileDive", "Skyride"),
                     ("mobiledive", "skyride"), ("io.github.pallavag.skydive.live", "ai.devt.skyride"),
                     ("local.divelab.diveflight.pairing", "ai.devt.skyride.pairing")]:
        text = text.replace(old, new)
    dest.write_text("// Adapted by Dev T for Skyride (identity and integration). See MobileDive-NOTICE.txt.\n" + text)


def stage(simulator):
    out = BUILD / ("native-sim" if simulator else "native")
    out.mkdir(exist_ok=True)
    runtime = out / "Runtime"
    src = FLIGHT / "src"
    for name in ["Runtime", "Route", "Controls"]:
        if (out / name).exists():
            shutil.rmtree(out / name)
    runtime.mkdir()
    for name in RUNTIME:
        adapt(src / "App" / f"{name}.swift", runtime / f"{name}.swift")
    for patch in ("system-speech.patch", "local-check.patch"):
        command("patch", "-s", "-p0", "-i", ROOT / "Native" / patch, cwd=runtime)
    for pattern in ["*.txt", "*.h", "*.m", "*.json", "*.xcprivacy"]:
        for file in (src / "App").glob(pattern):
            shutil.copy2(file, runtime)
    for name in ["Route", "Controls"]:
        shutil.copytree(src / name, out / name)
        for file in (src / name).glob("*.swift"):
            adapt(file, out / name / file.name)
    shutil.copy2(DIVE / "NOTICE", runtime / "MobileDive-NOTICE.txt")
    shutil.copy2(DIVE / "LICENSE", runtime / "MobileDive-LICENSE.txt")
    shutil.copy2(src / "Flight.entitlements", out)
    shutil.copy2(ROOT / "Native/project.yml", out)
    target = "aarch64-apple-ios-sim" if simulator else "aarch64-apple-ios"
    if simulator:
        command("cargo", "build", "--locked", "--release", "--target", target,
                cwd=FLIGHT / "engine/RoamRun/RoamRunDevice",
                IPHONEOS_DEPLOYMENT_TARGET="27.0", CARGO_TARGET_DIR=str(FLIGHT / "runtime"))
    shutil.copy2(FLIGHT / "runtime" / target / "release/libroamrun_device.a", out)
    command("xcodegen", "generate", cwd=out)
    return out


def prepare(simulator=False):
    native_tools.configure(simulator)
    BUILD.mkdir(exist_ok=True)
    download()
    command("zsh", "Tools/PrepareWebRTC.command")
    sdk = DIVE / "build/sdk.zip"
    sdk.parent.mkdir(exist_ok=True)
    if not sdk.exists():
        sdk.symlink_to(BUILD / "rtc/WebRTC-M159.xcframework.zip")
    command("bash", "Tools/prepare.sh", cwd=DIVE, FLIGHT_FETCH_LOCKED="1")
    return stage(simulator)


if __name__ == "__main__":
    print(prepare("--simulator" in sys.argv))
