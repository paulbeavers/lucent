#!/usr/bin/env bash
# The dock. SUPER + D.
#
#     dock.sh                        show it, or hide it
#     dock.sh --mode dock|panel      a floating dock and a top bar, or one strip
#                                    along the edge holding both
#     dock.sh --position bottom|top  the edge it is on
#     dock.sh --scope all|workspace  every running app, or only those with a
#                                    window on the workspace in front of you;
#                                    pins and minimized windows show either way
#     dock.sh --autohide on|off      slide it off the edge until the pointer
#                                    reaches it, giving windows its space
#
# Each is remembered as a file in ~/.config/lucent, which lucent-config's Dock
# page reads too. The shell (bar.sh) reads them at start, so a change restarts
# it. Hiding is the exception: dock-hidden exists while the dock is hidden, and
# the running shell is told over IPC.
set -euo pipefail

CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
SCRIPTS="$CFG/hypr/scripts"
STATE="$CFG/lucent"
HIDDEN="$STATE/dock-hidden"
SHELL_DIR="$CFG/lucent-shell"
# shellcheck source=/dev/null
. "$SCRIPTS/modifier.sh"

note() { command -v notify-send >/dev/null && notify-send -a Dock -t 1500 "$@" || true; }

# Tell the shell; if it is not running, start it, and it reads dock-hidden.
shell_dock() {
    qs -p "$SHELL_DIR" ipc call dock "$1" >/dev/null 2>&1 || "$SCRIPTS/bar.sh"
}

# set_option NAME VALUE ALLOWED...
set_option() {
    local name="$1" value="$2" allowed
    shift 2
    for allowed; do
        [[ $value == "$allowed" ]] || continue
        mkdir -p "$STATE"
        printf '%s\n' "$value" > "$STATE/dock-$name"
        "$SCRIPTS/bar.sh" --restart
        return
    done
    echo "dock.sh: $name is $1 or $2" >&2
    exit 2
}

toggle() {
    if [[ -e $HIDDEN ]]; then
        rm -f "$HIDDEN"
        shell_dock show
    else
        mkdir -p "$STATE"
        : > "$HIDDEN"
        shell_dock hide
        note "Dock hidden" "$MOD + D brings it back."
    fi
}

case "${1-}" in
    --mode)     set_option mode     "${2-}" dock panel ;;
    --position) set_option position "${2-}" bottom top ;;
    --scope)    set_option scope    "${2-}" all workspace ;;
    --autohide) set_option autohide "${2-}" on off ;;
    "")         toggle ;;
    *)
        echo "usage: dock.sh [--mode dock|panel | --position bottom|top | --scope all|workspace | --autohide on|off]" >&2
        exit 2 ;;
esac
