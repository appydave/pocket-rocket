#!/bin/zsh
# Pocket Rocket's extra buttons: Prompter screen power, Elgato Studio (Display / Script on the glass) and Teletubby.
# The Prompter is driven through Elgato Studio 2.0's socket (studio.mjs, beside this file); Camera Hub is retired (7 Dec 2026).
# Reuses my-app and Teletubby's own CLI.
# Prints one word. Exit 5 = Teletubby refused because David is using it. "studio-off" = Elgato Studio is not running.
export PATH="$HOME/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
NODE=$(ls -d "$HOME"/.nvm/versions/node/v*/bin/node(On[1]))
STUDIO="${0:A:h}/studio.mjs"
TELETUBBY="$HOME/dev/ad/flivideo/teletubby/bin/teletubby.mjs"
export PATH="${NODE:h}:$PATH"

studio() { "$NODE" "$STUDIO" "$@"; }

case "$1" in
  prompter-status) studio power ;;
  prompter-on) studio power-on ;;
  prompter-off) studio power-off ;;
  prompter-brightness) studio brightness ;;
  prompter-brightness-set) studio brightness-set "$2" ;;
  prompter-contrast) studio contrast ;;
  prompter-contrast-set) studio contrast-set "$2" ;;
  displaylink-status)
    # DisplayLink Manager draws the Prompter's screen. Without it Studio does not list the Prompter.
    pgrep -f "DisplayLink Manager.app/Contents/MacOS" >/dev/null && echo up || echo down ;;
  displaylink-start)
    open -a "DisplayLink Manager" || { echo failed; exit 1; }
    echo up ;;
  elgato-status) studio mode ;;
  studio-status)
    # What is on the glass, read from Studio (read-only): {"running":…,"api":…,"device":…,"power":…,"mode":…,"script":…,"playing":…}
    pgrep -x "Elgato Studio" >/dev/null || { echo '{"running":false}'; exit 0; }
    out=$(studio status); [ -n "$out" ] || out='{"api":false}'
    echo "{\"running\":true,${out#\{}" ;;
  studio-open)
    # Shows Elgato Studio so David can pick a script. Never quits it.
    open -a "Elgato Studio" || { echo failed; exit 1; }
    echo on ;;
  elgato-on)
    # Opens Elgato Studio (it also runs the cameras, so Pocket Rocket never quits it). Waits until its socket answers.
    open -a "Elgato Studio" || { echo failed; exit 1; }
    for i in {1..20}; do
      m=$(studio mode); [ "$m" != off ] && { echo "$m"; exit 0; }
      sleep 1
    done
    echo failed; exit 1 ;;
  elgato-display) studio display ;;
  elgato-script) studio script ;;
  script-status)
    "$NODE" "$TELETUBBY" health >/dev/null 2>&1 && echo up || echo down ;;
  script-on)
    my-app start teletubby >/dev/null 2>&1 || { echo failed; exit 1; }
    echo up ;;
  script-off)
    if "$NODE" "$TELETUBBY" health >/dev/null 2>&1; then
      "$NODE" "$TELETUBBY" call system_status 2>/dev/null | command grep -q '"busy": \[\]' || { echo busy; exit 5; }
    fi
    my-app stop teletubby >/dev/null 2>&1 || { echo failed; exit 1; }
    echo down ;;
  *) echo "usage: prompter-controls.sh elgato-status|elgato-on|elgato-display|elgato-script|studio-status|studio-open|prompter-status|prompter-on|prompter-off|script-status|script-on|script-off|prompter-brightness|prompter-brightness-set <n>|prompter-contrast|prompter-contrast-set <n>|displaylink-status|displaylink-start"; exit 2 ;;
esac
