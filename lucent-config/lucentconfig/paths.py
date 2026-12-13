"""Where everything lives.

Resolved once, here, so no other module has to know whether XDG_CONFIG_HOME is
set — and so the whole app can be pointed at a scratch directory in a test by
setting XDG_CONFIG_HOME before importing it.
"""

import os
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")

HYPR = CONFIG / "hypr"
# The palette theme.sh renders, which the bar and dock read too, so
# SUPER+SHIFT+T restyles this app as well. Its own directory is watched, because
# theme.sh replaces the file by rename.
COLORS_CSS = CONFIG / "lucent" / "colors.css"
# The theme's font family, which theme.sh renders beside the palette.
FONT_CSS = CONFIG / "lucent" / "font.css"

# Generated. lucent-config owns these outright and rewrites them whole; each
# one carries a header saying so.
MONITORS_LUA = HYPR / "monitors.lua"
HYPRIDLE_CONF = HYPR / "hypridle.conf"
SETTINGS_LUA = HYPR / "settings.lua"

# Which key the keybinds start with. Its own file rather than another entry in
# settings.lua, because it is not a Hyprland setting: keybinds.lua reads it and
# binds with it, and hyprland.lua requires keybinds.lua *before* settings.lua —
# so a value arriving in settings.lua would arrive after everything is bound.
KEYS_LUA = HYPR / "keys.lua"

# Window opacity. Also its own file: rules.lua has to know it was chosen before
# settings.lua loads, and the Input page rewrites settings.lua whole.
OPACITY_LUA = HYPR / "opacity.lua"

# The app's own record of choices, and only of those that cannot be read back
# from the system — today just "show this at login", a preference about the app
# itself that no other file has an opinion on. Not a cache of the other
# settings: every page reads those back from where they live. See state.py.
STATE = CONFIG / "lucent" / "settings.json"
# Where it lived until 2026-10-17, when the app was starch-config. Still read
# when the new file does not exist yet, so someone who had turned the welcome
# page off does not get it back; removed the first time the new one is written.
OLD_STATE = CONFIG / "starch" / "settings.json"

SCRIPTS = HYPR / "scripts"
THEME_SH = SCRIPTS / "theme.sh"
WALLPAPER_SH = SCRIPTS / "wallpaper.sh"

# The dock. Plain marker files rather than entries in settings.json: dock.sh
# and the shell (lucent-shell's Settings.qml) read them, and they are the
# record, so the page reads them back rather than keeping a copy.
DOCK_SH = SCRIPTS / "dock.sh"
DOCK_HIDDEN = CONFIG / "lucent" / "dock-hidden"
DOCK_MODE = CONFIG / "lucent" / "dock-mode"
DOCK_POSITION = CONFIG / "lucent" / "dock-position"
DOCK_SCOPE = CONFIG / "lucent" / "dock-scope"
DOCK_AUTOHIDE = CONFIG / "lucent" / "dock-autohide"

# Which workspaces float, one name per line. floatall.lua writes it and reads
# it on every window.open; like the dock's, the file is the record and the page
# only reads it back. FLOAT_ALL is the older all-or-nothing marker, which
# floatall.lua reads as workspaces 1-10 until the first change removes it.
FLOAT_WORKSPACES = CONFIG / "lucent" / "float-workspaces"
FLOAT_ALL = CONFIG / "lucent" / "float-all"
