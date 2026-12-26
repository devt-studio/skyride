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
mkdir "$work/iOS"
ln -s "$PWD/$runtime" "$work/iOS/App"
cp -R .build/dive/Tests "$work/"
for suite in policy Screens Session; do
  bash "$work/Tests/Flight/$suite.sh"
done
