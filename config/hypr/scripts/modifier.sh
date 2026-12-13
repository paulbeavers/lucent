#!/usr/bin/env bash
# Sourced by the scripts whose messages name a key. Sets MOD to the modifier the
# binds start with: lucent-config writes keys.lua, and without one it is SUPER.
# shellcheck disable=SC2034
MOD=SUPER
if grep -qsE 'mod[[:space:]]*=[[:space:]]*"ALT"' "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/keys.lua"; then
    MOD=ALT
fi
