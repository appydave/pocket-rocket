#!/bin/zsh
# Run every minute by launchd: Pocket 4 on the USB and Pocket Rocket not running -> open it, so its alarm is watching.
# Read-only look at the USB list; never talks to the camera.
APP="${POCKET_APP:-$HOME/Applications/Pocket Rocket.app}"
LOG="${POCKET_LOG:-$HOME/Library/Logs/PocketRocket.log}"
camera_on(){ /usr/sbin/ioreg -r -c IOUSBHostDevice -l -w0 | command grep -q '"USB Product Name" = "OsmoPocket4' }
running(){ /usr/bin/pgrep -x PocketRocket >/dev/null }
camera_on || exit 0
running && exit 0
echo "$(date -u '+%Y-%m-%d %H:%M:%S +0000') watcher: camera on and Pocket Rocket not running, opening it" >> "$LOG"
exec /usr/bin/open -g "$APP"
