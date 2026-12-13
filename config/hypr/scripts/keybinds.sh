#!/usr/bin/env bash
# Keybind cheatsheet — MOD + /
#
# Reads the binds out of the running compositor, so it shows what is bound.
#
# Dump to stdout instead of opening wofi:
#     ~/.config/hypr/scripts/keybinds.sh --print
set -euo pipefail

# For the submap headings, which describe a bind rather than list it.
# shellcheck source=/dev/null
. "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/modifier.sh"

format_binds() {
    # Tab-separated, because bind arguments can contain '|'.
    hyprctl -j binds | jq -r '
        .[]
        | [ (.modmask // 0 | tostring),
            (.key // ""),
            (.dispatcher // ""),
            (.arg // ""),
            (.submap // ""),
            (.description // "") ]
        | @tsv
    ' | awk -F'\t' '
        # Hyprland modmask bits: SHIFT 1, CAPS 2, CTRL 4, ALT 8, SUPER 64.
        # Arithmetic rather than and(), which Ubuntu'\''s mawk does not have.
        {
            mask = $1 + 0
            keys = ""
            if (int(mask / 64) % 2) keys = keys "SUPER + "
            if (int(mask /  8) % 2) keys = keys "ALT + "
            if (int(mask /  4) % 2) keys = keys "CTRL + "
            if (mask % 2)           keys = keys "SHIFT + "
            keys = keys $2

            if ($6 != "")      action = $6
            else if ($4 != "") action = $3 " " $4
            else               action = $3

            if (length(action) > 66) action = substr(action, 1, 63) "..."

            printf "%s\t%s\t%s\n", $5, keys, action
        }' \
    | LC_ALL=C sort -t "$(printf '\t')" -k1,1 -k2,2 \
    | uniq \
    | awk -F'\t' -v mod="$MOD" '
        {
            if (!seen || $1 != last) {
                if (seen) print ""
                if ($1 == "")
                    print "── GLOBAL ───────────────────────────────────────────"
                else if ($1 == "passthrough")
                    print "── SUBMAP: " $1 "  (" mod "+F12 enters and leaves) ─────"
                else
                    print "── SUBMAP: " $1 "  (" mod "+R enters, Esc leaves) ─────"
                last = $1; seen = 1
            }
            printf "  %-28s  %s\n", $2, $3
        }'
}

if [[ ${1:-} == --print ]]; then
    format_binds
    exit 0
fi

format_binds | wofi --dmenu --prompt "Keybinds" --width 860 --height 660 \
                    --cache-file /dev/null --insensitive >/dev/null || true
