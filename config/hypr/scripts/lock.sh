#!/usr/bin/env bash
# lock.sh — lock the screen with hyprlock, and start hyprlock again for as long
# as the session is locked without one. The lock key and hypridle's lock_cmd
# both come here. Arguments go to the first hyprlock.
#
# A hyprlock that dies leaves the session locked with nothing to unlock it, and
# losing its monitor on wake (a KVM switched away) kills it. Hyprland lets the
# next one take over: misc.allow_session_lock_restore in hyprland.lua.
set -u

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprlock.conf"
RUNTIME="${XDG_RUNTIME_DIR:-/tmp}"
# Its first line is Hyprland's PID.
INSTANCE="$RUNTIME/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}/hyprland.lock"

note() { logger -t lucent-lock "$*" 2>/dev/null || true; }

compositor_alive() {
    local pid
    read -r pid 2>/dev/null < "$INSTANCE" && kill -0 "$pid" 2>/dev/null
}

# Whether the session is locked. On waking, Hyprland can be too busy to answer;
# no answer is not "unlocked", so ask until there is one or Hyprland has gone.
session_locked() {
    while :; do
        case "$(hyprctl locked 2>/dev/null)" in
            true)  return 0 ;;
            false) return 1 ;;
        esac
        compositor_alive || return 1
        sleep 1
    done
}

# One lock.sh at a time. While another holds the file, a locked session needs
# nothing more from this one. An unlocked one means hyprlock is still starting,
# or still fading out after an unlock: wait, so that closing the lid straight
# after unlocking locks again. A missing flock (127) does not stop the lock.
exec 9>"$RUNTIME/lucent-lock.flock"
while flock -n 9; [[ $? -eq 1 ]]; do
    session_locked && exit 0
    sleep 0.2
done

# A hyprlock started by hand holds the session. A second one would be refused,
# and PAM counts that as a failed login.
if pgrep -u "$UID" -x hyprlock >/dev/null && session_locked; then
    exit 0
fi

cmd=(hyprlock)
# Under VMware Hyprland rejects clients' GPU buffers, which kills hyprlock both
# when it reads the screen and when it draws. LIBGL_ALWAYS_SOFTWARE cannot go in
# gpu.lua, where it would reach Hyprland's own renderer, and theme.sh and
# wallpaper.sh rewrite hyprlock.conf, so the copy is made on every lock.
if [[ "$(systemd-detect-virt --vm 2>/dev/null)" == vmware ]]; then
    export LIBGL_ALWAYS_SOFTWARE=1
    copy="$RUNTIME/hyprlock-vmware.conf"
    if sed 's/^general {$/general {\n    screencopy_mode = 1/' "$CONF" > "$copy"; then
        cmd+=(-c "$copy")
    fi
fi

# 9>&- or hyprlock inherits the flock and can outlive this script holding it.
"${cmd[@]}" "$@" 9>&-
status=$?

delay=1
while :; do
    # hyprlock can exit before Hyprland has handled its unlock. Asking too soon
    # would lock the screen again straight after a correct password.
    sleep 0.5
    session_locked || exit "$status"

    note "hyprlock exited with $status while locked; restarting in ${delay}s"
    sleep "$delay"
    started=$SECONDS
    # Without "$@": --grace would let a restart unlock on a mouse movement.
    "${cmd[@]}" 9>&-
    status=$?

    # Back off while there is nothing to draw on, but never give up.
    if (( SECONDS - started >= 60 )); then
        delay=1
    elif (( delay < 30 )); then
        delay=$(( delay * 2 ))
    fi
done
