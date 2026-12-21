#!/bin/zsh -f
set -eu
umask 077
cd "${0:A:h}"
if ! /usr/bin/xcrun --find devicectl >/dev/null 2>&1; then
  echo "Mac에 Xcode 27을 설치한 뒤 한 번 열고 Settings → Locations에서 Command Line Tools를 선택하세요."
  exit 1
fi
exec /usr/bin/python3 -I -u Tools/install_device.py "$@"
