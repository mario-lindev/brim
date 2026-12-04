#!/bin/zsh
# Builds Brim and packs it into build/Brim.dmg with an Applications shortcut and a short guide.
set -e
cd "${0:A:h}"
./build.sh
STAGE=build/dmg
mkdir -p $STAGE
ditto build/Brim.app $STAGE/Brim.app
ln -sfn /Applications $STAGE/Applications
cp docs/Open-Me-First.txt "$STAGE/Open Me First.txt"
hdiutil create -volname Brim -srcfolder $STAGE -ov -format UDZO -fs HFS+ build/Brim.dmg
echo "made $PWD/build/Brim.dmg"
