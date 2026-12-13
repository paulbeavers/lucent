#!/bin/sh
# What needs attention on this machine, for the system overview's Health
# section (SystemWindow.qml). Nothing here needs root.
#
#     health.sh            one line per finding, tab-separated, then "end":
#                              <bad|warn|note> <label> <detail>
#                          "stale" as well when the update count wants a
#                          refresh. Takes a fraction of a second.
#     health.sh updates    refresh the update count. Uses the network, so it is
#                          a step of its own and the result is kept.
#
# A check that cannot run on this machine prints nothing. "end" is how the
# reader tells "nothing wrong" from a script that died.
set -u
export LC_ALL=C
cache="${XDG_CACHE_HOME:-$HOME/.cache}/lucent/updates"     # <count>, dated by its mtime
now=$(date +%s)

say() { printf '%s\t%s\t%s\n' "$1" "$2" "$3"; }
have() { command -v "$1" >/dev/null 2>&1; }
# Lines on stdin as "a, b, c".
commas() { paste -sd, - | sed 's/,/, /g'; }
ago() {
    days=$(( (now - $1) / 86400 ))
    case $days in 0) echo today ;; 1) echo yesterday ;; *) echo "$days days ago" ;; esac
}

if [ "${1-}" = updates ]; then
    have checkupdates || exit 0
    # 0: updates, 2: none, anything else: it could not tell.
    list=$(timeout 90 checkupdates 2>/dev/null); rc=$?
    case $rc in
        0) n=$(printf '%s\n' "$list" | grep -c .) ;;
        2) n=0 ;;
        *) exit 1 ;;
    esac
    mkdir -p "${cache%/*}"
    echo "$n" > "$cache.$$" && mv "$cache.$$" "$cache"
    exit
fi

# ── failed services ──────────────────────────────────────────────────────────
if have systemctl; then
    failed=$({ systemctl --failed --no-legend --plain
               systemctl --user --failed --no-legend --plain; } 2>/dev/null \
             | awk '{ sub(/\.service$/, "", $1); print $1 }')
    [ -n "$failed" ] && say bad "Failed" "$(printf '%s\n' "$failed" | commas)"
fi

# ── a reboot ─────────────────────────────────────────────────────────────────
# Arch removes the running kernel's modules when it upgrades the kernel, and
# nothing that needs a new module loads until a reboot. Fedora and Ubuntu keep
# them, so this stays quiet there.
[ -d /usr/lib/modules ] && [ ! -d "/usr/lib/modules/$(uname -r)" ] \
    && say warn "Reboot" "the kernel was upgraded"

# ── killed for lack of memory, since boot ────────────────────────────────────
kills=$(awk '$1 == "oom_kill" { print $2 }' /proc/vmstat)
if [ "${kills:-0}" -gt 0 ]; then
    # The names are in the kernel's log, which not every user may read.
    names=$(journalctl -k -b -q -o cat --no-pager 2>/dev/null \
            | sed -n 's/.*[Oo]ut of memory.*Killed process [0-9]* (\(.*\)) total-vm.*/\1/p' \
            | sort -u | commas)
    say warn "Memory" "ran out, $kills killed${names:+: $names}"
fi

# ── the clock ────────────────────────────────────────────────────────────────
if have timedatectl; then
    clock=$(timedatectl show 2>/dev/null)
    case "$clock" in
        *NTPSynchronized=yes*) ;;
        *NTP=no*NTPSynchronized=no*) say warn "Clock" "time sync is off" ;;
        *NTPSynchronized=no*) say warn "Clock" "not synced yet" ;;
    esac
fi

# ── pacman: config files to merge, and updates ───────────────────────────────
if have pacdiff; then
    new=$(pacdiff -o 2>/dev/null | sed 's|.*/||' | sort -u)
    [ -n "$new" ] && say warn "Merge" "$(printf '%s\n' "$new" | commas) (pacdiff)"
fi

if have checkupdates; then
    level=note last=""
    stamp=$(sed -n 's/^\[\([^]]*\)\] \[PACMAN\] starting full system upgrade.*/\1/p' \
            /var/log/pacman.log 2>/dev/null | tail -n 1)
    if [ -n "$stamp" ] && at=$(date -d "$stamp" +%s 2>/dev/null); then
        last=", last upgrade $(ago "$at")"
        [ $((now - at)) -gt $((30 * 86400)) ] && level=warn
    fi
    # A count from before the last install, upgrade or removal is no longer
    # true: each of them writes to pacman's local database.
    count="" checked=0
    if [ -r "$cache" ] && [ -z "$(find /var/lib/pacman/local -maxdepth 0 -newer "$cache" 2>/dev/null)" ]; then
        read -r count < "$cache"
        checked=$(stat -c %Y "$cache")
    fi
    case "$count" in
        "") text="not checked" ;;
        0)  text="none waiting" ;;
        *)  text="$count waiting" ;;
    esac
    # Offline for a while: say how old the count is.
    [ -n "$count" ] && [ $((now - checked)) -gt 86400 ] && text="$text $(ago "$checked")"
    say "$level" "Updates" "$text$last"
    [ $((now - checked)) -gt 3600 ] && echo stale
fi
echo end
