--------------------------------------------------------------------------------
--  Window, layer and workspace rules
--
--  hl.window_rule({ name, match = {...}, <effects> }). Every rule takes a name,
--  which is what a returned handle's :set_enabled(false) refers to — the old
--  syntax had no equivalent.
--
--  Match values are still regexes. Find a window's class/title with:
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

-- Picture-in-picture: float, pin above everything, park it bottom-right.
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
-- Terminals and the file manager look good slightly see-through on a dark
-- theme; keep it narrow. A light window over a dark wallpaper only turns grey,
-- so under a light theme they are opaque, as macOS's are.
local has_colors, colors = pcall(require, "colors")
local light = has_colors and colors.mode == "light"
-- A rule's opacity multiplies the one in theme.lua. Once lucent-config has set
-- that (opacity.lua exists), these step aside so every window matches the
-- sliders and 100% is solid. foot also draws its own background translucent,
-- which force_rgbx ignores.
local has_opacity, chosen = pcall(require, "opacity")
chosen = has_opacity and type(chosen) == "table"
local plain = light or chosen
hl.window_rule({ name = "opacity-foot",   match = { class = "^(foot)$" },   opacity = plain and "1.0 1.0" or "0.94 0.88" })
hl.window_rule({ name = "opacity-thunar", match = { class = "^(thunar)$" }, opacity = plain and "1.0 1.0" or "0.97 0.92" })
if chosen then
    hl.window_rule({ name = "solid-foot", match = { class = "^(foot)$" }, force_rgbx = true })
end

-- Never make video or images translucent — it ruins them. `override` sets the
-- opacity rather than multiplying theme.lua's, which would still show through.
hl.window_rule({ name = "opacity-media", match = { class = "^(mpv|imv)$" }, opacity = "1.0 override 1.0 override" })

-- Nor the settings app: it is where the opacity is set, so it has to stay
-- readable whatever the sliders say.
hl.window_rule({ name = "opacity-settings", match = { class = "^(dev\\.lucent\\.config)$" }, opacity = "1.0 override 1.0 override" })

-- ── privacy ─────────────────────────────────────────────────────────────────
-- Blank these out in screen shares rather than leaking them.
hl.window_rule({
    name  = "password-managers",
    match = { class = "^(1Password|Bitwarden|KeePassXC)$" },
    no_screen_share = true, float = true, center = true,
})

-- ── helper terminals ────────────────────────────────────────────────────────
-- For a terminal opened as a floating helper: terminal.sh --class floating-term.
hl.window_rule({
    name  = "floating-term",
    match = { class = "^(floating-term)$" },
    float = true, size = { 1100, 700 }, center = true,
})

-- The settings app. Floated and centred, but otherwise an ordinary window: the
-- border, the rounding and the shadow are the ones every other window gets, so
-- it is obvious which window has focus. The app draws no frame of its own and
-- lets the compositor round its corners.
hl.window_rule({
    name  = "lucent-config",
    match = { class = "^(dev\\.lucent\\.config)$" },
    float = true, size = { 880, 620 }, center = true,
})

-- ── layer rules ─────────────────────────────────────────────────────────────
-- Layers are the shell surfaces: the bar, the launcher, notifications.
-- The bar and panel, and the floating dock (config/lucent-shell).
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

-- The scratchpad gets a bit of breathing room.
hl.workspace_rule({ workspace = "special:magic", gaps_out = 60 })

-- ...and a terminal when it opens empty. This was the rule's on_created_empty,
-- which 0.57 deprecates in favour of this event; the workspace rule on the
-- exec puts the terminal there even if focus has moved on before it maps.
hl.on("workspace.created", function(ws)
    if ws.name == "special:magic" and ws.is_empty then
        hl.exec_cmd(p.terminal, { workspace = ws.name })
    end
end)
