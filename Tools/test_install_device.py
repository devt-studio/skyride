"""Offline checks for the Mac installer. No Apple credentials or phones required."""
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from Tools import install_device as quick
from Distribution import install


def phone(udid, transport="wired", paired=True, developer=True, model="iPhone14,6"):
    return {
        "connectionProperties": {"transportType": transport, "pairingState": "paired" if paired else "unpaired"},
        "hardwareProperties": {"productType": model, "udid": udid},
        "deviceProperties": {"name": "Test", "developerModeStatus": "enabled" if developer else "disabled",
                             "osVersionNumber": "17.2", "ddiServicesAvailable": False},
    }


class InstallerTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.tmp = Path(temp.name)
        self.quiet = redirect_stdout(io.StringIO())
        self.quiet.__enter__()
        self.addCleanup(self.quiet.__exit__, None, None, None)

    def devices(self, *items):
        (self.tmp / "devices.json").write_text(json.dumps({"result": {"devices": items}}))

    @patch.object(subprocess, "run")
    def test_device_selection(self, _run):
        self.devices(phone("WIFI", "localNetwork"), phone("A"), phone("B"),
                     phone("UNPAIRED", paired=False), phone("IPAD", model="iPad14,1"),
                     phone("SIM", "sameMachine"))
        with patch("builtins.input", return_value="2"):
            self.assertEqual(install.device(self.tmp, require_ddi=False)[1], "B")
        self.devices(phone("A", developer=False))
        with self.assertRaises(install.DeviceNotReady):
            install.device(self.tmp, require_ddi=False)
        self.devices(phone("A"))
        with self.assertRaisesRegex(SystemExit, "디스크 이미지"):
            install.device(self.tmp)  # The separate, prebuilt kit still needs a mounted DDI.

    @patch.object(quick, "run")
    @patch.object(quick, "choose_team", return_value="TESTTEAM00")
    @patch.object(quick, "select_device", return_value=("Test", "A"))
    def test_cancel_before_any_changes(self, _device, _team, run):
        run.return_value.stdout = "Xcode 27.1"
        with patch("builtins.input", return_value=""), self.assertRaisesRegex(SystemExit, "취소"):
            quick.setup(self.tmp, False)
        self.assertEqual([c.args for c in run.call_args_list], [("xcodebuild", "-version")])

    @patch.object(quick, "run")
    @patch.object(quick, "choose_team", return_value="TESTTEAM00")
    @patch.object(quick, "select_device", return_value=("Test", "A"))
    def test_approved_install_and_disconnect(self, _device, _team, run):
        run.return_value.stdout = "Xcode 27.1"
        original = quick.build_kit
        with patch.object(quick, "BUILD", self.tmp), patch.object(original, "get_runner"), \
                patch.object(quick, "prepare_runner"), patch.object(quick, "sign_runner"), \
                patch.object(quick, "check_id"), patch.object(quick, "build") as build, \
                patch.object(install, "connected_phones") as connected, \
                patch.object(install, "install_and_launch") as launch, \
                patch("builtins.input", return_value="y"):
            app, host = self.tmp / "app", self.tmp / "host"
            build.return_value = (app, host, "test.app", "test.xctrunner")
            runner = self.tmp / "runner/Payload" / quick.RUNNER_DIR
            plugin = runner / quick.PLUGIN
            plugin.mkdir(parents=True)
            (plugin / "iCTRLUITests").touch()
            connected.return_value = [("Different phone", ("B", {}))]
            with self.assertRaisesRegex(SystemExit, "USB"):
                quick.setup(self.tmp, False)
            launch.assert_not_called()
            connected.return_value = [("Test", ("A", {}))]
            quick.setup(self.tmp, False)
            self.assertIn("--auto-mount-ddis", run.call_args_list[1].args)
            build.assert_called_with("A", "TESTTEAM00")
            launch.assert_called_once_with("A", [runner, app], ["test.xctrunner", "test.app"])

    @patch("builtins.input", return_value="")
    @patch.object(subprocess, "run")
    def test_launch_runner_before_skyride(self, run, _input):
        install.install_and_launch("A", ["runner", "app"], ["runner.id", "app.id"])
        commands = [c.args[0] for c in run.call_args_list]
        self.assertEqual([cmd[-1] for cmd in commands], ["runner", "app", "runner.id", "app.id"])
        self.assertTrue(all(cmd[cmd.index("--device") + 1] == "A" for cmd in commands))
