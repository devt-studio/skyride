#!/bin/zsh
set -eu
cd "${0:A:h}"
umask 077
exec /usr/bin/python3 install.py "$@"
