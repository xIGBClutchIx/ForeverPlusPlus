-- The Smart Macros dropdown, the macro it writes and its Pick Up action, with the game's
-- general macro slot and action bars stubbed. The client interprets the two commands.
local T = ...
local c = T.Core()
local ns = c.ns
ns.Print = function() end
local name, icon, body, picked
local writes, deletes = 0, 0
ns.ActionButtons = {
    Marks = function() return { HideAll = function() end } end,
    Each = function() end,
    Watch = function() end,
}
Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120 } }
GetNumMacros = function() return name and 1 or 0, 0 end
GetMacroInfo = function() return name, icon, body end
GetMacroIndexByName = function(key) return key == name and 1 or 0 end
GetMacroBody = function() return body end
CreateMacro = function(key, texture, text)
    name, icon, body = key, texture, text
    writes = writes + 1
    return 1
end
EditMacro = function(_, _, texture, text)
    return CreateMacro(name, texture or icon, text)
end
DeleteMacro = function()
    name, body = nil, nil
    deletes = deletes + 1
end
PickupMacro = function(index) picked = index end
T.load("Locales/enUS/Character", ns)
T.load("Modules/Character/Macros/Macros", ns)
T.load("Modules/Character/Macros/Focus", ns)
c.Login()
local function selectMarker(value)
    SlashCmdList.FOREVERPLUSPLUS("set Macros focusMark " .. value)
    c.wait(0)
end

SlashCmdList.FOREVERPLUSPLUS("set Macros enabled on")
c.wait(0)
T.eq(writes, 0, "enabling Smart Macros alone leaves Focus and Mark off")
local macros = ns.modules.Macros
local control = ns.PartControl(macros, "focusMark")
T.eq(ns.Switch("Macros:focusMark"), nil, "no binary shortcut can guess a marker")
control.Set("off")
T.eq(macros.db.enabled, false, "Off cannot start a module")
control.Set("8")
c.wait(0)
T.eq(writes, 0, "wait for the player's macros")
c.fire("PLAYER_ENTERING_WORLD")
c.wait(0)
T.eq(name, "Focus - F++", "general macro name")
ns.modules.Macros.actions[1].fn()
T.eq(picked, 1, "Pick Up puts the macro on the cursor")
for i = 8, 1, -1 do
    selectMarker(tostring(i))
    T.eq(body, "/focus [@target,exists,nodead]\n/tm [@target,exists,nodead] !" .. i, "living target only")
    T.eq(icon, "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i, "matching icon")
    c.fire("UPDATE_MACROS")
    c.wait(0)
end
T.eq(writes, 8, "own updates do not rewrite the macro")
c.inCombat = true
selectMarker("off")
selectMarker("6")
T.eq(writes, 8, "no edits in combat")
c.inCombat = false
c.fire("PLAYER_REGEN_ENABLED")
c.wait(0)
T.eq(deletes, 0, "turning back on in combat keeps the slot")
T.eq(body:sub(-2), "!6", "last choice wins")
selectMarker("off")
T.eq(deletes, 0, "Off leaves the macro on the bar")
T.eq(body:sub(-2), "!6", "Off preserves the last choice")
icon = "custom"
selectMarker("4")
T.eq(icon, "custom", "changing markers preserves the player's icon")
T.eq(body:sub(-2), "!4", "re-enabling updates a managed macro")
body = "player edit"
ns.Frames.ErrorMessage = function() end
selectMarker("3")
T.eq(body, "player edit", "changing markers leaves edited macros alone")
