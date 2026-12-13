--------------------------------------------------------------------------------
--  Autostart
--
--  The start handler runs once, when the compositor has started. Calls at the
--  top level run again on every reload; only the cursor needs that.
--------------------------------------------------------------------------------

local function set_cursor()
    hl.exec_cmd('hyprctl setcursor Adwaita "${XCURSOR_SIZE:-24}"')
end

hl.on("hyprland.start", function()
    -- One shell, because the order matters. The portals need WAYLAND_DISPLAY
    -- when they start, and the polkit agent's unit can be conditional on
    -- XDG_CURRENT_DESKTOP. uwsm starts the graphical session itself; a display
    -- manager's plain "Hyprland" entry does not, and then no portal starts.
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE"
        .. " && { systemctl --user -q is-active graphical-session.target"
        .. " || systemctl --user start hyprland-session.target; }"
        .. "; systemctl --user start hyprpolkitagent")
    hl.exec_cmd("/usr/bin/gnome-keyring-daemon --start --components=secrets")

    hl.exec_cmd("~/.config/hypr/scripts/bar.sh")
    hl.exec_cmd("mako")

    hl.exec_cmd("~/.config/hypr/scripts/wallpaper.sh --restore")

    -- For any Firefox profile made since the last theme switch.
    hl.exec_cmd("~/.config/hypr/scripts/theme.sh --firefox")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("swayosd-server")

    -- Tray applets.
    hl.exec_cmd("nm-applet --indicator")
    hl.exec_cmd("blueman-applet")
    hl.exec_cmd("udiskie --tray")

    hl.exec_cmd("wl-paste --type text  --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")

    hl.exec_cmd("mkdir -p ~/Pictures/Screenshots")

    -- The call below can run before hyprctl has a socket to talk to.
    set_cursor()

    -- With --welcome the app exits at once if its "Show at login" is off.
    hl.exec_cmd("lucent-config --welcome")
end)

-- XWayland apps fall back to X11's cursor without this. A reload puts the cursor
-- back to the size Hyprland launched with, so it has to run on every one.
set_cursor()

-- Or the next login finds the session still active, with portals attached to a
-- compositor that has gone.
hl.on("hyprland.shutdown", function()
    hl.exec_cmd("systemctl --user stop hyprland-session.target")
end)
