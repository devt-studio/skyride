"""No phones, signing accounts, pairing data or network needed."""
import contextlib
import io
import hashlib
from datetime import datetime
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from Tools import install_native as native
from Tools.native_signing import matching_profiles, TARGETS


class NativeInstallTests(unittest.TestCase):
    def setUp(self):
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        self.tmp = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        stack.enter_context(contextlib.redirect_stdout(io.StringIO()))
        stack.enter_context(patch.object(native, "signing_options", return_value=[]))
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


class ProfileTests(unittest.TestCase):
    def test_all_three_targets_must_match_the_device_identity_and_capabilities(self):
        profiles = []
        for target, suffix in TARGETS.items():
            profiles.append({
                "TeamIdentifier": ["TEST"], "ProvisionedDevices": ["phone"], "UUID": target,
                "ExpirationDate": datetime(2028, 1, 1), "DeveloperCertificates": [b"fixture"],
                "Entitlements": {"application-identifier": "TEST.ai.devt.test" + suffix,
                                 "get-task-allow": True,
                                 "com.apple.developer.networking.networkextension": ["packet-tunnel-provider"]}
            })
        fingerprint = hashlib.sha1(b"fixture").hexdigest().upper()

        def match(device="phone", now=datetime(2027, 1, 1)):
            return matching_profiles("ai.devt.test", "TEST", device, {fingerprint}, profiles, now)

        self.assertIn("SKYRIDE_APP_PROFILE=APP", match())
        self.assertFalse(match("other"))
        self.assertFalse(match(now=datetime(2028, 1, 1)))
        profiles[0]["DeveloperCertificates"] = [b"unavailable"]
        self.assertFalse(match())
        profiles[0]["DeveloperCertificates"] = [b"fixture"]
        profiles[1]["Entitlements"].pop("com.apple.developer.networking.networkextension")
        self.assertFalse(match())


class NetworkDeviceTests(unittest.TestCase):
    @patch("subprocess.run")
    def test_paired_wifi_only_for_native(self, _run):
        from Distribution import install
        from Tools.test_install_device import phone
        import json
        with tempfile.TemporaryDirectory() as folder:
            tmp = Path(folder)
            stale = phone("STALE", "localNetwork")
            stale["connectionProperties"]["tunnelState"] = "unavailable"
            devices = [phone("PHONE", "localNetwork"), phone("NO", "wifi", paired=False),
                       phone("SIM", "sameMachine"), stale, phone("PAD", "wifi", model="iPad14,1")]
            (tmp / "devices.json").write_text(json.dumps({"result": {"devices": devices}}))
            self.assertEqual(install.connected_phones(tmp), [])
            label, device = install.device(tmp, require_ddi=False, wireless=True)
            self.assertIn("Wi-Fi", label)
            self.assertEqual(device, "PHONE")

    @patch("subprocess.run")
    def test_refresh_after_reboot_must_still_use_selected_device(self, _run):
        from Distribution import install
        disabled = [("One", ("A", {"developerModeStatus": "disabled"}))]
        props = {"developerModeStatus": "enabled", "osVersionNumber": "27.4"}
        with patch.object(install, "connected_phones", side_effect=[disabled, [("Two", ("B", props))]]):
            with self.assertRaises(install.DeviceNotReady):
                install.device(None, require_ddi=False, wireless=True)
        with patch.object(install, "connected_phones", side_effect=[disabled, [("One", ("A", props))]]):
            self.assertEqual(install.device(None, require_ddi=False, wireless=True)[1], "A")
