"""Reuse compatible local development profiles, or let Xcode provision all targets."""
from datetime import datetime
import hashlib
from pathlib import Path
import plistlib
import re
import subprocess

TARGETS = {"APP": "", "ROUTE": ".route", "CONTROLS": ".Controls"}


def installed_profiles():
    directory = Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles"
    for path in directory.glob("*.mobileprovision"):
        decoded = subprocess.run(["security", "cms", "-D", "-i", path], capture_output=True)
        if decoded.returncode == 0:
            try:
                yield plistlib.loads(decoded.stdout)
            except (plistlib.InvalidFileException, ValueError):
                continue


def matching_profiles(bundle, team, udid, identities, profiles, now):
    """All three targets must be usable with one local signing identity."""
    groups = {}
    for profile in profiles:
        ent = profile.get("Entitlements", {})
        if (team not in profile.get("TeamIdentifier", []) or not ent.get("get-task-allow")
                or udid not in profile.get("ProvisionedDevices", [])
                or profile.get("ExpirationDate", datetime.min) <= now
                or not profile.get("UUID")):
            continue
        for target, suffix in TARGETS.items():
            if ent.get("application-identifier") != team + "." + bundle + suffix:
                continue
            if target != "CONTROLS" and "packet-tunnel-provider" not in ent.get(
                    "com.apple.developer.networking.networkextension", []):
                continue
            for certificate in profile.get("DeveloperCertificates", []):
                fingerprint = hashlib.sha1(certificate).hexdigest().upper()  # security find-identity format
                if fingerprint in identities:
                    by_target = groups.setdefault(fingerprint, {})
                    if target not in by_target or by_target[target]["ExpirationDate"] < profile["ExpirationDate"]:
                        by_target[target] = profile
    for fingerprint, entries in groups.items():
        if len(entries) == len(TARGETS):
            return ["CODE_SIGN_STYLE=Manual", f"CODE_SIGN_IDENTITY={fingerprint}",
                    *(f"SKYRIDE_{key}_PROFILE={entries[key]['UUID']}" for key in TARGETS)]
    return []


def signing_options(bundle, team, udid):
    result = subprocess.run(["security", "find-identity", "-v", "-p", "codesigning"],
                            text=True, capture_output=True)
    identities = set(re.findall(r"\b[0-9A-F]{40}\b", result.stdout))
    options = matching_profiles(bundle, team, udid, identities, installed_profiles(), datetime.utcnow())
    return options or ["-allowProvisioningUpdates", "-allowProvisioningDeviceRegistration"]
