--------------------------------------------------------------------------------
--  Window, layer and workspace rules
--
--  Match values are regexes. Find a window's class and title with:
--      hyprctl clients
--------------------------------------------------------------------------------

local p = require("programs")

-- ── float the things that should float ──────────────────────────────────────
hl.window_rule({
    name  = "float-file-dialogs",
    match = { title = "^(Open File|Save File|Save As|Open Folder|Select a File)$" },
    float = true, center = true,
})

hl.window_rule({
    name  = "float-system-tools",
    match = { class = "^(pavucontrol|blueman-manager|nm-connection-editor)$" },
    float = true, size = { 900, 600 }, center = true,
})

hl.window_rule({
    name  = "float-calculator",
    match = { class = "^(org.gnome.Calculator|galculator)$" },
    float = true, size = { 400, 550 },
})

hl.window_rule({
    name  = "float-nwg",
    match = { class = "^(nwg-look|nwg-displays)$" },
    float = true, center = true,
})

hl.window_rule({
    name  = "float-thunar-progress",
    match = { class = "^(thunar)$", title = "^(File Operation Progress)$" },
    float = true, center = true,
})

hl.window_rule({
    name  = "float-portal",
    match = { class = "^(xdg-desktop-portal-gtk)$" },
    float = true, center = true,
})

hl.window_rule({
    name  = "float-media-viewers",
    match = { class = "^(imv|mpv)$" },
    float = true, size = { 1280, 720 }, center = true,
})

hl.window_rule({
    name  = "pip",
    match = { title = "^(Picture-in-Picture)$" },
    float = true, pin = true, size = { 640, 360 }, move = "100%-660 100%-420",
})

-- ── steam ───────────────────────────────────────────────────────────────────
hl.window_rule({
    name  = "steam-dialogs",
    match = { class = "^(steam)$", title = "^(Friends List|Steam Settings)$" },
    float = true, center = true,
})

hl.window_rule({
    name  = "steam-notifications",
    match = { class = "^(steam)$", title = "^()$" },
    no_focus = true,
})

-- ── games ───────────────────────────────────────────────────────────────────
-- `immediate` allows tearing, which cuts input latency in fullscreen games.
-- It only applies where general:allow_tearing is on (it is, in theme.lua).
hl.window_rule({
    name  = "game-tearing",
    match = { class = "^(steam_app_\\d+)$" },
    immediate = true, no_anim = true, idle_inhibit = "focus",
})

hl.window_rule({
    name  = "gamescope-tearing",
    match = { class = "^(gamescope)$" },
    immediate = true, no_anim = true, idle_inhibit = "focus",
})

-- Stop the screen blanking during fullscreen video or games. The mode is the
-- condition, so this matches everything.
hl.window_rule({
    name  = "idle-inhibit-fullscreen",
    match = { class = ".*" },
    idle_inhibit = "fullscreen",
})

-- ── transparency ────────────────────────────────────────────────────────────
-- A light window over a dark wallpaper turns grey, so these are opaque under a
-- light theme.
local has_colors, colors = pcall(require, "colors")
local light = has_colors and colors.mode == "light"
-- A rule's opacity multiplies theme.lua's. Once lucent-config has set that
-- (opacity.lua exists) these step aside, so that 100% on its sliders is solid.
-- foot also draws its own background translucent, which force_rgbx ignores.
local has_opacity, chosen = pcall(require, "opacity")
chosen = has_opacity and type(chosen) == "table"
local plain = light or chosen
hl.window_rule({ name = "opacity-foot",   match = { class = "^(foot)$" },   opacity = plain and "1.0 1.0" or "0.94 0.88" })
hl.window_rule({ name = "opacity-thunar", match = { class = "^(thunar)$" }, opacity = plain and "1.0 1.0" or "0.97 0.92" })
if chosen then
    hl.window_rule({ name = "solid-foot", match = { class = "^(foot)$" }, force_rgbx = true })
end

-- `override` sets the opacity rather than multiplying theme.lua's.
hl.window_rule({ name = "opacity-media", match = { class = "^(mpv|imv)$" }, opacity = "1.0 override 1.0 override" })

-- Where the opacity is set, so it stays readable whatever the sliders say.
hl.window_rule({ name = "opacity-settings", match = { class = "^(dev\\.lucent\\.config)$" }, opacity = "1.0 override 1.0 override" })

-- ── privacy ─────────────────────────────────────────────────────────────────
-- Blank in screen shares. Each app has a different class per package and for
-- Wayland and XWayland.
hl.window_rule({
    name  = "password-managers",
    match = { class = "^(1[Pp]assword|com\\.onepassword\\.OnePassword|[Bb]itwarden"
        .. "|com\\.bitwarden\\.desktop|KeePassXC|org\\.keepassxc\\.KeePassXC)$" },
    no_screen_share = true, float = true, center = true,
})

-- ── the settings app ────────────────────────────────────────────────────────
hl.window_rule({
    name  = "lucent-config",
    match = { class = "^(dev\\.lucent\\.config)$" },
    float = true, size = { 880, 620 }, center = true,
})

-- ── layer rules ─────────────────────────────────────────────────────────────
hl.layer_rule({ name = "blur-bar",     match = { namespace = "^(lucent-bar)$" },    blur = true, ignore_alpha = 0.2 })
hl.layer_rule({ name = "blur-dock",    match = { namespace = "^(lucent-dock)$" },   blur = true, ignore_alpha = 0.2 })
hl.layer_rule({ name = "blur-wofi",    match = { namespace = "^(wofi)$" },          blur = true, ignore_alpha = 0.3 })
hl.layer_rule({ name = "blur-notifs",  match = { namespace = "^(notifications)$" }, blur = true, ignore_alpha = 0.3 })
hl.layer_rule({ name = "no-anim-pick", match = { namespace = "^(hyprpicker)$" },    no_anim = true })

-- ── workspace rules ─────────────────────────────────────────────────────────
-- Workspaces 1-5 always exist, so the bar shows a stable row of numbers.
for i = 1, 5 do
    hl.workspace_rule({ workspace = tostring(i), persistent = true })
end

hl.workspace_rule({ workspace = "special:magic", gaps_out = 60 })

-- A terminal when the scratchpad opens empty. The rule on the exec puts it there
-- even if focus has moved on before it maps.
hl.on("workspace.created", function(ws)
    if ws.name == "special:magic" and ws.is_empty then
        hl.exec_cmd(p.terminal, { workspace = ws.name })
    end
end)
