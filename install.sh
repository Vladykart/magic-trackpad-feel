#!/bin/bash
# magic-trackpad-feel installer.
#
#   ./install.sh                      everything: haptics helper + Force Touch daemon + touchpad switch
#   ./install.sh --helper-only        only trackpad-feel (scroll/gesture haptics); native clicks stay
#   ./install.sh --no-touchpad-auto   skip the built-in touchpad auto-switch
#   ./install.sh --dry-run            print every action, change nothing
#   ./install.sh --uninstall          remove everything this installer put in place
#
# Environment:
#   FORCE_TOUCHD_REPO  git URL of LinuxMagicForce  (default: fork with the Bluetooth USB-C patch)
#   FORCE_TOUCHD_REF   branch/tag to build          (default: bt-usbc-haptics)

set -euo pipefail
cd "$(dirname "$0")"

REPO="${FORCE_TOUCHD_REPO:-https://github.com/Vladykart/LinuxMagicForce.git}"
REF="${FORCE_TOUCHD_REF:-bt-usbc-haptics}"
BUILD_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/magic-trackpad-feel/LinuxMagicForce"
BIN_DIR="$HOME/.local/bin"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
CFG_FEEL="${XDG_CONFIG_HOME:-$HOME/.config}/trackpad-feel/config.toml"
CFG_DAEMON="${XDG_CONFIG_HOME:-$HOME/.config}/force-touchd/config.toml"
QUIRKS=/etc/libinput/local-overrides.quirks
MARK_BEGIN="# >>> magic-trackpad-feel >>>"
MARK_END="# <<< magic-trackpad-feel <<<"

DRY=0 HELPER_ONLY=0 TOUCHPAD_AUTO=1 UNINSTALL=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY=1 ;;
    --helper-only) HELPER_ONLY=1 ;;
    --no-touchpad-auto) TOUCHPAD_AUTO=0 ;;
    --uninstall) UNINSTALL=1 ;;
    -h | --help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

step() { printf '\n\e[1;36m==> %s\e[0m\n' "$*"; }
note() { printf '    %s\n' "$*"; }
warn() { printf '\e[33m    ! %s\e[0m\n' "$*"; }
die() { printf '\e[31merror: %s\e[0m\n' "$*" >&2; exit 1; }
run() { printf '    \e[2m$ %s\e[0m\n' "$*"; ((DRY)) || "$@"; }
sudo_run() { printf '    \e[2m$ sudo %s\e[0m\n' "$*"; ((DRY)) || sudo "$@"; }

# Print the shared libinput overrides file without our marked section.
quirks_without_ours() {
  [[ -f $QUIRKS ]] || return 0
  awk -v b="$MARK_BEGIN" -v e="$MARK_END" '$0==b{skip=1} !skip{print} $0==e{skip=0}' "$QUIRKS"
}

# Replace (or add) our marked section; other sections in the file are kept.
install_quirks() {
  local tmp
  tmp=$(mktemp)
  quirks_without_ours >"$tmp"
  if grep -q "clicks from force-touchd\]" "$tmp"; then
    warn "$QUIRKS already has an unmarked copy of these sections; remove it to avoid duplicates"
  fi
  { echo "$MARK_BEGIN"; cat libinput/local-overrides.quirks; echo "$MARK_END"; } >>"$tmp"
  sudo_run install -Dm644 "$tmp" "$QUIRKS"
  rm -f "$tmp"
}

remove_quirks() {
  [[ -f $QUIRKS ]] || return 0
  local tmp
  tmp=$(mktemp)
  quirks_without_ours >"$tmp"
  if [[ -s $tmp ]]; then sudo_run install -Dm644 "$tmp" "$QUIRKS"; else sudo_run rm -f "$QUIRKS"; fi
  rm -f "$tmp"
}

uninstall() {
  step "Stopping services"
  run systemctl --user disable --now trackpad-feel.service magic-trackpad-auto.service || true
  sudo_run systemctl disable --now force-touchd.service || true
  if [[ -x $BIN_DIR/magic-trackpad-auto ]]; then
    step "Turning the built-in touchpad back on (if the switch had turned it off)"
    run "$BIN_DIR/magic-trackpad-auto" --release
  fi
  step "Removing user files (your configs in ~/.config are kept)"
  run rm -f "$BIN_DIR/trackpad-feel" "$BIN_DIR/trackpad" "$BIN_DIR/magic-trackpad-auto" \
    "$UNIT_DIR/trackpad-feel.service" "$UNIT_DIR/magic-trackpad-auto.service"
  run systemctl --user daemon-reload
  step "Removing system files"
  sudo_run rm -f /usr/local/bin/force-touchd /etc/systemd/system/force-touchd.service \
    /etc/udev/rules.d/70-magic-trackpad-uaccess.rules /etc/udev/rules.d/99-force-touchd.rules
  remove_quirks
  sudo_run systemctl daemon-reload
  sudo_run udevadm control --reload
  note "Done. Reconnect the trackpad (or log out and in) so libinput drops the quirk."
}

preflight() {
  step "Checking requirements"
  command -v python3 >/dev/null || die "python3 is required"
  python3 -c 'import tomllib' 2>/dev/null || die "Python 3.11+ is required (tomllib)"
  command -v systemctl >/dev/null || die "systemd is required"
  command -v hyprctl >/dev/null || warn "hyprctl not found: gesture commit pulses need Hyprland"
  if modinfo hid_magicmouse 2>/dev/null | grep -qi "v0000004Cp00000324"; then
    note "kernel: hid-magicmouse knows the USB-C Magic Trackpad (0x0324)"
  else
    warn "kernel: hid-magicmouse does not list 0x0324 (needs Linux 6.13+ or a backport)"
  fi
  if ((!HELPER_ONLY)); then
    command -v git >/dev/null || die "git is required to build force-touchd (or use --helper-only)"
    command -v cargo >/dev/null || die "cargo (Rust) is required to build force-touchd (or use --helper-only)"
  fi
  note "ok"
}

install_helper() {
  step "Installing trackpad-feel (haptics helper, runs as you)"
  run install -Dm755 bin/trackpad-feel "$BIN_DIR/trackpad-feel"
  run install -Dm644 systemd/user/trackpad-feel.service "$UNIT_DIR/trackpad-feel.service"
  if [[ -f $CFG_FEEL ]]; then note "keeping your $CFG_FEEL"; else run install -Dm644 config/trackpad-feel.toml "$CFG_FEEL"; fi
  step "Giving your desktop session access to the trackpad (udev uaccess)"
  sudo_run install -Dm644 udev/70-magic-trackpad-uaccess.rules /etc/udev/rules.d/70-magic-trackpad-uaccess.rules
  sudo_run udevadm control --reload
  sudo_run udevadm trigger --action=change --subsystem-match=hidraw
}

install_daemon() {
  step "Building force-touchd (LinuxMagicForce) from $REPO @ $REF"
  if [[ -d $BUILD_DIR/.git ]]; then
    run git -C "$BUILD_DIR" fetch --quiet origin "$REF"
    run git -C "$BUILD_DIR" checkout --quiet FETCH_HEAD
  else
    run git clone --quiet --branch "$REF" "$REPO" "$BUILD_DIR"
  fi
  run cargo build --release --manifest-path "$BUILD_DIR/Cargo.toml"
  step "Installing force-touchd (clicks + Force Touch, runs as root)"
  if [[ -f $CFG_DAEMON ]]; then note "keeping your $CFG_DAEMON"; else run install -Dm644 config/force-touchd.toml "$CFG_DAEMON"; fi
  if ((!DRY)); then
    "$BUILD_DIR/target/release/force-touchd" --config "$CFG_DAEMON" --dry-run >/dev/null ||
      die "$CFG_DAEMON is not a valid force-touchd config"
  fi
  run install -Dm755 bin/trackpad "$BIN_DIR/trackpad"
  sudo_run install -Dm755 "$BUILD_DIR/target/release/force-touchd" /usr/local/bin/force-touchd
  sudo_run install -Dm644 "$CFG_DAEMON" /etc/force-touch-linux/config.toml
  sudo_run install -Dm644 systemd/system/force-touchd.service /etc/systemd/system/force-touchd.service
  sudo_run install -Dm644 udev/99-force-touchd.rules /etc/udev/rules.d/99-force-touchd.rules
  note "libinput quirk: the trackpad's own buttons are ignored, force-touchd sends every click"
  install_quirks
  sudo_run udevadm control --reload
  sudo_run systemctl daemon-reload
  sudo_run systemctl enable --now force-touchd.service
}

install_touchpad_auto() {
  step "Installing magic-trackpad-auto (built-in touchpad off while the Magic Trackpad is connected)"
  run install -Dm755 bin/magic-trackpad-auto "$BIN_DIR/magic-trackpad-auto"
  run install -Dm644 systemd/user/magic-trackpad-auto.service "$UNIT_DIR/magic-trackpad-auto.service"
}

start_user_services() {
  step "Starting user services"
  local units=(trackpad-feel.service)
  ((TOUCHPAD_AUTO)) && units+=(magic-trackpad-auto.service)
  run systemctl --user daemon-reload
  run systemctl --user enable --now "${units[@]}"
}

if ((UNINSTALL)); then
  uninstall
  exit 0
fi
((DRY)) && note "dry run: nothing will be changed"
preflight
install_helper
((HELPER_ONLY)) || install_daemon
((TOUCHPAD_AUTO)) && install_touchpad_auto
start_user_services
step "Done"
note "Reconnect the trackpad once (Bluetooth off/on or replug) so libinput and udev see it fresh."
((HELPER_ONLY)) || note "Status and settings:  trackpad"
note "Tune the feel:        \$EDITOR $CFG_FEEL   (live reload)"
