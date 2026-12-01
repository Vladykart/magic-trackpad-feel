# Changelog

## 0.1.0 - 2026-12-01

First release. Tested on an Apple Magic Trackpad USB-C (0x0324) over Bluetooth and USB,
Linux 7.2, BlueZ 5.87, Hyprland 0.56 (Omarchy).

- `trackpad-feel`: user-level haptics helper
  - 2-finger scroll as a virtual detent wheel: works down to ~1 mm/s; detent spacing and
    strength blend with speed (firm and dense when slow, light and sparse when fast)
  - 3-finger window move: grab and drop ticks
  - Hyprland commit pulses gated on a real multi-finger gesture, so keyboard shortcuts
    never buzz (workspace switch verified by feel; fullscreen, window-move, floating,
    scratchpad and other-monitor pulses wired, not yet confirmed)
  - live-reload TOML config, hard safety clamps, calibration tools (`ladder`, `measure`, `capture`)
- `trackpad`: status and settings CLI for force-touchd (validate, install, undo)
- `magic-trackpad-auto`: built-in touchpad off while an Apple trackpad is connected
- force-touchd integration: libinput quirk (no doubled clicks), udev restart on connect,
  plug and unplug, systemd unit with restart backoff
- Bluetooth haptics for the USB-C trackpad via the LinuxMagicForce patch
  (F2-prefixed actuator report), proposed upstream
