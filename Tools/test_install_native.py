"""No phones, signing accounts, pairing data or network needed."""
import contextlib
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from Tools import install_native as native


class NativeInstallTests(unittest.TestCase):
    def setUp(self):
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        self.tmp = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        stack.enter_context(contextlib.redirect_stdout(io.StringIO()))
        self.calls = stack.enter_context(patch.object(native, "run"))
        self.device = stack.enter_context(patch.object(native, "select_device", return_value=("QA", "fake")))
        self.team = stack.enter_context(patch.object(native, "choose_team", return_value="TESTTEAM00"))
        self.prepare = stack.enter_context(patch.object(native, "prepare", return_value=self.tmp))
        self.verify = stack.enter_context(patch.object(native, "verify"))
        self.connected = stack.enter_context(patch.object(native.install, "connected_phones"))
        self.phones = [("QA", ("fake", {"osVersionNumber": "27.2"}))]
        self.connected.return_value = self.phones

    def test_check_is_unsigned(self):
        native.install_native(self.tmp, True)
        self.device.assert_not_called()
        self.team.assert_not_called()
        self.connected.assert_not_called()
        self.calls.assert_called_once()
        self.assertIn("CODE_SIGNING_ALLOWED=NO", self.calls.call_args.args)
        self.assertEqual(self.verify.call_args.args[1], "ai.devt.skyride")

    def test_ios_17_stays_on_legacy_path(self):
        self.connected.return_value = [("QA", ("fake", {"osVersionNumber": "17.5"}))]
        with self.assertRaises(SystemExit):
            native.install_native(self.tmp, False)
        self.team.assert_not_called()
        self.calls.assert_not_called()

    @patch("builtins.input", return_value="y")
    def test_install_one_app_and_launch_same_id(self, _):
        native.install_native(self.tmp, False)
        build, sign, install, launch = [call.args for call in self.calls.call_args_list]
        app, bundle = self.verify.call_args.args
        self.assertIn("platform=iOS,id=fake", build)
        self.assertEqual(sign[-1], app)
        self.assertEqual(install[3:], ("install", "app", "--device", "fake", app))
        self.assertEqual(launch[3:], ("process", "launch", "--device", "fake", bundle))

    @patch("builtins.input", return_value="y")
    def test_unplugged_phone_is_not_replaced(self, _):
        self.connected.side_effect = [self.phones, [("Other", ("second", {}))]]
        with self.assertRaises(SystemExit):
            native.install_native(self.tmp, False)
        self.assertEqual(self.calls.call_count, 2)

    @patch("builtins.input", return_value="n")
    def test_cancel_before_provisioning(self, _):
        with self.assertRaises(SystemExit):
            native.install_native(self.tmp, False)
        self.prepare.assert_not_called()
        self.calls.assert_not_called()
