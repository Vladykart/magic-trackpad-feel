# magic-trackpad-feel

[![CI](https://github.com/Vladykart/magic-trackpad-feel/actions/workflows/ci.yml/badge.svg)](https://github.com/Vladykart/magic-trackpad-feel/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**Natural haptics for the Apple Magic Trackpad on Linux + Hyprland**: scroll that feels like
a detented wheel, haptic feedback for multitouch gestures, Force Touch, over **Bluetooth
and USB**.

On Linux the Magic Trackpad works as a pointer, but its haptic engine sits idle. This
project gives it a feel:

- **Scroll detents.** Two-finger scrolling clicks like a fine scroll wheel. Detents sit at
  fixed distances, so even a very slow scroll (about 1 mm/s) ticks. Slow scrolling gives
  firm, dense detents; fast flicks give light, spread-out ones. It never turns into a buzz.
- **Gesture haptics.** A 3-finger window move gets a *grab* and a *drop* tick. A workspace
  swipe, a fullscreen toggle or a window move gets a crisp *commit* pulse at the moment
  Hyprland actually does it. These only follow a real multitouch gesture, so keyboard
  shortcuts stay silent.
- **Force Touch** (with [LinuxMagicForce](https://github.com/Eriskii/LinuxMagicForce)). A
  firm press is a separate button (right-click by default) with its own pulse. That
  includes **Bluetooth haptics for the USB-C trackpad**, which this project found and
  proposed upstream.
- **Touchpad switch.** The laptop's built-in touchpad turns off while the Magic Trackpad is
  connected and comes back when it leaves.
- **`trackpad` CLI.** Shows status (connection, battery, mode) and changes settings safely:
  every config is validated before install, and `trackpad undo` reverts.

## Tested hardware

| Device | Bluetooth | USB cable |
|---|---|---|
| Magic Trackpad USB-C (2024, `0x0324`) | ✅ clicks, Force Touch, all haptics | ✅ clicks, Force Touch, all haptics |
| Magic Trackpad 2 (Lightning, `0x0265`) | force-touchd only; trackpad-feel doesn't detect it yet | same |

trackpad-feel currently matches the USB-C trackpad's IDs only. Support for the Magic
Trackpad 2 (same actuator report, different IDs) would be a small change, and pull requests
with a tested device are welcome.

Tested on Linux 7.2 with BlueZ 5.87 and Hyprland 0.56 ([Omarchy](https://omarchy.org)).
The USB-C trackpad needs Linux 6.13 or newer (or a stable kernel with the backport).

**Verified by feel:** scroll detents (Bluetooth and USB), 3-finger grab/drop, the
workspace-switch commit pulse (Bluetooth), Force Touch and its pulse (Bluetooth and USB).
**Wired but not yet confirmed in a run:** the fullscreen pulse (the event was observed),
window-move, floating, scratchpad and other-monitor pulses, and commit pulses over USB.

## How it works

```
 Magic Trackpad ── hidraw ──┬──> force-touchd (root, LinuxMagicForce)
   (BT or USB)              │      pressure -> clicks, Force Click, force pulse
                            │      emits clicks through a virtual mouse (uinput)
                            │
                            └──> trackpad-feel (you, this repo)
                                   touches -> scroll detents, grab/drop ticks
   Hyprland event socket ────────> workspace / fullscreen / move -> commit pulse
```

- **trackpad-feel** runs as your user and talks to the trackpad's hidraw node directly.
  A udev `uaccess` rule gives your session access. It reloads its config live, so tuning
  needs no restart and no root.
- **force-touchd** stays the only source of clicks. A libinput quirk tells libinput to
  ignore the trackpad's own buttons; otherwise the trackpad and the daemon would both
  emit every click (measured on evdev).
- udev restarts force-touchd the moment the trackpad connects over Bluetooth or is
  plugged in or unplugged, so the daemon follows it between the two connections.

Protocol notes, including the Bluetooth haptic discovery: [docs/PROTOCOL.md](docs/PROTOCOL.md).

## Install

```sh
git clone https://github.com/Vladykart/magic-trackpad-feel
cd magic-trackpad-feel
./install.sh --dry-run     # see every step first
./install.sh               # needs sudo for the udev rules, libinput quirk and daemon
```

| Option | What it does |
|---|---|
| `--helper-only` | Only the haptics helper. Native clicks stay; no daemon, no quirk, no Rust needed. |
| `--no-touchpad-auto` | Skip the built-in touchpad switch. |
| `--uninstall` | Remove everything the installer put in place (your configs are kept). |

You need Python 3.11+, systemd and Hyprland (for the commit pulses). The full install also
needs git and Rust (`cargo`) to build force-touchd. Until the Bluetooth patch is merged
upstream, the installer builds from the fork branch
[`Vladykart/LinuxMagicForce@bt-usbc-haptics`](https://github.com/Vladykart/LinuxMagicForce/tree/bt-usbc-haptics).
Override it with `FORCE_TOUCHD_REPO` / `FORCE_TOUCHD_REF`.

Afterwards, reconnect the trackpad once (Bluetooth off and on, or replug) so udev and
libinput see it fresh.

## Use and tune

```sh
trackpad                          # status: connection, battery, daemon mode, settings
trackpad force-button middle      # what a firm press does: right | middle | left | none
trackpad undo                     # back to the previous daemon config
$EDITOR ~/.config/trackpad-feel/config.toml   # haptic feel, applied within a second
```

The defaults were tuned by hand and rated "good" for slow scrolling, fast scrolling and
gestures. See [docs/TUNING.md](docs/TUNING.md) for every setting. The helper also includes
calibration tools:

```sh
trackpad-feel ladder      # numbered pulses, weakest first: what can you feel?
trackpad-feel measure     # touch area, report rate, your scroll speeds
trackpad-feel capture     # finger changes + Hyprland events, side by side
trackpad-feel run --debug # the engine, printing every haptic it sends
```

### Hyprland gestures

The gesture haptics expect gestures like these (Hyprland ≥ 0.55, Lua config). The set comes
from [aedyle/hypr-trackpad-gestures](https://github.com/aedyle/hypr-trackpad-gestures):

```lua
hl.gesture({ fingers = 3, direction = "swipe", action = "move" })                     -- grab/drop ticks
hl.gesture({ fingers = 3, direction = "swipe", mods = "SUPER", action = "resize" })
hl.gesture({ fingers = 4, direction = "horizontal", action = "workspace" })           -- commit pulse
```

### Omarchy

- The touchpad switch uses Omarchy's persisted touchpad toggle and its on-screen display.
  On other desktops it falls back to `hyprctl` and `notify-send` (untested so far).
- For the trackpad battery in the bar, the
  [`hl.peripheral_battery`](https://github.com/hlasensky/omarchy-peripheral-battery) plugin
  works. UPower lists the trackpad as a touchpad, so add `"other"` to its device types:
  `omarchy bar set hl.peripheral_battery deviceTypes '["mouse","keyboard","other"]' --json`

## Troubleshooting

| Symptom | Check |
|---|---|
| No physical clicks (taps still work) | force-touchd isn't running: `systemctl status force-touchd`. It restarts by itself; `sudo systemctl restart force-touchd` forces it. |
| No haptics over Bluetooth, fine over USB | The daemon was built without the Bluetooth patch. Check `trackpad` shows `mode: Bluetooth (F2 haptic framing)`. |
| trackpad-feel can't open the device | `getfacl /dev/hidrawN` must list your user with `rw`. Reconnect the trackpad after installing. |
| No commit pulses | `journalctl --user -u trackpad-feel` should say `hyprland: connected`. |
| Clicks register twice | The libinput quirk isn't active: check `/etc/libinput/local-overrides.quirks`, then reconnect the trackpad. |

## Security note

The `uaccess` rule lets programs in your desktop session read the trackpad's raw touch
data and send it haptic reports. That's what lets trackpad-feel run without root.
force-touchd runs as root because it creates a virtual mouse through `/dev/uinput`.

## Credits

- [LinuxMagicForce](https://github.com/Eriskii/LinuxMagicForce) by Eriskii: the Force Touch
  daemon this builds on (separate project; not included here).
- [MagicTrackpad2ForWindows](https://github.com/vitoplantamura/MagicTrackpad2ForWindows): the
  lead that the USB-C trackpad takes F2-framed actuator reports over Bluetooth.
- The Linux `hid-magicmouse` driver for the touch report layout, and
  [aedyle/hypr-trackpad-gestures](https://github.com/aedyle/hypr-trackpad-gestures) for the
  gesture set.

## License

[MIT](LICENSE). force-touchd / LinuxMagicForce is a separate project with its own terms.
