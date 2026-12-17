# Prompter guard (16 Dec 2026)

Pocket Rocket now owns the Prompter's light. The Prompter kept going black with "power on" because its brightness fell to 1% (seen 8 and 16 Dec; cause unknown). Also, when DisplayLink Manager isn't running, Elgato Studio doesn't list the Prompter and Turn on fails.

## What it does
- **Guard.** On every status poll (about every 8 s, off the main thread) while the Prompter is on: if brightness is **below 20**, set it to **100** and read it back. At most one attempt per 30 s from the poll. Turn on always checks.
- **Turn on.** If DisplayLink Manager isn't running, start it and wait up to about 10 s for Studio to list the Prompter; power on; enforce brightness; only then say the result.
- **Honest status.** Never plain "on" when dim or DisplayLink is down: "Prompter on but dim (1%): fixed to 100%." / "DisplayLink Manager isn't running: starting it." If USB sees the Prompter but Studio doesn't list it, the message names DisplayLink Manager as the likely cause (and starts it if it is down). The poll also starts DisplayLink Manager (at most once a minute) when the Prompter is plugged in and it isn't running.

## The constants
In `PocketRocket.swift`: `promptBrightness = 100` (the one target; 80 is too dim to read), `dimBelow = 20`, `guardEvery = 30` s.

## The log (to find the cause)
`~/Library/Logs/pocket-rocket/prompter-guard.log`, one line per correction:
`<time> brightness 1% -> 100% | displaylink y|n | studio mode script | boot N s ago | prompter on USB for N s | front app X | poll|turn on`
"On USB for" counts from when Pocket Rocket's device watcher saw the Prompter appear (a first scan counts as app start, so it can't exceed Pocket Rocket's own uptime).

## Verbs added
`studio.mjs`: `brightness`, `brightness-set <0-100>`; `status` JSON carries `brightness`. `prompter-controls.sh`: `prompter-brightness`, `prompter-brightness-set <n>`, `displaylink-status` (up|down), `displaylink-start`.

## Prompter section in the menu-bar menu (16 Dec 2026, urgent addition)
Live (refreshed every poll and when the menu opens), in plain words:
- DisplayLink Manager: running / NOT running
- Elgato Studio sees the Prompter: yes / no (or Studio not running / not answering)
- Brightness: N%
- Contrast: N% (0-100, same scale as brightness)
- **Start DisplayLink Manager** (only shown when it isn't running; `displaylink-start`)
- **Set brightness 100% / 75% / 50%** (`prompter-brightness-set`)
- **Set contrast 50% / 75% / 100%** (`prompter-contrast-set`). Contrast is 0-100 (16 Dec 2026: Studio's getSupportedProperties lists it as a double, and live reads were 0.5 when washed out, 44 after David fixed it in Studio).
- **Contrast guard:** while the Prompter is on, contrast under 10 is lifted to 50, at most once per guard interval, and logged like the brightness guard.
- **Open Prompter log**

New verbs: `studio.mjs contrast` / `contrast-set <number>`; `prompter-controls.sh prompter-contrast` / `prompter-contrast-set <n>`; `status` JSON carries `contrast`.

## Change log: `~/Library/Logs/PocketRocket/prompter.log`
Every poll appends one line **only when a value changed** (the first reading counts as a change): `<time> brightness N | contrast N | DisplayLink Manager running yes|no | Elgato Studio running yes|no`. Purpose: catch what drops brightness/contrast "on autopilot". A guard fix shows as two lines (the low reading, then the raise). Separate from the guard log above, which records why and what was around at the time.

## Not proven
Only stubs and a fake Studio were used. Not checked against the real Studio, real glass or a real DisplayLink Manager. Contrast's 0-100 scale was confirmed against the real Studio on 16 Dec 2026 (getSupportedProperties and live reads); the guard itself has only run against the fake Studio. The menu was built and its items exercised against stubs; it hasn't been looked at in the running app.
