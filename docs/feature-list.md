# Pocket Rocket: feature list and test cases (17 Dec 2026)

**Purpose**: Every Pocket Rocket feature, marked **stays** (Pocket Rocket keeps it), **moves** (goes to Stagehand, the new desk app) or **retire** (dropped). Each line is a test case: action, what you should see, how to check. It is the checklist that proves Stagehand before Pocket Rocket shrinks.

**For Agents**: Written from the source at commit `75668cb` plus the device and Prompter notes. Nothing here changes Pocket Rocket. **Rule: a feature marked "moves" stays in Pocket Rocket until Stagehand has passed its test line on real hardware.** Then it is removed from Pocket Rocket in a separate commit. Rollback point (proposed, not yet created): git tag `full/pocket-rocket-2026-12-17`.

**How to read it**: "Check" says how to confirm without trusting the screen alone: the log is `~/Library/Logs/PocketRocket.log`, the Prompter change log is `~/Library/Logs/PocketRocket/prompter.log`, the guard log is `~/Library/Logs/pocket-rocket/prompter-guard.log`. "Fake" means `tests/run.sh` covers the logic with no hardware; "Real" means it needs the camera or Prompter on the build Mac.

## Where each piece lives

| Piece | What it is | Verdict |
|---|---|---|
| `PocketRocket.swift` | The panel, menu-bar item, camera control, alarm, Prompter rows | split (see lines below) |
| `rocketctl.c` / `rocketctl` | Small C tool: reads and sets the camera's zoom and pan/tilt over USB | **stays** |
| `DeviceWatch.swift` + `devices-map.json` | Watches USB devices and displays, writes `devices.json`, feeds the Events list | **moves** |
| `camera-watch.sh` + `install-watcher.sh` | Once-a-minute launchd job: camera on and app not running, so open the app | **moves** (owner decision in the Stagehand spec) |
| `studio.mjs` | Elgato Studio socket client (power, mode, brightness, contrast, script) | **moves** |
| `prompter-controls.sh` | One-word verbs for Prompter, Studio, DisplayLink Manager, Teletubby | **moves** |
| `devices-bridge.sh` | Turns `devices.json` into the desk-ports page document | **moves** |
| `build.sh` | Compiles and installs the app | **stays** (smaller after the shrink) |
| `tests/` | Fake-camera and fake-Studio tests, DeviceWatch tests | **splits with the code** |

## A. Camera control (the Pocket 4 core)

| ID | Feature | Verdict | Action | You should see | Check |
|---|---|---|---|---|---|
| A01 | Tilt up / down buttons | stays | Press ▲ then ▼ with step 3° | Camera tilts 3° and back; label shows new Tilt | Real: look at the gimbal; label `Tilt` changes; `rocketctl get` is not run while the app is open, read the label |
| A02 | Pan left / right buttons | stays | Press ◀ then ▶ | Camera pans 3° each way; label `Pan` changes | Real: gimbal moves; log has no `timed out` line |
| A03 | Step size 1° / 3° / 10° | stays | Pick 10°, press ◀ | Pan moves about 10° | Label difference is 10° (±1) |
| A04 | Hold to repeat on arrows | stays | Hold ▲ for 2 s | Tilt keeps moving until released, stops at the limit | Label stops changing at the tilt limit (about +94°) |
| A05 | Centre ● | stays | Move off centre, press ● | Pan 0°, Tilt 0°; the old spot is remembered first | Label `Pan 0° Tilt 0°`; log `position remembered (before centring)` |
| A06 | Zoom − / + and slider (1x to 4x) | stays | Press +, drag the slider to 2x | Picture zooms; label `Zoom 2.0x` | Real: preview framing; Fake: `tests/run.sh` zoom cases |
| A07 | Limits clamp | stays | Hold ▶ past the pan limit | Value stops at the limit, no error | Label stops; camera does not stall |
| A08 | Camera reads never block the screen | stays | Wake the camera and press a button at once | Panel stays responsive, the move lands when the camera answers | Log: `rocketctl … timed out after 5 s, killed` may appear; UI never freezes |
| A09 | Back to where I was | stays | Move, press Back, press Back again | First press jumps to the saved spot, second returns | Log `position restored (button)` then `position remembered (before Back)` |
| A10 | Save point written only at meaningful moments | stays | Nudge the camera several times, then press Back | Back goes to the spot saved before the last jump, not the current one | Fake: `tests/run.sh` slot cases |
| A11 | Restore position when camera turns on (menu toggle) | stays | Tick the menu item, turn the camera off and on | After about 6 s the camera moves to the saved spot | Log `camera on; restoring saved position in 6 s` then `position restored (camera turned on)` |
| A12 | Live preview (Show preview) | stays | Press Show preview | Live picture beside the controls, first frame within seconds | Log `preview first frame`; real picture visible |
| A13 | Preview side left / right | stays | Flip the side control | Preview moves to the other side, panel keeps its place | Log `preview side left` or `right` |
| A14 | Rule-of-thirds grid (#) | stays | Press # | Four thin lines over the preview; also on by default when controls are used | Grid visible; setting survives restart |
| A15 | Wake edge: panel comes forward when the camera turns on | stays | Plug in or power on the camera | Panel raises itself to the front | Log `camera turned on: raising the panel` |
| A16 | Camera state read from USB, not from the app's own buttons | stays | Turn the camera off by its own button | Status changes to off within about 5 s | Menu-bar tooltip text; log `pocket off` |
| A17 | Panel floats on every Space, stays on top | stays | Switch Spaces and open a full-screen app | Panel still visible | Visual |
| A18 | `rocketctl get / zoom N / pantilt P T` | stays | Run only with the app closed: `rocketctl get` | Three lines: zoom, pantilt, roll with cur, min, max, res, def | Exit code 0; never run while the live app is open (it can stall the camera) |

## B. "It's still on" alarm and camera time

The Pocket 4 never turns itself off and overheats when forgotten. David's 16 Dec backlog sends the on-camera timer to the new app; the alarm needs only "camera on, in use or not", which Stagehand reads. These move **last**, after the Prompter features, because a missed alarm has a real cost (a hot camera).

| ID | Feature | Verdict | Action | You should see | Check |
|---|---|---|---|---|---|
| B01 | How-long prompt on camera-on (30 min, 1 h, 90 min, 2 h; 1 h preselected) | moves | Turn the camera on | Small window with four choices, 1 hour ticked; closes itself after 2 min | Log `camera session: 1 hour by default, flashes at HH:MM` |
| B02 | Red flash at chosen time + 10 min | moves | Pick 30 min with a short test setting (`POCKET_IDLE_MINUTES`) | Panel pulses red, sound plays, system notification and phone push fire | Log `session alarm:`, `alarm sound Glass played`, `phone push sent` |
| B03 | Idle alarm (no session set) | moves | Leave the camera on and unused for the idle time | Same red flash | Log `idle alarm: on and unused for N min` |
| B04 | Long-use amber reminder (2 h) | moves | Camera on for the long time | Amber reminder, no red | Log `long-use reminder` |
| B05 | Snooze 30 min / 1 h / 2 h | moves | Press Snooze 1 h during a flash | Flash stops; status says `Snoozed until HH:MM` | Log `snooze until` |
| B06 | I've turned it off | moves | Press it during a flash | Flash stops; if camera still on, idle clock restarts | Log `stopped: "I've turned it off" pressed` |
| B07 | How long on camera… (menu) | moves | Menu-bar camera, choose it | Prompt appears again, timed from camera-on | Log `camera session: N chosen` |
| B08 | In a Zoom call or live Ecamm holds the flash | moves | Start a Zoom meeting or go live | Status `In a Zoom call, no alarm` or `Ecamm Live is live, no alarm` | Status line; Ecamm state read from its local remote-control service |
| B09 | Mute alarm sound (menu) | moves | Tick Mute during a flash | Panel still pulses, no sound | Log `alarm sound muted` |
| B10 | Phone push | moves | Trigger B02 | Phone gets one notification | Log `phone push sent`; skipped line if no topic is configured. The topic stays out of the repo and out of the logs |
| B11 | Status line under the alarm | moves | Look at the panel in each state | One plain sentence per state (off, snoozed, in use, session, countdown) | Fake: `tests/run.sh` status cases |

## C. Prompter, Elgato Studio, DisplayLink Manager, Teletubby

All of C moves to Stagehand (David, 16 Dec 2026: Pocket Rocket stays the Pocket 4 tool). The scripts are reused as they are, not rewritten.

| ID | Feature | Verdict | Action | You should see | Check |
|---|---|---|---|---|---|
| C01 | Prompter row: Turn on / Turn off | moves | Press Turn on | Glass lights; message names what is on it, never a bare "on" over a blank glass | Log `prompter on:`; the Mac lists a 1024x600 display; Real only |
| C02 | Honest status message | moves | Try each state: off, on with script, on with no script, Studio off | One plain sentence per state, coloured ok / warn / bad | Fake: `tests/run.sh` say cases |
| C03 | Elgato Studio row: Display / Script / Turn on | moves | Press Script, then Display | Studio's mode changes; row label follows | `prompter-controls.sh elgato-status` prints the mode word; Studio never quits |
| C04 | Open Elgato Studio button (shown only when a script is missing) | moves | Press it | Studio comes to the front | Studio window visible; never quits Studio |
| C05 | Brightness guard | moves | Set Studio brightness to 1% with the Prompter on | Within about 30 s it returns to 100% and one line is logged | Guard log line `brightness 1% -> 100%`; Real only (so far only fake Studio) |
| C06 | Contrast guard | moves | Set contrast under 10 | Lifted to 50 | Guard log `contrast … -> 50`; Real only |
| C07 | Brightness presets 100 / 75 / 50 (menu) | moves | Pick 75 | Studio shows 75 | `prompter-controls.sh prompter-brightness` prints 75 |
| C08 | Contrast presets 50 / 75 / 100 (menu) | moves | Pick 75 | Studio shows 75 | `prompter-controls.sh prompter-contrast` prints 75 |
| C09 | DisplayLink Manager status line in the menu | moves | Quit DisplayLink Manager | Menu says `NOT running` | `prompter-controls.sh displaylink-status` prints `down` |
| C10 | Start DisplayLink Manager (menu item, only when down) | moves | Press it | App starts, Studio lists the Prompter within about 10 s | `displaylink-status` prints `up` |
| C11 | Auto-start DisplayLink Manager (Turn on, and the poll, at most once a minute) | moves | Quit it, plug the Prompter in | It starts again by itself | Log `DisplayLink Manager is not running and the Prompter is plugged in: starting it` |
| C12 | Prompter change log | moves | Change brightness by hand | One new line in the change log | `prompter.log` gains a line only when a value changed |
| C13 | Guard log with context (boot age, USB age, front app) | moves | Trigger C05 | One line with the cause clues | `prompter-guard.log` format in `docs/prompter-guard.md` |
| C14 | Open Prompter log (menu) | moves | Press it | The change log opens | File opens |
| C15 | Teletubby row: Turn on / Turn off / Show | moves | Press Turn on | Teletubby starts, row says `Teletubby is on` | `prompter-controls.sh script-status` prints `up` |
| C16 | Teletubby refuses to stop while in use | moves | Press Turn off during a take | Refused, exit 5, message says busy | `script-off` exit code 5 |
| C17 | `studio.mjs` verbs: status, mode, display, script, chat, power, power-on, power-off, brightness, brightness-set, contrast, contrast-set | moves | Run each against the fake Studio, then the real one | One word, or one JSON line for `status`; exit 0 on an answer | `tests/studio-test.mjs` (fake); Real: compare to Studio's own panel |
| C18 | `prompter-controls.sh` verbs (all 18, listed in its usage line) | moves | Run the usage line | Lists every verb | Exit 2 with usage on an unknown verb |
| C19 | Help card (?) | split | Press ? | Card says which mode you are in and what each button does | Card text matches the live mode |

## D. Devices and events

| ID | Feature | Verdict | Action | You should see | Check |
|---|---|---|---|---|---|
| D01 | Device watcher writes `devices.json` only on a real change | moves | Unplug and replug a mapped device | File changes once per change, not per tick | `devices.json` `seen` list; `tests/devices-run.sh` |
| D02 | Friendly names from `devices-map.json` (12 rules, 5 sockets) | moves | Plug in a mapped device | Event names it by label | `--devices-scan` output |
| D03 | Events list (50 lines, newest first, Clear) | moves | Unplug a device | `<time>  <label> unplugged` at the top | Panel list; log `event:` line |
| D04 | Link speed and display text (4K, 5K, Hz, "should be 60") | moves | Run `--devices-scan` | Speeds per device; a 4K screen under 60 Hz is flagged | JSON `speeds` |
| D05 | `--devices-scan` and `--devices-calibrate` (no window) | moves | Run `PocketRocket --devices-scan` | Prints the snapshot and exits | Exit 0; valid JSON |
| D06 | `devices-bridge.sh doc / watch` | moves | Run `doc`, then `watch` and unplug a device | `doc` prints one JSON line; `watch` prints one line per change | Output |
| D07 | Camera watcher (launchd, every 60 s + at load) | moves | Quit the app with the camera on | Within a minute the app reopens (in the background) | Log `watcher: camera on and Pocket Rocket not running, opening it`; `launchctl print gui/$UID/com.appydave.pocket-rocket-watch` |

## E. App shell

| ID | Feature | Verdict | Action | You should see | Check |
|---|---|---|---|---|---|
| E01 | Menu-bar camera item with tooltip status | stays | Hover the icon | One-line status | Tooltip text |
| E02 | Show Pocket 4 panel (menu) | stays | Close the panel, choose it | Panel returns | Visual |
| E03 | Quit (button, menu, ⌘Q) | stays | Quit | App closes and nothing relaunches it. Today the watcher (D07) reopens it only if the camera is on | Log `quit (Cmd+Q)` or `(panel button)` or `(menu-bar menu)` |
| E04 | Theme (all colours in one place, soft blue, light only) | stays | Open the panel | One palette | Code review: no colour literals outside `Theme` |
| E05 | Settings carry across the old bundle id | stays | Run `build.sh` on a Mac with old settings | Settings still there | `defaults read com.appydave.pocket-rocket` |
| E06 | `build.sh` | stays | Run with the app closed | Builds, signs, installs into `~/Applications` | Exit 0; app opens |
| E07 | Start and stop through `my-app` | stays | `my-app start pocket-rocket`, then `status` | Reports up, then down after stop | `pgrep -x PocketRocket` |

## F. Not built yet (David's 16 Dec backlog; belongs to the new app or the UX pass)

| ID | Feature | Verdict | Note |
|---|---|---|---|
| F01 | Hide / Show Elgato Studio without quitting it | moves (new in Stagehand) | Check it does not stop the Prompter's output |
| F02 | Three-state edge tuck (strip, sidebar, sidebar + preview) on one key | stays (new in Pocket Rocket, Swift port) | Shares the dock-claim contract with FliChat and Stagehand |
| F03 | Preview that fits the screen it is on (16:9) | stays (new) | Backlog item 9 |
| F04 | Status text with its own space that grows | moves (new) | Backlog item 8 |
| F05 | Camera position history, ranked | stays (new, later) | Backlog item 5 |
| F06 | System volume buttons | moves (new, later) | Backlog item, 25 Nov |
| F07 | Camera on/off events readable by other tools | moves (new) | Becomes a Stagehand health event |
| F08 | Align to my face | stays (new, later) | Needs the camera frames |

## Retire

| ID | Feature | Why |
|---|---|---|
| R01 | Camera Hub route, `studio.py`, "quit Studio" | Already removed 7 and 8 Dec 2026 |
| R02 | Old `pocketctl` / `prompter-mode.mjs` cleanup lines in `build.sh` | Delete the two `rm -f` lines once no install holds the old names |
| R03 | Duplicate Prompter section inside the Pocket Rocket menu after C proves out in Stagehand | Removed in the shrink commit, not before |

## Counts

stays: 25 lines (A 18, E 7) · moves: 36 lines (B 11, C 18, D 7) · split: 1 (C19) · new-feature lines: 8 (F) · retire: 3 (R).
