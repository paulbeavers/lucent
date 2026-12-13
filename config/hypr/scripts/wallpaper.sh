#!/usr/bin/env bash
# Wallpaper picker — SUPER + W. Offers ~/Pictures/wallpapers and the ones
# Hyprland ships in /usr/share/hypr, where the distribution has them.
#
#     wallpaper.sh              open the picker
#     wallpaper.sh --set <path> apply one image directly
#     wallpaper.sh --random     set a random one, no menu
#     wallpaper.sh --restore    re-apply the recorded choice (every login)
#     wallpaper.sh --no-reload  record the choice but do not put it on screen
#
# The choice is recorded in ~/.config/hypr/.active-wallpaper and written into
# hyprlock.conf, for the lock screen. install.sh syncs hyprlock.conf, so it runs
# `--no-reload --restore` afterwards.
set -euo pipefail

CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
WALLPAPER_DIR="${WALLPAPER_DIR:-$HOME/Pictures/wallpapers}"
SYSTEM_DIR="${SYSTEM_WALLPAPER_DIR:-/usr/share/hypr}"
HYPRLOCK_CONF="${HYPRLOCK_CONF:-$CFG/hypr/hyprlock.conf}"
ACTIVE_FILE="${ACTIVE_WALLPAPER_FILE:-$CFG/hypr/.active-wallpaper}"
LOG="${WALLPAPER_LOG:-${XDG_RUNTIME_DIR:-$HOME/.cache}/lucent-wallpaper.log}"
LIVE=1

note() { command -v notify-send >/dev/null && notify-send -a Wallpaper "$@" || true; }

die() {
    printf 'wallpaper.sh: %s\n' "$1" >&2
    note "Wallpaper" "$1"
    exit 1
}

FILES=()   # absolute paths
LABELS=()  # what the menu shows, one per path, unique

# The prefix on the system set keeps labels unique beside your own wall0.png.
collect() {
    local f
    FILES=(); LABELS=()

    if [[ -d $WALLPAPER_DIR ]]; then
        while IFS= read -r -d '' f; do
            FILES+=("$f"); LABELS+=("${f##*/}")
        done < <(
            find -L "$WALLPAPER_DIR" -maxdepth 1 -type f \
                \( -iname '*.png'  -o -iname '*.jpg' -o -iname '*.jpeg' \
                -o -iname '*.webp' -o -iname '*.bmp' -o -iname '*.gif' \) \
                -print0 2>/dev/null | sort -z
        )
    fi

    # Not its lockdead*.png, which Hyprland shows when the lock screen dies.
    if [[ -d $SYSTEM_DIR ]]; then
        while IFS= read -r -d '' f; do
            FILES+=("$f"); LABELS+=("Hyprland — ${f##*/}")
        done < <(
            find -L "$SYSTEM_DIR" -maxdepth 1 -type f -iname 'wall*.png' \
                -print0 2>/dev/null | sort -z
        )
    fi

    [[ ${#FILES[@]} -gt 0 ]] \
        || die "no images in $WALLPAPER_DIR or $SYSTEM_DIR"
}

# Drawn first: an image swaybg cannot show must not be what the next login uses.
apply() {
    local img="$1"
    [[ -f $img ]] || die "no such image: $img"
    if [[ $LIVE -eq 1 ]]; then draw "$img"; fi
    persist_lock "$img"
    mkdir -p "${ACTIVE_FILE%/*}"
    printf '%s\n' "$img" > "$ACTIVE_FILE"
}

# A wallpaper that does not appear leaves no other trace.
log() { printf '%s %s\n' "$(date +%T)" "$1" 2>/dev/null >> "$LOG" || true; }

# swaybg takes the image as an argument, so changing it means a new process. The
# old one goes last, so that the bare compositor never shows between them.
draw() {
    local img="$1" old new
    if ! command -v swaybg >/dev/null; then
        log "swaybg is not installed; cannot draw $img"
        die "swaybg is not installed — install it, or re-run install.sh"
    fi

    # pgrep fails when there is none, which is every login.
    mapfile -t old < <(pgrep -u "$UID" -x swaybg || true)
    swaybg --image "$img" --mode fill >/dev/null 2>&1 &
    new=$!

    # Long enough for it to have given up on an unreadable image.
    sleep 0.5
    if ! kill -0 "$new" 2>/dev/null; then
        log "swaybg exited immediately for $img"
        die "swaybg would not display $img"
    fi
    if [[ ${#old[@]} -gt 0 ]]; then kill "${old[@]}" 2>/dev/null || true; fi
    log "swaybg pid $new showing $img"
}

# The `path` in hyprlock's background block. Its config needs "#" doubled, and
# the name goes through the environment because awk -v interprets backslashes.
persist_lock() {
    local tmp
    [[ -w $HYPRLOCK_CONF ]] || return 0
    tmp="$(mktemp "${HYPRLOCK_CONF}.XXXXXX")"
    if IMG="${1//\#/##}" awk '
        /^background[[:space:]]*\{/ { inbg = 1 }
        inbg && /^[[:space:]]*path[[:space:]]*=/ {
            print "    path = " ENVIRON["IMG"]; next
        }
        inbg && /^\}/ { inbg = 0 }
        { print }
    ' "$HYPRLOCK_CONF" > "$tmp"; then
        chmod 644 "$tmp"; mv "$tmp" "$HYPRLOCK_CONF"
    else
        rm -f "$tmp"
    fi
}

# --no-reload can precede any other argument.
if [[ ${1:-} == --no-reload ]]; then LIVE=0; shift; fi

case "${1:-}" in
    --set)
        [[ -n ${2:-} ]] || die "--set needs an image path"
        apply "$2"
        ;;
    --restore)
        [[ -r $ACTIVE_FILE ]] || exit 0
        img="$(<"$ACTIVE_FILE")"
        [[ -n $img && -f $img ]] || exit 0
        apply "$img"
        ;;
    --random)
        collect
        apply "${FILES[RANDOM % ${#FILES[@]}]}"
        ;;
    "")
        collect
        current="$(cat "$ACTIVE_FILE" 2>/dev/null || true)"
        choice="$(printf '%s\n' "${LABELS[@]}" \
            | wofi --dmenu --prompt "Wallpaper${current:+ (${current##*/})}" \
                   --width 520 --height 420 --cache-file /dev/null --insensitive)" || exit 0
        [[ -n $choice ]] || exit 0
        for i in "${!LABELS[@]}"; do
            if [[ ${LABELS[i]} == "$choice" ]]; then apply "${FILES[i]}"; exit 0; fi
        done
        die "no wallpaper named $choice"
        ;;
    *)
        die "unknown option: $1 (try --set, --random or --restore)"
        ;;
esac
