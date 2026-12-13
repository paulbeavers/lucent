--------------------------------------------------------------------------------
--  Minimize — SUPER + M, and SUPER + CTRL + M to bring the last one back
--
--  Hyprland has no minimized state, so a minimized window is one parked on
--  `special:minimized`, which nothing ever shows. The dock lists the windows
--  there, and a click brings one back to the workspace you are on. Where the
--  window is is the only state, so it survives a reload.
--
--  Apps' own minimize buttons do nothing on Hyprland 0.57: xdg-shell's
--  set_minimized never reaches Lua, only a taskbar's request does
--  (window.minimize, below).
--------------------------------------------------------------------------------

local M = {}

M.WORKSPACE = "special:minimized"

local function selector(w)
    return w and ("address:" .. w.address) or nil
end

-- The active window when `w` is nil.
function M.minimize(w)
    local args = { workspace = M.WORKSPACE, follow = false }
    args.window = selector(w)
    hl.dispatch(hl.dsp.window.move(args))
end

local function here()
    local ws = hl.get_active_workspace()
    if not ws then return nil end
    -- A named workspace is reached by name; a numbered one by its number.
    return tonumber(ws.name) or ("name:" .. ws.name)
end

-- A silent move, then a focus: a plain move out of a special workspace also
-- closes whichever one that monitor is showing, the scratchpad included.
function M.restore(w)
    local target = here()
    if not w or not target then return end
    local win = selector(w)
    hl.dispatch(hl.dsp.window.move({ workspace = target, follow = false, window = win }))
    hl.dispatch(hl.dsp.focus({ window = win }))
end

-- The window minimized last is the parked one that had focus most recently.
function M.restore_last()
    local last
    for _, w in ipairs(hl.get_windows()) do
        local ws = w.workspace
        if ws and ws.name == M.WORKSPACE
            and (not last or (w.focus_history_id or 1e9) < (last.focus_history_id or 1e9)) then
            last = w
        end
    end
    M.restore(last)
end

hl.on("window.minimize", function(w, minimized)
    local ws = w.workspace
    local parked = ws and ws.name == M.WORKSPACE
    if minimized and not parked then
        M.minimize(w)
    elseif not minimized and parked then
        M.restore(w)
    end
end)

return M
