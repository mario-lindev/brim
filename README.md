# Brim

[Download Brim for macOS (.dmg)](https://brim-download.vercel.app/Brim.dmg) · [Visit the Brim website](https://brim-download.vercel.app/)

Requires macOS 14 or later on Apple silicon or Intel. Brim is ad hoc signed; on first launch, right-click the app in Applications and choose Open.

A notch utility for MacBooks. Hover the notch and it opens into an island with:

- **Home**: now playing from Music or Spotify (artwork, scrubber, controls) and your next calendar events
- **Shelf**: drag files onto the notch to park them; AirDrop, open, reveal or drag them back out
- **Clipboard**: searchable history with pins; skips passwords from password managers
- **Timer**: presets, pause, +1 min; the countdown shows beside the notch while it runs
- **Vault**: private notes in the Keychain, unlocked with your face, Touch ID or your password
- **Face unlock**: set up in Settings (Touch ID confirms it first). The camera and Apple's Vision framework
  match your face on the Mac and need a blink, so a photo does not pass. A 2D camera is easier to fool
  than real Face ID, so Touch ID and the password always work too.

Beside the notch it shows the playing track, a running timer, and charging changes.
Settings (menu bar icon or the gear) cover accent colors, hover behaviour, haptics, launch at login and each feature. Choose from eight accent colors in Appearance.

## Build

```
./build.sh              # builds and ad-hoc signs build/Brim.app
python3 -m pip install dmgbuild==1.6.5  # required for the styled installer
./make_dmg.sh           # builds build/Brim.dmg
.build/release/Brim --snapshot snapshots   # renders sample screens to PNG
build/Brim.app/Contents/MacOS/Brim --open vault --capture out.png   # capture a live tab
.build/release/Brim --selftest            # blink, match-limit and template-storage checks
```
