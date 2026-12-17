# Pocket Rocket

A small macOS panel for the DJI Osmo Pocket 4 over USB: pan, tilt, zoom, live preview, and a "you left the camera on" alarm. It also has rows for an Elgato Prompter.

- `./build.sh` builds and installs `~/Applications/Pocket Rocket.app` (close the app first).
- `./install-watcher.sh` adds a once-a-minute check that opens Pocket Rocket if the camera is on and the app isn't running.
- `tests/run.sh` runs the app logic against a fake camera.

Built for one desk, so some paths and device names are specific to it.
