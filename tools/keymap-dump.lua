-- Print every key combination keybinds.lua binds, and fail on a collision.
--
--     luajit tools/keymap-dump.lua config/hypr           -- as configured
--     luajit tools/keymap-dump.lua config/hypr SUPER     -- force the default
--     luajit tools/keymap-dump.lua config/hypr ALT       -- force ALT leading
--
-- Exits 1 if two binds resolve to the same combination, which Hyprland does not
-- report. With ALT leading nothing may bind SUPER, which a Mac host keeps for
-- itself:
--
--     luajit tools/keymap-dump.lua config/hypr ALT | grep SUPER   # empty
--
-- It loads keybinds.lua against a stub `hl`, so it needs no session.

local cfgdir = arg[1]
local force = arg[2]

if not cfgdir then
    io.stderr:write("usage: keymap-dump.lua <config/hypr dir> [SUPER|ALT]\n")
    os.exit(2)
end

package.path = cfgdir .. "/?.lua;" .. package.path

-- A forced modifier is a keys module of our own rather than a file on disk.
if force then
    force = force:upper()
    if force ~= "SUPER" and force ~= "ALT" then
        io.stderr:write("modifier must be SUPER or ALT, got: " .. tostring(arg[2]) .. "\n")
        os.exit(2)
    end
    package.preload["keys"] = function() return { mod = force } end
end

local MODS = { SUPER = true, ALT = true, CTRL = true, SHIFT = true, CAPS = true }
local counts, order, submap = {}, {}, ""

-- "mod + SHIFT + K" -> "SHIFT+SUPER|K": modifiers sorted and deduplicated,
-- key last. Two binds with the same normal form are the same bind.
local function normalise(key)
    local mods, plain = {}, {}
    for part in tostring(key):gmatch("[^+]+") do
        part = part:gsub("^%s+", ""):gsub("%s+$", "")
        if MODS[part:upper()] then
            mods[part:upper()] = true
        elseif part ~= "" then
            plain[#plain + 1] = part
        end
    end
    local list = {}
    for m in pairs(mods) do list[#list + 1] = m end
    table.sort(list)
    return submap .. "\t" .. table.concat(list, "+") .. "|" .. table.concat(plain, " ")
end

local function record(key)
    local k = normalise(key)
    if counts[k] == nil then
        order[#order + 1] = k
        counts[k] = 0
    end
    counts[k] = counts[k] + 1
end

-- Every hl.dsp.* goes through unexamined.
local function opaque()
    return setmetatable({}, {
        __call = function() return "dispatch" end,
        __index = function() return opaque() end,
    })
end

hl = {
    bind = function(key) record(key) end,
    dispatch = function() end,
    env = function() end,
    config = function() end,
    monitor = function() end,
    on = function() end,           -- floatall.lua subscribes to window.open
    define_submap = function(name, fn)
        local previous = submap
        submap = name
        fn()
        submap = previous
    end,
    dsp = opaque(),
}

require("keybinds")

table.sort(order)
local collisions = 0
for _, k in ipairs(order) do
    if counts[k] > 1 then
        collisions = collisions + 1
        io.stderr:write("COLLISION x" .. counts[k] .. ": " .. (k:gsub("\t", "[")) .. "\n")
    end
    print(k)
end
io.stderr:write(("%d binds, %d collisions\n"):format(#order, collisions))
os.exit(collisions == 0 and 0 or 1)
