-- General macro ownership and explicit adoption. No game macros touched.
local T = ...
local eq = T.eq
local name = "Buff - F++"
local list, deleted, edits, picked, combat = {}, 0, 0, 0, false
local ns, _, broken = T.Whole(function(e)
    e.InCombatLockdown = function() return combat end
    e.Constants.MacroConsts = { MAX_ACCOUNT_MACROS = 120 }
    e.GetNumMacros = function() return list[1] and 1 or 0, list[121] and 1 or 0 end
    e.GetMacroInfo = function(i) if list[i] then return name, 1, list[i] end end
    e.GetMacroIndexByName = function() return list[1] and 1 or list[121] and 121 or 0 end
    e.GetMacroBody = function(i) return list[i] end
    e.CreateMacro = function(_, _, body) list[1] = body return 1 end
    e.EditMacro = function(i, _, _, body) edits = edits + 1 list[i] = body end
    e.DeleteMacro = function() deleted = deleted + 1 end
    e.PickupMacro = function() picked = picked + 1 end
    e.StaticPopupDialogs, e.StaticPopup_Show = {}, function() end
    e.C_Timer.NewTimer = function() return { Cancel = function() end } end
end)
assert(#broken == 0, table.concat(broken))
local m = ns.modules.Macros
local a, accept = m.internal
m.enabled, m.db = true, { managed = {} }
ns.Frames.ErrorMessage = function() end
ns.Confirm = function(_, _, fn) accept = fn end
a.Want(name)
local function make() a.Write(name, "first") end
a.Pickup(name, make)
eq(list[1], "first", "creates a new general macro")
eq(picked, 1, "picks up the managed macro")
eq(a.Write(name, "second"), true, "managed macro updates")
eq(edits, 1, "one edit")
list[1] = "player edit"
eq(a.Write(name, "third"), false, "rejects external changes")
a.Pickup(name, make)
eq(picked, 1, "no pickup before adoption")
list[1] = "changed during confirmation"
accept()
eq(edits, 1, "stale confirmation cancelled")
a.Pickup(name, make)
accept()
eq(list[1], "first", "explicit adoption")
list[121] = "character"
eq(a.Write(name, "collision"), false, "does not change duplicate names")
a.Pickup(name, make)
eq(picked, 2, "ambiguous names stay off the cursor")
eq(list[121], "character", "character slot untouched")
list[121] = nil
combat = true
eq(a.Write(name, "in combat"), false, "no combat edits")
a.Release(name)
combat = false
eq(a.Write(name, "queued"), false, "no writes after release")
eq(deleted, 0, "release never deletes")
eq(list[1], "first", "retains general macro")

combat = false
list[1] = "owned by player"
a.Want(name)
a.Pickup(name, make)
a.Release(name)
a.Want(name)
accept()
eq(list[1], "owned by player", "adoption expires when maintenance stops, even if restarted")
list[1], list[121] = nil, "character only"
a.Pickup(name, make)
eq(list[1], nil, "a character-only collision cannot create a general macro")
eq(list[121], "character only", "character body unchanged")
