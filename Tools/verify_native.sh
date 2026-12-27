#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
runtime=.build/native/Runtime
if [[ ! -d "$runtime" ]]; then ./Install.command --native --check; fi
swiftc -parse-as-library "$runtime"/{LaunchName,Channel,PilotAction,TypingLayout,FlightPolicy,ScreenScope,TapReceipt}.swift \
  Shared/Command.swift Native/Sources/LaunchRequest.swift Tools/VerifyNative.swift -o .build/verify-native
.build/verify-native

# Run the pinned integration fixtures against the exact Swift files in Skyride.
work=$(mktemp -d "$PWD/.build/native-check.XXXXXX")
trap 'rm -r "$work"' EXIT
# The microphone provider is new to macOS 27. On older build hosts the
# iOS SDK compiles it, but the Mac cannot load the provider at runtime.
if (( $(sw_vers -productVersion | cut -d. -f1) >= 27 )); then
  cat Native/Sources/LaunchVoice.swift Tools/VerifyLaunchVoice.swift > "$work/LaunchVoiceTests.swift"
  swiftc -target "$(uname -m)-apple-macos27.0" -parse-as-library "$runtime/LaunchName.swift" \
    Shared/Command.swift Native/Sources/LaunchRequest.swift "$work/LaunchVoiceTests.swift" -o "$work/voice"
  "$work/voice"
fi
mkdir "$work/iOS"
ln -s "$PWD/$runtime" "$work/iOS/App"
cp -R .build/dive/Tests "$work/"
# Local setup validates developer services. Foreground verification belongs to live calls.
patch -s -d "$work/Tests/Flight" -p0 < Tools/NativeStartup.patch
# Match PhoneSession's MainActor isolation so delayed sends and incoming events
# never race on the test session's outbox or simulated clock.
patch -s -d "$work/Tests/Flight" -p0 < Tools/NativeSession.patch
for suite in policy Screens Session Startup; do
  bash "$work/Tests/Flight/$suite.sh"
done
