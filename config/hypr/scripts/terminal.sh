#!/usr/bin/env bash
# The terminal every keybind and bar button opens.
#
#     terminal.sh [--class NAME] [-e] [COMMAND [ARGS...]]
#
# foot calls a window class --app-id, and takes the command as its remaining
# arguments, so -e is accepted and dropped.
set -u

args=()
if [[ ${1:-} == --class ]]; then
    args+=(--app-id="${2:-}")
    shift 2
fi
[[ ${1:-} == -e ]] && shift

exec foot "${args[@]}" "$@"
