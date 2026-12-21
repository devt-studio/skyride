#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/rtc
cd .build/rtc
package=WebRTC-M159.xcframework.zip
if [[ ! -f "$package" ]]; then
  curl --fail --location --proto '=https' --proto-redir '=https' --max-time 240 --retry 2 "https://github.com/stasel/WebRTC/releases/download/159.0.0/$package" -o "$package.download"
  mv "$package.download" "$package"
fi
echo "34c3be7fbb40818e1f56215d58998811771692c8324d4583a1237ecc6fbaffa7  $package" | shasum -a 256 -c -
ditto -x -k "$package" .
