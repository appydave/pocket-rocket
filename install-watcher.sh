#!/bin/zsh
# Installs (or reinstalls) the once-a-minute camera watcher. Remove: launchctl bootout gui/$UID/com.appydave.pocket-rocket-watch
set -e
cd "${0:A:h}"
L=com.appydave.pocket-rocket-watch
D="$HOME/Library/Application Support/PocketRocket"; P="$HOME/Library/LaunchAgents/$L.plist"
mkdir -p "$D"; cp camera-watch.sh "$D/"; chmod +x "$D/camera-watch.sh"
cat > "$P" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
 <key>Label</key><string>$L</string>
 <key>ProgramArguments</key><array><string>/bin/zsh</string><string>$D/camera-watch.sh</string></array>
 <key>StartInterval</key><integer>60</integer>
 <key>RunAtLoad</key><true/>
 <key>AbandonProcessGroup</key><true/>
</dict></plist>
PL
launchctl bootout "gui/$UID/$L" 2>/dev/null || true
launchctl bootstrap "gui/$UID" "$P"
echo "watcher loaded: $L"
