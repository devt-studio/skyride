# Building Skyride

[한국어 설치 안내](INSTALL.ko.md) · [English setup](README.en.md) · [Project overview](../README.md)

For the iOS 27 standalone target, see [native setup](NATIVE.ko.md). Run `./Install.command --native --check` and `Tools/verify_native.sh` to build without signing and test the staged engine. The rest of this page covers the iCTRL target.

## Device installer

For direct installation follow [the Mac instructions](README.en.md#install-from-a-mac-in-one-line). From an existing checkout, run `./Install.command`. The source checkout's launcher and the IPA kit's older `Distribution/Install.command` have different signing requirements.

The [source installer](../Tools/install_device.py) selects a paired USB iPhone and derives team IDs from the public portion of local Apple Development certificates. It asks for confirmation before mounting the DDI, allowing Xcode to register the device or update provisioning, or installing apps. Avoid approving a team you do not administer.

The installer uses a stable team-specific identifier suffix and `build-for-testing` to provision the app and its UI test host. It does not run the test suite. The iCTRL release is verified against its pinned digest before the host and nested test identifiers are updated in a temporary copy. The upstream signing helper uses the UI test host’s development profile to sign this copy. Only the re-signed iCTRL runner and Skyride are installed. Reuse the same team for refreshes. The original kit retains its fixed IDs.

To exercise the actual iOS build and runner preparation without connecting a device, authorizing provisioning or signing with a team, use `./Install.command --check`. To check device selection, confirmation, cancellation and launch order with fixtures, run `python3 -m unittest Tools.test_install_device`. These checks cannot establish device-side signing or Skydive access.

## Create a kit on macOS

Use a Mac with Xcode 27, its iOS SDK and Python 3. The app targets iOS 17 and later. The project uses the Foundation Models SDK for an optional feature on supported devices.

```sh
git clone https://github.com/devt-studio/skyride.git
cd skyride
python3 Tools/build_kit.py
```

The output is `.build/Skyride-kit.zip`. The script downloads [WebRTC M159](https://github.com/stasel/WebRTC/releases/tag/159.0.0) and the separate [iCTRL 1.98.16 runner](https://github.com/OpenMinis/iCTRL/releases/tag/v1.98.16), checks pinned SHA-256 values, builds the Release app and applies local integrity signatures. It checks bundle IDs, archive integrity, absence of provisioning profiles and presence of the nested UI test bundle. It includes both IPAs, checksums, instructions and notices. No Apple account, device or signing certificate is needed for this step.

[Build Skyride](../.github/workflows/build.yml) runs the same command on a GitHub-hosted Mac when manually triggered. For the Safari and fork route see [English setup](README.en.md). The workflow has read-only access to repository contents. Do not put signing credentials or pairing files in the repository or workflow.

## Install on a test device

Both IPAs need development signing on the owner's device or Mac. See the [SideStore steps](README.en.md#can-i-install-it-from-my-phone) for a free account.

The optional Mac installer is intended for a paid development team with an Apple Development certificate and matching private key in Keychain, a registered iPhone and a valid wildcard development profile (`TEAMID.*`) covering that phone. Pair over USB, enable Developer Mode and let Xcode prepare the device. Review [install.py](../Distribution/install.py) and the [signing helper](../Distribution/ThirdParty/sign-ipa.sh). From the extracted kit directory, verify the package first.

```sh
zsh ./Install.command --check
```

To install, run `zsh ./Install.command`, check the team and device, then enter `설치`. This can update apps with matching identifiers. The installer does not register devices, issue profiles or authorize remote access. Follow the prompts on the iPhone. After a reboot, [remount the DDI](https://github.com/OpenMinis/iCTRL#step-2--mount-the-ddi).

## Work in Xcode

Run `zsh Tools/PrepareWebRTC.command` once in a fresh checkout before opening `Sonkkeut.xcodeproj`. The historical scheme and target name `Sonkkeut` and bundle ID `ai.devt.sonkkeut` are retained for compatibility. The installed app displays **Skyride**. The simulator is useful for UI work. Real interaction through iCTRL requires a prepared iPhone.

For direct Xcode deployment, select your own team for the app and any tests you intend to run. You can put `DEVELOPMENT_TEAM = YOUR_TEAM_ID` in an ignored `Local.xcconfig` alongside `Base.xcconfig`. If needed, use unique app and test bundle identifiers in your local Xcode settings. Keep the original identifiers when building the kit because the installer verifies them.

| Source | Role |
|---|---|
| `App/Device`, `App/Stardive` | Local pairing, loopback RPC, UI checks, OCR and optional on-device suggestions |
| `App/Live` | User-initiated browser login, session negotiation, WebRTC media and command handling |
| `Shared` | Korean commands, sequencing and the Xcode test channel |
| `Runner` | Separate Xcode UI tests. `ControlTests/testSession` exercises the development path. Live uses the iCTRL runner. |
| `Distribution` | Package instructions, the Mac installer and upstream notices |

## Focused checks

Run the check that covers your change from the repository root in zsh. The first command builds the offline UI and command fixtures.

```sh
mkdir -p .build
swiftc App/Stardive/*.swift Shared/Command.swift Shared/Sequence.swift App/Device/PhoneDriver.swift Tools/VerifyPhone.swift -o .build/verify-device
.build/verify-device
```

The second checks synthetic session messages, command ordering, safety holds and screen matching.

```sh
mkdir -p .build
swiftc App/Stardive/*.swift Shared/Command.swift App/Device/PhoneDriver.swift App/Live/LiveProtocol.swift App/Live/SkydiveService.swift Tools/VerifyLive.swift -o .build/verify-live
.build/verify-live
```

`Tools/VerifyLogin.swift` exercises a synthetic browser callback. For the local WebRTC and cursor checks on an Apple silicon Mac, prepare WebRTC and boot a single iPhone simulator. The following commands use generated images, two local peers and an iCTRL fixture. They do not use an account, microphone or real screen.

```sh
fw="$PWD/.build/rtc/WebRTC.xcframework/ios-x86_64_arm64-simulator"
xcrun --sdk iphonesimulator swiftc -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  -target arm64-apple-ios17.0-simulator -F "$fw" -framework WebRTC -Xlinker -rpath -Xlinker "$fw" \
  App/Stardive/*.swift Shared/Command.swift App/Device/PhoneDriver.swift App/Live/*.swift \
  Tools/VerifyMedia.swift -o .build/verify-media
xcrun simctl spawn booted "$PWD/.build/verify-media"
```

The focused simulator UI test is `SonkkeutRunner/Verification/testCursorGuideWithoutLogin`. It records the illustrated guide and first screen. None of these checks establishes access to the live Skydive service, a working PiP window on hardware or real iCTRL taps. Keep real authorization URLs, screen contents, credentials and device logs out of bug reports.

See [NOTICE](../NOTICE) for component origins, changes and license information.
