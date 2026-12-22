-- Focus and Mark: the dropdown picks the marker and turns the macro on or off. Both lines
-- check the current target so a failed focus never puts a marker on an old focus. Its key in Key
-- Bindings does the same without the macro on a bar.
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

local KEY_BUTTON = "ForeverPlusPlusFocusMarkButton"
local BINDING = "CLICK " .. KEY_BUTTON .. ":LeftButton"
_G["BINDING_NAME_" .. BINDING] = L.MACROS_FOCUS
local keyButton

-- Out of combat only: the button is secure. It acts on one edge of the key (ActionButtonUseKeyDown).
local function arm(text)
    if not keyButton then
        keyButton = CreateFrame("Button", KEY_BUTTON, UIParent, "SecureActionButtonTemplate")
        keyButton:Hide() -- only the binding clicks it
        keyButton:RegisterForClicks("AnyUp", "AnyDown")
        keyButton:SetAttribute("type", "macro")
    end
    keyButton:SetAttribute("macrotext", text)
end

local function disarm()
    if keyButton and not module.enabled then
        keyButton:SetAttribute("macrotext", nil)
    end
end

local function refresh()
    local body = bodies[module.db.focusMark]
    if not body then
        return
    end
    -- Forever's /tm keeps a matching marker in place with ! before the number.
    if internal.Ready() then
        arm(body)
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
    ns.AfterCombat(disarm)
end

-- For the Minimap Button's Focus Marker submenu, while Smart Macros is on: each choice's value and
-- text, the picked one, and picking one as the dropdown in Settings does.
internal.focusMarker = {
    choices = choices,
    Picked = function() return module.db.focusMark end,
    Pick = function(value) ns.PartControl(ns.modules.Macros, "focusMark").Set(value) end,
}

module.actions = {
    { name = name, button = L.MACROS_PICKUP_BUTTON, description = L.MACROS_FOCUS_PICKUP_DESC,
        fn = function() internal.Pickup(name, refresh) end },
}
