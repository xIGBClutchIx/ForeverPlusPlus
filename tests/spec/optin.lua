-- Real declarations and startup with game side effects replaced by counters.
local T = ...
local eq = T.eq

local function login(db, level, intact, char)
    local writes, handlers, deferred = 0, 0, {}
    local ns, env, broken = T.Whole(function(e)
        e.ForeverPlusPlusDB, e.ForeverPlusPlusCharDB = db, char or {}
        e.SlashCmdList = {}
        local function write() writes = writes + 1 end
        e.CreateMacro, e.EditMacro, e.DeleteMacro = write, write, write
        e.SetBinding, e.SaveBindings, e.SetOverrideBindingClick = write, write, write
        e.UnitGUID = function() return "Player-1" end
        e.UnitFactionGroup = function() return "Alliance" end
        e.GetRealmName = function() return "Realm" end
        e.UnitName = function() return "Player" end
        e.C_AddOns.GetAddOnMetadata = function() return "1.10.0" end
        e.C_Timer = {
            NewTimer = function() return { Cancel = function() end } end,
            After = function(_, fn) deferred[#deferred + 1] = fn end,
        }
        e.seterrorhandler = function() handlers = handlers + 1 end
        e.C_CVar = {
            GetCVar = function(k) if k == "taintLog" then return level end end,
            GetCVarDefault = function() return "0" end,
            SetCVar = function() writes = writes + 1 end,
        }
    end)
    assert(#broken == 0, table.concat(broken))
    -- For active-profile fixtures, isolate the selected logic from the game.
    -- Also exercise full unmodified module callbacks on a fresh install and reload.
    if not intact then
        for _, m in pairs(ns.modules) do
            for _, p in ipairs(m.parts or {}) do
                p.OnLoad, p.IsAvailable, p.OnEnable = nil, nil, nil
                if m.name ~= "Macros" then p.OnDisable = nil end
            end
            m.OnEnable, m.OnDisable, m.IsAvailable = nil, nil, nil
            if m.name ~= "Debug" and m.name ~= "ErrorCatcher" then m.OnLoad = nil end
        end
    end
    ns.RefreshSetting = function() end
    ns.Start()
    for _, fn in ipairs(deferred) do fn() end
    eq(writes, 0, "startup: no macro, binding or CVar writes with taintLog at " .. level)
    eq(handlers, 0, "startup: no handler installed before consent")
    return ns, env
end

for _, level in ipairs({ "0", "1", "2" }) do
    local ns = login({ version = 50, preset = "off", settings = {
        Macros = { enabled = true, smartBuff = false, restore = true, restoreMana = false },
    } }, level)
    eq(ns.modules.ErrorCatcher.db.saved.session, 0, "off: no diagnostic session")
    local starts = 0
    ns.modules.Macros.partsByKey.smartBuff.OnEnable = function() starts = starts + 1 end
    ns.SettingsModel.ResetModule("Macros")
    eq(starts, 0, "module reset never starts the dormant writer")
    eq(ns.modules.Macros.enabled, false, "reset uses the preset")
end
