# Skyride for iPhone

[한국어](../README.md) · [Build from source](DEVELOPMENT.md) · [License](../LICENSE)

## Install standalone Skyride 0.5.1

Use an Apple Silicon Mac with Xcode 27.3 or later, an iPhone running iOS 27 or later, and an Apple developer team that supports Network Extensions. Pair the phone in Device Hub, enable Developer Mode, and unlock the phone. Connect over USB or use the same Wi-Fi network after pairing.

```sh
curl -fsSL https://raw.githubusercontent.com/devt-studio/skyride/main/install.sh | /bin/bash
```

Confirm the device and team with **y**. Run the same command to update. The script builds and signs the app on your Mac. The [illustrated guide](NATIVE.ko.md) shows the Korean labels for pairing, local VPN setup, touch testing and voice commands. Local voice commands run on your phone without signing in. The optional Skydive session shares your screen and microphone with OpenAI, including notifications and sign-in screens, until you stop sharing.

## Legacy iCTRL version

Skyride 0.4 is an experimental Korean voice and text controller for iOS 17 and later. It pairs with the [iCTRL UI test runner](https://github.com/OpenMinis/iCTRL) on the same iPhone. The runner reads the current app’s UI and performs taps, typing and vertical scrolling. After setup, you can disconnect the computer.

> [!IMPORTANT]
> **Live access to Skydive is unverified.** We built the iOS app and tested local media and protocol handling with simulated inputs. Physical device pairing, ChatGPT sign-in, server acceptance and live voice control on a phone still need testing. [OpenAI documents Skydive for macOS and Windows](https://learn.chatgpt.com/docs/features/skydive). Skyride is an independent project.

## Install from a Mac in one line

Open Xcode 27 or later, install the iOS components, and sign in to your Apple account in Xcode. Unlock your own test iPhone and connect it over USB. Paste this line into Terminal in a directory without an existing `skyride` folder.

```sh
git clone --depth 1 https://github.com/devt-studio/skyride.git && ./skyride/Install.command
```

1. Trust the Mac on the iPhone and [enable Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device). After restarting, press Return if the installer is waiting. The installer prompts are in Korean.
2. Check the phone and team. Choose by number if prompted. If no team appears, create an Apple Development certificate in Xcode’s **Settings → Accounts → Manage Certificates** and press Return. Never enter your Apple password in Terminal.
3. Type `y` to continue. Xcode can register the phone and app IDs and create or update development certificates and profiles. The installer mounts the Developer Disk Image (DDI), prepares and signs both apps locally, installs them and opens the runner.
4. Allow notifications and check for **This device only** on the phone. Press Return on the Mac. In Skyride, tap **이 iPhone의 iCTRL 연결** and approve only your own pairing request in the iCTRL notification. You can then disconnect the cable and [try a command](#try-a-command).

To refresh, double-click **Install.command** at the top level of the same checkout. With a free Personal Team these two apps take two of three slots. Profiles expire after seven days. After a reboot, remount the DDI using Xcode. [Apple limits](https://developer.apple.com/help/account/basics/about-your-developer-account) · [Installer details](DEVELOPMENT.md#device-installer)

The Mac path skips SideStore, forking and manual IPA downloads. Signing with a real team and installation on a physical device still need verification.

For an update, run `git -C skyride pull --ff-only && ./skyride/Install.command` from the same parent directory and select the same signing team.

## Can I install it from my phone?

The first [SideStore installation](https://docs.sidestore.io/docs/installation/prerequisites) needs a computer and USB. If you already have SideStore, Developer Mode and a way to mount the Developer Disk Image (DDI), you can build and install using Safari, GitHub Actions and SideStore. Use a test phone you own. The runner can see and operate other apps.

1. **Get both IPAs.** Fork [devt-studio/skyride](https://github.com/devt-studio/skyride). In your fork, review and enable Actions, then choose **Actions → Build Skyride → Run workflow** on `main`. Once it succeeds, download `Skyride-kit.zip` from **Artifacts** within a day. Tap it in Files to extract it. **Code → Download ZIP** contains source only. The upstream workflow verifies the kit and saves artifacts only on forks. A [local build](DEVELOPMENT.md) also works.
2. **Set up signing.** Follow the [SideStore installation guide](https://docs.sidestore.io/docs/installation/install) and [enable Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device). Connect LocalDevVPN and refresh SideStore itself. Use a recent SideStore version that signs nested `.xctest` bundles.
3. **Install both apps.** In SideStore, select **My Apps → +** for `iCTRLUITests-Runner.ipa` and then `Skyride.ipa`. Each requires your own development signature. SideStore and these two apps fill all three slots on a free account. Refresh before the seven-day profiles expire. [Apple account limits](https://developer.apple.com/help/account/basics/about-your-developer-account) · [iCTRL installation](https://github.com/OpenMinis/iCTRL#installation)
4. **Mount the DDI** before the first launch and again after every reboot. Let Xcode prepare the connected device on a Mac, or use a compatible, already configured on-device tool with its own pairing file. A sideloaded DDI tool may need another app slot. See [iCTRL’s instructions](https://github.com/OpenMinis/iCTRL#step-2--mount-the-ddi).
5. **Pair.** Launch iCTRLUITests-Runner, allow notifications and verify **This device only** in the ready notification. Leave remote access off. In Skyride, tap **이 iPhone의 iCTRL 연결**. Long-press the pairing notification and allow only the request you just initiated.

## Try a command

The UI and command vocabulary are in Korean. On a phone set to Korean, open the top level of Settings and return to Skyride. Enter `설정 열고 일반 눌러` in **기기 내 명령** to open Settings and tap General. Try `화면 읽기` to read the available labels. Local commands work without ChatGPT. Voice input requires on-device Korean speech recognition and the wake word `스카이라이드`. Submit forms yourself.

## Try Live

Choose a non-sensitive app, tap **ChatGPT 로그인 및 실시간 연결** and review the sharing prompt. Like [Joyride](https://github.com/fundotinc/joyride), this experimental integration uses a public OAuth client ID. Consent may show Codex. The session request declares `macos` and the HTTP user agent identifies Skyride on iOS. Cancel if you do not agree. The service can decline access.

Choose one-time login or reuse in memory for this iCTRL connection only. If accepted, Live sends screen images and microphone audio to OpenAI for up to ten minutes. Hide notifications and avoid passwords, financial activity and private messages. Detection of app changes can lag. Return to Skyride or tap **공유 중지** to stop sharing. Tap **연결 종료** to disconnect and **Stop Server** in the iCTRL notification to stop the runner. A dispatched action may still finish.

## Cursor and controls

Open **커서 미리 보기** for an offline example. Before Live, **커서 작은 창** opts in to an experimental Picture in Picture preview on supported devices. It shows the shared video in a separate window. An arrow marks the requested position, a solid ring marks the tap coordinates reported by iCTRL and a dashed ring estimates the element center. Move the window away from controls. It may appear in the screen capture. The real PiP window still needs device verification. When you return, a diagram shows up to five recent tap positions without retaining images.

Allow **알림 센터에서 음소거·중지 사용** to enable local notification controls. Long-press the Skyride notification to mute, unmute or stop. Muting disables outgoing voice while screen sharing and control continue.

Skyride keeps the local pairing in the device keychain. It does not save the ChatGPT access token for reuse after restart. Never post pairing files, authorization URLs, tokens, signing keys or unredacted logs in issues.

See [NOTICE](../NOTICE) for upstream credits and license terms.
