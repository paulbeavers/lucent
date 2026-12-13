#!/usr/bin/env bash
# Keyboard backlight, on whichever machine this is.
#
#     kbd-backlight.sh up      brighter
#     kbd-backlight.sh down    dimmer
#     kbd-backlight.sh toggle  off, or back to where it was
#
# The device name is vendor-specific (smc::, tpacpi::, asus::), so it is looked
# up. A machine without one exits quietly, so the keybinds are safe everywhere.
set -uo pipefail

DEV=""
for d in /sys/class/leds/*kbd_backlight*; do
    [[ -d $d ]] || continue
    DEV="$(basename "$d")"
    break
done
[[ -n $DEV ]] || exit 0

STATE="${XDG_RUNTIME_DIR:-/tmp}/kbd-backlight.last"

case "${1:-}" in
    up)   brightnessctl --device="$DEV" set +10% >/dev/null ;;
    down) brightnessctl --device="$DEV" set 10%- >/dev/null ;;
    toggle)
        now="$(brightnessctl --device="$DEV" get 2>/dev/null || echo 0)"
        if [[ ${now:-0} -gt 0 ]]; then
            printf '%s\n' "$now" > "$STATE"
            brightnessctl --device="$DEV" set 0 >/dev/null
        else
            brightnessctl --device="$DEV" set "$(cat "$STATE" 2>/dev/null || echo 50%)" >/dev/null
        fi
        ;;
    *) echo "usage: ${0##*/} up|down|toggle" >&2; exit 2 ;;
esac

# The indicator the screen's brightness keys show. Silent without swayosd.
command -v swayosd-client >/dev/null &&
    swayosd-client --custom-progress "$(
        awk -v v="$(brightnessctl --device="$DEV" get)" \
            -v m="$(brightnessctl --device="$DEV" max)" \
            'BEGIN { printf "%.2f", (m ? v/m : 0) }'
    )" --custom-icon keyboard-brightness 2>/dev/null || true
