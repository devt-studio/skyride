# Skyride for iPhone

[한국어](../README.md) · [Build from source](DEVELOPMENT.md) · [License](../LICENSE)

Skyride 0.3 is an experimental Korean voice and text controller for iOS 17 and later. It pairs with the [iCTRL UI test runner](https://github.com/OpenMinis/iCTRL) on the same iPhone. The runner reads the current app’s UI and performs taps, typing and vertical scrolling. After setup, you can disconnect the computer.

> [!IMPORTANT]
> **Live access to Skydive is unverified.** We built the iOS app and tested local media and protocol handling with simulated inputs. Physical device pairing, ChatGPT sign-in, server acceptance and live voice control on a phone still need testing. [OpenAI documents Skydive for macOS and Windows](https://learn.chatgpt.com/docs/features/skydive). Skyride is an independent project.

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

If accepted, Live sends screen images and microphone audio to OpenAI for up to ten minutes. Hide notifications and avoid passwords, financial activity and private messages. Detection of app changes can lag. Return to Skyride or tap **실시간 공유 중지** to stop sharing. Tap **연결 종료** to disconnect and **Stop Server** in the iCTRL notification to stop the runner. A dispatched action may still finish.

Skyride keeps the local pairing in the device keychain. It does not save the ChatGPT access token for reuse after restart. Never post pairing files, authorization URLs, tokens, signing keys or unredacted logs in issues.

See [NOTICE](../NOTICE) for upstream credits and license terms.
