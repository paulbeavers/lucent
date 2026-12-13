#!/usr/bin/env bash
# Layout toggle — MOD + T. Flips general:layout between dwindle and scrolling.
#
# Runtime only: theme.lua decides the layout a fresh session starts in.
# `hyprctl keyword` does not work with a Lua config, so this uses `eval`.
set -euo pipefail

note() { command -v notify-send >/dev/null && notify-send -a Layout -t 1500 "$@" || true; }

# shellcheck source=/dev/null
. "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/modifier.sh"

current() { hyprctl getoption general:layout -j | jq -r '.str'; }

if [[ "$(current)" == scrolling ]]; then next=dwindle; else next=scrolling; fi

hyprctl eval "hl.config({ general = { layout = \"$next\" } })" >/dev/null

case "$next" in
    scrolling) note "Scrolling" "Windows on an endless tape. $MOD + - / = resizes a column." ;;
    dwindle)   note "Dwindle"   "Back to binary-split tiling." ;;
esac
