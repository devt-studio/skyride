#!/bin/bash
# The last line starts the installer only after the entire function has arrived.
skyride_install() {
  set -euo pipefail
  umask 077
  local repo="https://github.com/devt-studio/skyride.git"
  local dir="$HOME/Library/Caches/ai.devt.skyride/source"
  local version
  case "${1-}" in
    -h|--help) echo "Skyride · 기본 실행은 iPhone 설치, --check는 서명 없는 빌드 검사입니다."; return ;;
    ""|--check) ;;
    *) echo "지원하지 않는 옵션입니다. 설치하려면 옵션을 빼고 다시 실행하세요." >&2; return 2 ;;
  esac
  if [[ $(uname -s) != Darwin || $EUID == 0 ]]; then
    echo "Mac의 일반 사용자 계정에서 sudo 없이 실행하세요." >&2
    return 1
  fi
  if ! /usr/bin/xcrun --find devicectl >/dev/null 2>&1 ||
     ! version=$(/usr/bin/xcodebuild -version 2>/dev/null) ||
     ! [[ $version =~ Xcode[[:space:]]+([0-9]+)\.([0-9]+) ]] ||
     (( BASH_REMATCH[1] < 27 || (BASH_REMATCH[1] == 27 && BASH_REMATCH[2] < 3) )); then
    echo "Xcode 27.3 이상을 한 번 열고 Settings → Locations → Command Line Tools에서 선택하세요." >&2
    return 1
  fi
  if [[ ${1-} != --check ]]; then
    # curl | bash owns stdin. Device and team selection must read the terminal.
    if ! ( : </dev/tty ) 2>/dev/null; then
      echo "Mac의 터미널 앱에서 실행하세요. 빌드만 확인하려면 --check 옵션을 쓰세요." >&2
      return 1
    fi
    exec </dev/tty
  fi
  echo "GitHub에서 Skyride 단독 실행판을 준비합니다."
  mkdir -p "${dir%/*}"
  if [[ ! -e $dir && ! -L $dir ]]; then
    /usr/bin/git clone --quiet --single-branch --branch main --depth 1 "$repo" "$dir"
  else
    if [[ -L $dir || ! -d $dir/.git ]] ||
       [[ $(/usr/bin/git -C "$dir" remote get-url origin) != "$repo" ]] ||
       [[ $(/usr/bin/git -C "$dir" symbolic-ref --short HEAD) != main ]] ||
       [[ -n $(/usr/bin/git -C "$dir" status --porcelain) ]]; then
      echo "기존 폴더에 다른 파일이나 변경 사항이 있습니다. 폴더를 옮긴 뒤 다시 실행하세요." >&2
      echo "$dir" >&2
      return 1
    fi
    /usr/bin/git -C "$dir" fetch --quiet origin main
    /usr/bin/git -C "$dir" merge --quiet --ff-only FETCH_HEAD
    if [[ $(/usr/bin/git -C "$dir" rev-parse HEAD) != $(/usr/bin/git -C "$dir" rev-parse FETCH_HEAD) ]]; then
      echo "GitHub의 main과 설치 폴더가 다릅니다. $dir 폴더를 옮긴 뒤 다시 실행하세요." >&2
      return 1
    fi
  fi
  exec /bin/zsh -f "$dir/Install.command" --native "$@"
}

skyride_install "$@"
