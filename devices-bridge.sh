#!/bin/zsh
# Bridge helper: devices.json (written by Pocket Rocket) → the desk-ports page's status/mac document.
# The page's database can only be written by a Claude Code session that has the claude-artifacts tools (db_write): there is
# no HTTP endpoint, and a headless `claude -p` does not get those tools (tested 11 Dec 2026). So the model turn is unavoidable;
# this script makes it cheap: `watch` prints ONE line per real change (use it under the Monitor tool), `doc` prints the exact
# JSON for status/mac (at, seen, speeds, ports; no raw), and the session db_writes it (merge, ifVersion from db_get).
F="$HOME/Library/Application Support/PocketRocket/devices.json"
case "$1" in
 doc) python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(json.dumps({k:d[k] for k in ("at","seen","speeds","ports")},ensure_ascii=False))' "$F";;
 watch) last=""; while true; do
   cur=$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(json.dumps({k:d[k] for k in ("seen","speeds","ports")},sort_keys=True))' "$F" 2>/dev/null)
   if [[ -n "$cur" && "$cur" != "$last" ]]; then [[ -n "$last" ]] && echo "devices changed: run devices-bridge.sh doc and db_write status/mac"; last="$cur"; fi
   sleep 2; done;;
 *) echo "usage: devices-bridge.sh doc | watch"; exit 1;;
esac
