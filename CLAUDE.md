# Pocket Rocket (repo: pocket-rocket)

Native Swift menu-bar/panel app that controls the DJI Pocket 4 (pan/tilt/zoom, live preview, "still on" alarm), the Elgato Prompter/Studio rows, and a device plug/unplug watcher.

- **Source:** `PocketRocket.swift` (app, copied to `main.swift` at build), `DeviceWatch.swift` (IOKit/CoreGraphics watcher, writes devices.json).
- **Build:** `./build.sh` (compiles `rocketctl` from `rocketctl.c` if needed). The built app is not in git. It installs into `~/Applications`, so run it only with the app closed and only on the build machine (M2 by default).
- **rocketctl:** C CLI that talks to the camera (`get`, `zoom`, `pantilt`). `devices-map.json` maps USB devices to friendly names for the Events pane.
- **Tests:** `tests/run.sh` (app logic vs a fake rocketctl/Studio, no hardware), `tests/devices-run.sh` (DeviceWatch). The app test creates a temporary menu-bar item.
- **Check on the device:** `~/Library/Logs/PocketRocket.log`. Never run the real `rocketctl` against the camera while the live app is running.
- **Rules:** NO `rocketctl` call on the main thread (it hangs minutes on a just-woken camera); use `runAsync` (5 s timeout). Never quit Elgato Studio; don't change the Prompter. All colours live in `Theme`.
- **This repo is PUBLIC** (github.com/appydave/pocket-rocket). No private notes, screenshots of other windows, keys or ids in tracked files. `docs/planning/` stays local (gitignored). Never push the local `pre-public` branch or old branches: they hold the private history.
