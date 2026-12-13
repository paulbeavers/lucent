# shellcheck shell=bash
# Output, running commands, and writing files as root.

if [[ -t 1 ]]; then
    C_RESET=$'\033[0m'; C_BLUE=$'\033[1;34m'; C_GREEN=$'\033[1;32m'
    C_YELLOW=$'\033[1;33m'; C_RED=$'\033[1;31m'; C_DIM=$'\033[2m'
else
    C_RESET=; C_BLUE=; C_GREEN=; C_YELLOW=; C_RED=; C_DIM=
fi

step() { printf '\n%s==>%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '    %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '    %s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
die()  { printf '\n%sError:%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }
# For what run() has just done: under --dry-run it did nothing to report.
did()  { [[ $DRY_RUN -eq 1 ]] || ok "$*"; }

# Execute, or just narrate under --dry-run. It leaves its caller's line and
# command behind, because a failure in here is otherwise reported as "$@".
RUN_AT=""; RUN_CMD=""
run() {
    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] $*"
    else
        RUN_AT="${BASH_SOURCE[1]##*/}:${BASH_LINENO[0]}"; RUN_CMD="$*"
        "$@"
    fi
}

on_err() {
    # shellcheck disable=SC2016  # the literal text of run's last line
    if [[ $2 == '"$@"' && -n $RUN_CMD ]]; then
        die "failed at $RUN_AT: $RUN_CMD"
    fi
    die "failed at $1: $2"
}

# True when version $1 is $2 or newer. Both are upstream versions: an epoch or a
# packaging revision would be compared as part of them.
version_at_least() {
    [[ "$(printf '%s\n' "$2" "$1" | sort -V | head -1)" == "$2" ]]
}

# put_file <path>: make stdin the content of a root-owned file, if it is not
# already. CHANGED says whether that took anything. Not at the end of a pipe, where
# CHANGED would be lost.
CHANGED=0
put_file() {
    local tmp
    tmp="$(mktemp)"
    cat > "$tmp"
    CHANGED=0
    if ! cmp -s "$tmp" "$1"; then
        CHANGED=1
        if [[ $DRY_RUN -eq 1 ]]; then
            info "[dry-run] would write $1"
        else
            run $SUDO install -Dm644 "$tmp" "$1"
        fi
    fi
    rm -f "$tmp"
}

# back_up <file>: copy a file under ~/.config into this run's backup directory.
back_up() {
    local rel="${1#"$CONFIG_DST"/}"
    mkdir -p "$(dirname "$BACKUP_DIR/$rel")"
    cp -p "$1" "$BACKUP_DIR/$rel"
}

# Warn, rather than stop, when the machine cannot be reached directly: behind a
# web proxy the package manager still works. A TCP connection and not a ping,
# which plenty of networks filter.
require_network() {
    local host=archlinux.org
    [[ $DRY_RUN -eq 1 ]] && return 0
    [[ $DISTRO == fedora ]] && host=fedoraproject.org
    [[ $DISTRO == ubuntu ]] && host=archive.ubuntu.com
    timeout 5 bash -c "exec 3<>/dev/tcp/$host/443" 2>/dev/null && return 0
    warn "no direct connection to $host, which $1 needs"
    warn "without a proxy the next step will fail: connect first (nmtui / iwctl)"
}
