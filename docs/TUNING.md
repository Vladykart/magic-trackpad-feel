# Tuning the feel

`~/.config/trackpad-feel/config.toml` reloads within a second of saving. A typo is reported
in `journalctl --user -u trackpad-feel`, and the last good config stays active.

Strength values go from `0x04` (faint) to `0x40` (the helper's cap). `sharp` is capped at
`0x20` and `deep` at `0x40`, whatever the config says, and pulses never come closer than
25 ms apart.

Start with `trackpad-feel ladder`: it plays eight numbered pulses, weakest first. The
first one you can feel is your floor. Keep `strength_fast` at or a little above it.

## `[scroll]`: the detent wheel

| Key | Default | Effect |
|---|---|---|
| `enabled` | `true` | scroll detents on/off |
| `spacing_slow_mm` | `2.5` | finger travel per detent when scrolling slowly |
| `spacing_fast_mm` | `7.0` | travel per detent when fast (larger = calmer flicks) |
| `speed_slow_mm_s` | `12.0` | at or below this speed: the full "slow" feel |
| `speed_fast_mm_s` | `90.0` | at or above this speed: the full "fast" feel |
| `strength_slow` | `0x10` | detent strength when slow |
| `strength_fast` | `0x08` | detent strength when fast |
| `sharp`, `deep` | `0x01` | character of each detent (keep low for a soft tick) |
| `max_pressure` | `60` | no detents while pressing (two-finger click) |

Between the two speeds, spacing and strength blend smoothly. Detents are counted from an
anchor point, so movement is never lost at slow speeds. Only two fingers moving the same way
count; a pinch doesn't.

## `[gesture]`

| Key | Default | Effect |
|---|---|---|
| `enabled` | `true` | gesture haptics on/off |
| `engage_mm` | `4.0` | how far 3/4 fingers must travel before it counts as a gesture |
| `grab_strength` | `0x0C` | 3-finger window move: picked up |
| `drop_strength` | `0x10` | 3-finger window move: set down |
| `commit_strength`, `commit_sharp`, `commit_deep` | `0x1A`, `0x06`, `0x06` | Hyprland switched workspace, toggled fullscreen or moved a window |
| `toggle_strength` | `0x12` | floating toggle, special workspace, window moved to another monitor |
| `gate_ms` | `400` | commit pulses only within this time after a real gesture |

## Force Click (force-touchd)

These live in `~/.config/force-touchd/config.toml` and are installed with `trackpad apply`:

| Key | Default here | Effect |
|---|---|---|
| `[input] force_button` | `"right"` | what a firm press emits |
| `[input] pending_left_ms` | `450.0` | a firm press within this window replaces the left click |
| `[haptics.force] down_byte3` | `0x22` | force-click pulse strength |
| `[drag_haptics] enabled` | `false` | the daemon's own scroll texture (trackpad-feel replaces it) |

A longer `pending_left_ms` doesn't slow normal clicks: a quick click is sent when you lift
your finger, and a drag starts as soon as the finger moves. Only pressing and holding
perfectly still waits for the window to run out.
