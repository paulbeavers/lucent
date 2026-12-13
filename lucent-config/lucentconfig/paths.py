"""Where everything lives. Set XDG_CONFIG_HOME before importing this to point
the app at a scratch directory."""

import os
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
HYPR = CONFIG / "hypr"
LUCENT = CONFIG / "lucent"

# Rendered by theme.sh, and read by the bar and the dock too.
COLORS_CSS = LUCENT / "colors.css"
FONT_CSS = LUCENT / "font.css"

# Written by this app. keys.lua and opacity.lua are apart from settings.lua
# because keybinds.lua and rules.lua need them before it loads.
MONITORS_LUA = HYPR / "monitors.lua"
HYPRIDLE_CONF = HYPR / "hypridle.conf"
SETTINGS_LUA = HYPR / "settings.lua"
KEYS_LUA = HYPR / "keys.lua"
OPACITY_LUA = HYPR / "opacity.lua"

# This app's own choices, and where starch-config, its older name, kept them.
STATE = LUCENT / "settings.json"
OLD_STATE = CONFIG / "starch" / "settings.json"

SCRIPTS = HYPR / "scripts"
THEME_SH = SCRIPTS / "theme.sh"
WALLPAPER_SH = SCRIPTS / "wallpaper.sh"
DOCK_SH = SCRIPTS / "dock.sh"

ACTIVE_THEME = HYPR / ".active-theme"
ACTIVE_WALLPAPER = HYPR / ".active-wallpaper"

# Written by dock.sh and read by the shell.
DOCK_HIDDEN = LUCENT / "dock-hidden"
DOCK_MODE = LUCENT / "dock-mode"
DOCK_POSITION = LUCENT / "dock-position"
DOCK_SCOPE = LUCENT / "dock-scope"
DOCK_AUTOHIDE = LUCENT / "dock-autohide"

# Written by floatall.lua. float-all is its older form: workspaces 1-10 float.
FLOAT_WORKSPACES = LUCENT / "float-workspaces"
FLOAT_ALL = LUCENT / "float-all"
