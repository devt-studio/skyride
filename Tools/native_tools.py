"""Keep missing Apple Silicon build tools inside this checkout, off the user's PATH."""
import hashlib
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

TOOLS = Path(__file__).resolve().parents[1] / ".build/native-tools"


def fetch(url, name, digest):
    dest = TOOLS / name
    if not dest.exists():
        subprocess.run(["curl", "-fsSL", "--proto", "=https", "--retry", "2", url, "-o", dest], check=True)
    if hashlib.sha256(dest.read_bytes()).hexdigest() != digest:
        dest.unlink()
        sys.exit(f"{name} 검증에 실패했어요.")
    return dest


def prepend(directory):
    os.environ["PATH"] = str(directory) + os.pathsep + os.environ["PATH"]


def configure(simulator):
    TOOLS.mkdir(parents=True, exist_ok=True)
    if not shutil.which("xcodegen"):
        binary = TOOLS / "xcodegen/bin"
        if not (binary / "xcodegen").is_file():
            archive = fetch("https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip",
                            "xcodegen.zip", "85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b")
            subprocess.run(["ditto", "-x", "-k", archive, TOOLS], check=True)
        prepend(binary)
    target = "aarch64-apple-ios"
    if platform.machine() != "arm64":
        if not shutil.which("cargo"):
            sys.exit("Intel Mac에서는 Rust 1.95.0과 aarch64-apple-ios 타깃을 준비하세요.")
        return
    cargo = TOOLS / "cargo"
    os.environ.update(CARGO_HOME=str(cargo), RUSTUP_HOME=str(TOOLS / "rustup"),
                      RUSTUP_INIT_SKIP_PATH_CHECK="yes")
    if not (cargo / "bin/rustup").exists():
        installer = fetch("https://static.rust-lang.org/rustup/archive/1.29.4/aarch64-apple-darwin/rustup-init",
                          "rustup-init", "217d1f3386b158fa54c14e234bf59b060abfb955d511e2603e94ace0467796f8")
        installer.chmod(0o700)
        subprocess.run([installer, "-y", "--no-modify-path", "--profile", "minimal",
                        "--default-toolchain", "1.95.0", "--target", target], check=True)
    prepend(cargo / "bin")
    if simulator:
        subprocess.run(["rustup", "target", "add", target + "-sim", "--toolchain", "1.95.0"], check=True)
