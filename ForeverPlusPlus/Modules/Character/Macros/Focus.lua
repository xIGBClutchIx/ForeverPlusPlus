-- Focus and Mark: the dropdown picks the marker and turns the macro on or off. Both lines
-- check the current target so a failed focus never puts a marker on an old focus.
local _, ns = ...

local L = ns.L
local internal = ns.modules.Macros.internal
local name = L.MACROS_FOCUS_MACRO
local choices = { { "off", L.SETTINGS_STATE_OFF } }
local icons, bodies = {}, {}
for i = 1, 8 do
    local key = tostring(i)
    local icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. key
    bodies[key] = "/focus [@target,exists,nodead]\n/tm [@target,exists,nodead] !" .. key
    icons[bodies[key]] = icon
    choices[#choices + 1] = { key, "|T" .. icon .. ":16|t " .. (_G["RAID_TARGET_" .. key] or key) }
end

local module = ns.modules.Macros:NewPart({
    key = "focusMark", name = L.MACROS_FOCUS, description = L.MACROS_FOCUS_DESC,
    section = L.MACROS_FOCUS, choices = choices, added = "2.0.0",
}, { focusMark = "off" })

local function refresh()
    local body = bodies[module.db.focusMark]
    if not body then
        return
    end
    -- Forever's /tm keeps a matching marker in place with ! before the number.
    if internal.Ready() then
        internal.Write(name, body, icons)
        internal.Mark(name, nil)
    elseif InCombatLockdown() then
        internal.Mark(name, not internal.Holds(name, body) and "stale" or nil)
    end
end

local queue = ns.Frames.Coalesce(refresh, 0, module)

function module:OnEnable()
    internal.Want(name)
    self:On("UPDATE_MACROS", queue)
    self:On("PLAYER_REGEN_ENABLED", queue)
    queue()
end

function module:OnReady()
    queue()
end

function module:OnOptionChanged()
    queue()
end

function module:OnDisable()
    internal.Release(name)
end

module.actions = {
    { name = name, button = L.MACROS_PICKUP_BUTTON, description = L.MACROS_FOCUS_PICKUP_DESC,
        fn = function() internal.Pickup(name, refresh) end },
}
