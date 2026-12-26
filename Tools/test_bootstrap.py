"""Exercise the exact shell entry point against an isolated, local Git remote."""
import os
import pty
import select
import time
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(sys.platform == "darwin", "The bootstrap requires Xcode on macOS")
class BootstrapTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="skyride bootstrap ")
        self.addCleanup(temp.cleanup)
        base = Path(temp.name)
        self.remote = base / "source repository"
        self.home = base / "test home"
        self.target = self.home / "Library/Caches/ai.devt.skyride/source"
        self.remote.mkdir()
        self.home.mkdir()
        self.git("init", "-q", "-b", "main")
        self.publish("first")
        self.entry = (ROOT / "install.sh").read_text().replace(
            "https://github.com/devt-studio/skyride.git", self.remote.as_uri())

    def git(self, *args):
        subprocess.run(["/usr/bin/git", "-c", "user.name=Fixture", "-c", "user.email=test@example.org",
                        *args], check=True, cwd=self.remote, capture_output=True)

    def publish(self, version):
        (self.remote / "Install.command").write_text('print -r -- "' + version + ' $*"\n')
        self.git("add", "--", "Install.command")
        self.git("commit", "-qm", version)

    def invoke(self, *args):
        return subprocess.run(["/bin/bash", "-s", "--", *args], input=self.entry, capture_output=True,
                              env={**os.environ, "HOME": str(self.home)}, text=True, timeout=35)

    def test_first_install_update_and_no_overwrite(self):
        first = self.invoke("--check")
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertIn("first --native --check", first.stdout)
        self.publish("second")
        update = self.invoke("--check")
        self.assertEqual(update.returncode, 0, update.stderr)
        self.assertIn("second --native --check", update.stdout)
        local = self.target / "Install.command"
        local.write_text("keep my changes")
        self.assertNotEqual(self.invoke("--check").returncode, 0)
        self.assertEqual(local.read_text(), "keep my changes")

    def test_existing_unrelated_directory_is_preserved(self):
        self.target.mkdir(parents=True)
        sentinel = self.target / "local.txt"
        sentinel.write_text("not a checkout")
        self.assertNotEqual(self.invoke("--check").returncode, 0)
        self.assertEqual(sentinel.read_text(), "not a checkout")

    def test_help_and_bad_argument_do_not_clone(self):
        self.assertEqual(self.invoke("--help").returncode, 0)
        self.assertNotEqual(self.invoke("--unsupported").returncode, 0)
        self.assertFalse(self.target.exists())

    def test_piped_installer_reads_confirmation_from_tty(self):
        (self.remote / "Install.command").write_text(
            'print -r -- "choose-device $*"\nread -r answer\nprint -r -- "selected=$answer"\n')
        self.git("commit", "-qm", "interactive", "--", "Install.command")
        source = self.home / "bootstrap.sh"
        source.write_text(self.entry)
        pid, fd = pty.fork()
        if not pid:
            os.environ["HOME"] = str(self.home)
            os.execl("/bin/bash", "bash", "-c", 'cat "$1" | /bin/bash', "bash", str(source))
        reply = b""
        try:
            limit = time.monotonic() + 25
            while time.monotonic() < limit and b"selected=fixture" not in reply:
                if select.select([fd], [], [], 1)[0]:
                    chunk = os.read(fd, 1024)
                    if not chunk:
                        break
                    reply += chunk
                    if b"choose-device --native" in reply and b"fixture" not in reply:
                        os.write(fd, b"fixture\n")
        finally:
            os.close(fd)
            os.waitpid(pid, 0)
        self.assertIn(b"selected=fixture", reply)
