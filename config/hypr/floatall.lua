--------------------------------------------------------------------------------
--  Floating workspaces — SUPER + SHIFT + V
--
--  Each workspace is tiled or floating, and the key switches the one in front
--  of you. On a floating one every window floats, new ones and ones moved there
--  included. A window that follows onto a tiled workspace tiles again.
--
--  Only windows this module floated go back to tiling, never the dialogs
--  rules.lua floats. They are told apart by a tag on the window, `floatall`,
--  because a list here would be lost on the first reload. For the same reason
--  new windows are caught on window.open and not with a window_rule: by then
--  the rules have run, and w.floating says whether one of them floated it.
--
--  Which workspaces float is ~/.config/lucent/float-workspaces, one name per
--  line. An older marker, float-all, reads as workspaces 1 to 10 until the
--  first change replaces it. Nothing is migrated on load, because
--  tools/keymap-dump.lua loads this module too.
--
--  lucent-config's Windows page calls set_workspaces() through `hyprctl repl`.
--------------------------------------------------------------------------------

local M = {}

local TAG = "floatall"

local config = os.getenv("XDG_CONFIG_HOME") or ((os.getenv("HOME") or "") .. "/.config")
local dir = config .. "/lucent"
local list = dir .. "/float-workspaces"
local legacy = dir .. "/float-all"

local function exists(path)
    local f = io.open(path, "r")
    if f then f:close() end
    return f ~= nil
end

-- Numbered workspaces in numeric order, then named ones alphabetically.
local function sorted(set)
    local names = {}
    for n in pairs(set) do names[#names + 1] = n end
    table.sort(names, function(a, b)
        local x, y = tonumber(a), tonumber(b)
        if x and y then return x < y end
        if x or y then return x ~= nil end
        return a < b
    end)
    return names
end

-- The set of workspace names that float, as { ["3"] = true }.
local function read()
    local set = {}
    local f = io.open(list, "r")
    if f then
        for line in f:lines() do
            local name = line:match("^%s*(.-)%s*$")
            if name ~= "" then set[name] = true end
        end
        f:close()
    elseif exists(legacy) then
        for i = 1, 10 do set[tostring(i)] = true end
    end
    return set
end

-- Through a rename, so window.open never reads half a file.
local function write(set)
    local names = sorted(set)
    if #names == 0 then
        os.remove(list)
    else
        os.execute("mkdir -p '" .. dir .. "'")
        local tmp = list .. ".tmp"
        local f = io.open(tmp, "w")
        if not f then return false end
        f:write(table.concat(names, "\n"), "\n")
        f:close()
        os.rename(tmp, list)
    end
    os.remove(legacy)
    return true
end

local function floats(name)
    return name ~= nil and read()[name] == true
end

local function has_tag(w)
    for _, t in ipairs(w.tags or {}) do
        if t == TAG then return true end
    end
    return false
end

local function float(w)
    if w.floating then return end
    local win = "address:" .. w.address
    hl.dispatch(hl.dsp.window.float({ action = "enable", window = win }))
    hl.dispatch(hl.dsp.window.tag({ tag = "+" .. TAG, window = win }))
end

local function tile(w)
    if not has_tag(w) then return end
    local win = "address:" .. w.address
    hl.dispatch(hl.dsp.window.tag({ tag = "-" .. TAG, window = win }))
    hl.dispatch(hl.dsp.window.float({ action = "disable", window = win }))
end

local function workspace_name(w)
    local ws = w.workspace
    return ws and ws.name
end

-- Float or tile every window on one workspace, to match what it now is.
local function arrange(name, on)
    for _, w in ipairs(hl.get_windows()) do
        if workspace_name(w) == name then
            if on then float(w) else tile(w) end
        end
    end
end

local function label(name)
    return tonumber(name) and ("Workspace " .. name) or name
end

local function quote(s)
    return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function say(title, body, ms)
    hl.exec_cmd("notify-send -a Windows -t " .. ms .. " " .. quote(title) .. " " .. quote(body))
end

-- The hint is there because Hyprland draws no title bars to drag.
local function notify(changed, want, mod)
    local hint = mod .. " + drag moves a window, " .. mod .. " + right-drag resizes."
    if #changed == 1 then
        local name = changed[1]
        if want[name] then
            say("Floating", label(name) .. " floats, new windows too. " .. hint, 3000)
        else
            say("Tiling", label(name) .. " tiles again.", 1500)
        end
        return
    end
    local names = sorted(want)
    if #names == 0 then
        say("Tiling", "Every workspace tiles.", 1500)
    else
        say("Floating", "Floating on " .. table.concat(names, ", ") .. ". " .. hint, 3000)
    end
end

-- The whole set at once, so that several changes are one notification.
-- `mod` is the primary modifier keybinds.lua settled on, for the hint.
function M.set_workspaces(names, mod)
    mod = mod or "SUPER"
    local want = {}
    for _, n in ipairs(names or {}) do want[tostring(n)] = true end
    local have = read()
    local changed = {}
    for n in pairs(want) do if not have[n] then changed[#changed + 1] = n end end
    for n in pairs(have) do if not want[n] then changed[#changed + 1] = n end end
    if #changed == 0 then return end
    write(want)
    for _, n in ipairs(changed) do arrange(n, want[n] == true) end
    notify(changed, want, mod)
end

function M.toggle(mod)
    local ws = hl.get_active_workspace()
    if not ws then return end
    local set = read()
    set[ws.name] = not set[ws.name] or nil
    M.set_workspaces(sorted(set), mod)
end

hl.on("window.open", function(w)
    if floats(workspace_name(w)) then float(w) end
end)

hl.on("window.move_to_workspace", function(w, ws)
    local name = ws and ws.name
    -- A window only waits on a special workspace, so it keeps what it was: one
    -- minimized from a floating workspace comes back floating.
    if not name or name:sub(1, 8) == "special:" then return end
    -- Later, because this event comes from inside the layout's own move.
    hl.timer(function()
        -- The window may have closed or moved on since, and reading a field of
        -- a destroyed window raises.
        pcall(function()
            if workspace_name(w) ~= name then return end
            if floats(name) then float(w) else tile(w) end
        end)
    end, { timeout = 1, type = "oneshot" })
end)

return M
