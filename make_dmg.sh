#!/bin/zsh
# Build Brim and create its drag-to-Applications disk image.
set -e
cd "${0:A:h}"
if ! command -v dmgbuild >/dev/null; then
  echo "Install dmgbuild first: python3 -m pip install 'dmgbuild==1.6.5'" >&2
  exit 1
fi
./build.sh
mkdir -p build
rm -f build/Brim.dmg
dmgbuild -s tools/dmg_settings.py Brim build/Brim.dmg
echo "made $PWD/build/Brim.dmg"
