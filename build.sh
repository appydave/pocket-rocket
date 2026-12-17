#!/bin/zsh
# Rebuilds Pocket Rocket.app from source. Run with the app closed: my-app stop pocket-rocket
set -e
cd "${0:A:h}"
APP="Pocket Rocket.app/Contents"
mkdir -p "$APP/MacOS" "$APP/Resources"
[[ -x rocketctl && rocketctl -nt rocketctl.c ]] || clang -O2 rocketctl.c -framework IOKit -framework CoreFoundation -o rocketctl
# Settings saved under the app's old id (before 17 Dec 2026) carry across once.
OLD=com.appydave.pocket-control NEW=com.appydave.pocket-rocket
if ! defaults read $NEW >/dev/null 2>&1 && defaults read $OLD >/dev/null 2>&1; then defaults export $OLD - | defaults import $NEW -; fi
# DeviceWatch.swift holds no top-level code; PocketRocket.swift must be the file called main.swift.
B=$(mktemp -d); cp PocketRocket.swift "$B/main.swift"; cp DeviceWatch.swift "$B/"
swiftc -O "$B/main.swift" "$B/DeviceWatch.swift" -o "$APP/MacOS/PocketRocket"; rm -rf "$B"
cp rocketctl prompter-controls.sh studio.mjs devices-map.json "$APP/Resources/"
rm -f "$APP/Resources/pocketctl" "$APP/Resources/prompter-mode.mjs"  # Camera Hub era, replaced by studio.mjs (7 Dec 2026)
codesign --force --deep -s - "Pocket Rocket.app"
# Installed copy: this is the one Spotlight finds and my-app opens.
rm -rf "$HOME/Applications/Pocket Rocket.app"
ditto "Pocket Rocket.app" "$HOME/Applications/Pocket Rocket.app"
mdimport "$HOME/Applications/Pocket Rocket.app"
