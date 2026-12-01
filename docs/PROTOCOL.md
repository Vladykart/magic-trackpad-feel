# Protocol notes: Magic Trackpad USB-C (0x0324)

Measured on one USB-C Magic Trackpad (Bluetooth modalias `v004Cp0324d0314`), Linux 7.2,
BlueZ 5.87, Hyprland 0.56. Findings beyond that device are marked.

## Identity

| Link | HID_ID | hidraw nodes |
|---|---|---|
| Bluetooth (classic HID, UUID 0x1124, via uhid) | `0005:0000004C:00000324` | one |
| USB | `0003:000005AC:00000324` | four. Touch input is the node whose descriptor has report ID `0x02` and not `0x53`; haptic output is the node with output report `0x53`. |

## Bluetooth report descriptor

135 bytes. It declares only:

- input report `0x02`: touches (multitouch frames as report `0x31` inside)
- input report `0x90`: battery
- feature report `0x55`: reads back as `55` + ASCII `Magic Trackpad` (the device name)

There is **no output report**, which is why haptics over Bluetooth looked impossible.

## Haptics over Bluetooth: the F2 framing

Over USB, LinuxMagicForce drives the actuator with a 14-byte output report on the
haptic node:

```
53 01 SS 78 02 CC 24 30 06 01 DD 18 48 12        (USB, after the daemon's byte shuffle)
```

Over Bluetooth the same bytes as report `0x53` do nothing. Tested at strengths 0x22, 0x60
and 0xFF, both as a plain write (interrupt channel) and as SET_REPORT through
`HIDIOCSOUTPUT` (control channel): **nothing felt**.

What does work over Bluetooth is the **F2-prefixed** 15-byte report, the framing the
Lightning Magic Trackpad 2 uses over Bluetooth (lead from
[MagicTrackpad2ForWindows](https://github.com/vitoplantamura/MagicTrackpad2ForWindows)):

```
F2 53 01 SS 78 02 CC 24 30 06 01 DD 18 48 12
```

All six test pulses were felt (strengths 0x17, 0x22 and 0x40, as a plain write and as
SET_REPORT). BlueZ forwards the undeclared report ID on the classic HID link.

| Byte (0-based, F2 form) | Meaning (empirical, from LinuxMagicForce) |
|---|---|
| 3 `SS` | main strength; usable across its range |
| 6 `CC` | sharper, louder component; keep ≤ 0x20 |
| 11 `DD` | deeper component; keep ≤ 0x40 |

The USB-C trackpad over Bluetooth needs **no host-click mode**: the normal click and its
haptic stay native. Only extra pulses (force, scroll, gestures) are host-generated.

## Touch reports

- One report about every **11 ms** (about 90 Hz) while touched (median 11.0 ms, p90 12.2 ms).
- Report `0x31`: a 4-byte header, then 9 bytes per finger. x is 13-bit signed; y is 13-bit
  signed and inverted; pressure is byte 7; the tracking id is byte 8 (low nibble); the state
  is byte 3, bits 6–7 (`0x80` = down).
- Scale: about **46 units per mm**. That comes from the hid-magicmouse geometry for this
  trackpad family (~7600 units across 160 mm); a full edge-to-edge measurement is still to do.
- Typical 2-finger scroll speeds measured: slow ~250 units/s (~5 mm/s), typical ~640
  units/s (~14 mm/s). A scroll engine that drops per-report movements under a few units
  (as a fixed epsilon does) loses slow scrolls entirely; hence the anchor-based detents.

## Hyprland events around gestures

Captured with `trackpad-feel capture`:

| Gesture | Event | Timing |
|---|---|---|
| 4-finger horizontal swipe | `workspacev2>>ID,NAME` | ~13 ms **before** the last finger lifts |
| 4-finger up / down (fullscreen) | `fullscreen>>1` / `fullscreen>>0` | 1–5 ms **after** lift |
| 3-finger window move (tiled) | none | the helper's own grab/drop ticks |

## Clicks: why the libinput quirk

In the daemon's USB-C mode the trackpad keeps reporting its own `BTN_LEFT` on its evdev node
while the daemon emits clicks through its virtual mouse. Measured on raw evdev, every click
appeared on both devices. `AttrEventCode=-BTN_LEFT;-BTN_RIGHT;-BTN_MIDDLE;` on the trackpad
makes libinput ignore the native buttons, so the daemon becomes the single source of clicks.
In a Wayland event viewer, clicks then arrive exactly once.

## Force Click timing

Across 25 deliberate firm presses, the time from the first click pressure to the force
threshold (165) was: median **292 ms**, 80th percentile 427 ms, maximum 697 ms. With
LinuxMagicForce's default 150 ms "pending left" window, only 2 of 25 replaced the left
click (the rest became left + right). This project uses **450 ms**.
