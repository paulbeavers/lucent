#!/usr/bin/env bash
# bar.sh — the bar and the dock: ~/.config/lucent-shell, one Quickshell program.
#
#     bar.sh              start it (autostart.lua)
#     bar.sh --restart    stop it and start it again (SUPER+SHIFT+R, dock.sh)
#     bar.sh --theme      after a theme switch (theme.sh)
set -euo pipefail

CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
SHELL_DIR="$CFG/lucent-shell"
HIDDEN="$CFG/lucent/dock-hidden"
ICONS_STAMP="${XDG_RUNTIME_DIR:-/tmp}/lucent-shell-icons"

# Quickshell's process is qs whatever it runs, so look for the bar's layer
# surface instead of the process.
running() {
    hyprctl -j layers 2>/dev/null \
        | jq -e '[.. | objects | select(.namespace? == "lucent-bar")] | length > 0' \
        >/dev/null 2>&1
}

icon_theme() {
    local icons
    icons=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'")
    echo "${icons:-Papirus-Dark}"
}

start() {
    running && return 0
    # Qt does not read GTK's icon theme, and without one every icon is blank.
    local icons hidden=0
    icons=$(icon_theme)
    [[ -e $HIDDEN ]] && hidden=1
    printf '%s\n' "$icons" > "$ICONS_STAMP"
    # -n makes a second qs for the same config exit.
    QS_ICON_THEME="$icons" LUCENT_DOCK_HIDDEN="$hidden" \
        setsid -f qs -n -p "$SHELL_DIR" >/dev/null 2>&1
}

stop() {
    qs kill -p "$SHELL_DIR" >/dev/null 2>&1 || true
    for _ in $(seq 20); do running || break; sleep 0.1; done
}

if ! command -v qs >/dev/null; then
    echo "bar.sh: quickshell (qs) is not installed; run install.sh" >&2
    exit 1
fi

case "${1-}" in
    "")
        start ;;
    --restart)
        stop; start ;;
    --theme)
        # The shell watches the colours and the font. The icon theme is handed
        # over at start, so only a change of that needs a restart.
        if running && [[ "$(cat "$ICONS_STAMP" 2>/dev/null)" != "$(icon_theme)" ]]; then
            stop; start
        fi ;;
    *)
        echo "usage: bar.sh [--restart | --theme]" >&2
        exit 2 ;;
esac
