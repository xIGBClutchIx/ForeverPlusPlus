-- Unit Frames' Bar Text: the health and power numbers on the player, target, and focus frames in a
-- color of the player's, or in one that goes from white over yellow to red as the bar empties, and
-- moved in from the bars' ends, where Blizzard has them against the border.
--
-- Health and power are secret, so the color by what's left is the client's to work out:
-- UnitHealthPercent and UnitPowerPercent put them through a color curve of ours, and what comes back,
-- which may be secret too, goes straight to SetTextColor. Blizzard never colors these texts, and
-- places all but one of them once: it sets the target's and focus's right health text again on every
-- new target, in combat too, so that one is moved again right after.
local _, ns = ...

local _G, ipairs, pairs, type = _G, ipairs, pairs, type
local UnitExists, UnitPowerType = UnitExists, UnitPowerType
local UnitHealthPercent, UnitPowerPercent = UnitHealthPercent, UnitPowerPercent

local L = ns.L
local Colors = ns.Colors
local internal = ns.modules.UnitFrames.internal

local module = ns.modules.UnitFrames:NewPart({
    key = "barText", name = L.BARTEXT_TITLE, description = L.BARTEXT_DESC, section = L.BARTEXT_TITLE,
}, {
    barText = false,
    healthTextColor = "left",
    powerTextColor = "default",
    textPadding = 3,
})
module.added = "2.0.0"

-- Without the game's Status Text the numbers only show under the mouse.
module.notice = ns.CVars.OffNotice(module, "statusText", L.PARTYFRAMES_STATUS_TEXT_OFF,
    L.PARTYFRAMES_STATUS_TEXT_OFF_DESC)

-- By Amount Left: the color at each share of the bar, blended between.
local WHITE, YELLOW, RED = { 1, 1, 1 }, { 1, 0.82, 0 }, { 1, 0.25, 0.2 }
local LEFT = { { 0, RED }, { 0.2, RED }, { 0.55, YELLOW }, { 1, WHITE } }
local CHOICES = {
    { "default", L.BARTEXT_COLOR_DEFAULT }, -- Blizzard's own, white
    { "left", L.BARTEXT_COLOR_LEFT, rule = { WHITE, YELLOW, RED } },
    { "gold", L.BARTEXT_COLOR_GOLD, Colors.GOLD[1], Colors.GOLD[2], Colors.GOLD[3] },
}
module:AddOptions({
    Colors.Option("healthTextColor", CHOICES, { name = L.BARTEXT_HEALTH, description = L.BARTEXT_HEALTH_DESC }),
    Colors.Option("powerTextColor", CHOICES, { name = L.BARTEXT_POWER, description = L.BARTEXT_POWER_DESC }),
    { key = "textPadding", name = L.BARTEXT_PADDING, description = L.BARTEXT_PADDING_DESC,
        min = 0, max = 10, step = 1, format = L.ICONMARK_PIXELS },
})

-- Each frame's bars: what has the texts, its middle text's key, where Blizzard puts the outer two in
-- from its ends (Mainline's PlayerFrame.xml and TargetFrame.xml, Camelot's TargetFrame.lua), and
-- what the numbers are: "mana" is Druid Mana Bar's, which is mana in every form.
local PLAYER = {
    { kind = "health", middle = "HealthBarText", left = 2, right = -2, of = function(_, main)
        return main.HealthBarsContainer
    end },
    { kind = "power", middle = "ManaBarText", left = 2, right = -2, of = function(_, main)
        return main.ManaBarArea and main.ManaBarArea.ManaBar
    end },
    { kind = "mana", middle = "Text", left = 2, right = -2, of = function(frame)
        return internal.druidBar[frame.PlayerFrameContainer]
    end },
}
local TARGET = {
    { kind = "health", middle = "HealthBarText", left = 2, right = -3, of = function(_, main)
        return main.HealthBarsContainer
    end },
    { kind = "power", middle = "ManaBarText", left = 6, right = -7, of = function(_, main)
        return main.ManaBar
    end },
}
local FRAMES = { player = "PlayerFrame", target = "TargetFrame", focus = "FocusFrame" }
local MANA = 0 -- Enum.PowerType.Mana

local curve -- LEFT as the client's color curve, made when it's first needed; false without curves
local sampleOn = false -- whether the module's page shows the part on

local function isOn(frame)
    if frame.sample then
        return sampleOn
    end
    return module.enabled
end

-- Calls `fn(frame, bar, holder)` for each bar of a frame.
local function eachBar(frame, fn)
    local player = frame and frame.PlayerFrameContent
    local target = frame and frame.TargetFrameContent
    local main = player and player.PlayerFrameContentMain or target and target.TargetFrameContentMain
    for _, bar in ipairs(main and (player and PLAYER or TARGET) or {}) do
        local holder = bar.of(frame, main)
        if holder and holder.LeftText and holder.RightText then
            fn(frame, bar, holder)
        end
    end
end

-- How full a sample frame's bar is, 0 to 1, or nil for power that isn't mana.
local function sampleLeft(frame, kind)
    local sample = frame.sample
    if kind == "mana" then
        return sample.mana / sample.manaMax
    elseif kind == "power" and (sample.power or "MANA") ~= "MANA" then
        return nil
    end
    local shown = frame.bars[kind == "health" and 1 or 2]
    return shown.value / shown.max
end

-- The color for a bar's text: whether there's one, then r, g, b, which may be secret.
local function colorOf(frame, kind)
    local choice = module.db[kind == "health" and "healthTextColor" or "powerTextColor"]
    if choice ~= "left" then
        local r, g, b = Colors.Read(CHOICES, choice)
        return r ~= nil, r, g, b
    elseif frame.sample then
        local left = sampleLeft(frame, kind)
        if not left then
            return false
        end
        return true, Colors.Along(LEFT, left)
    end
    local unit = frame.unit
    if not UnitExists(unit) then
        return false
    end
    -- Rage and energy rest at one end and swing all fight long, so only mana is colored by it.
    if kind == "power" then
        local power = UnitPowerType(unit)
        if not (ns.IsReadable(power) and power == MANA) then
            return false
        end
    end
    if curve == nil then
        curve = ns.ColorCurve(LEFT) or false
    end
    if not curve then
        return false
    end
    local color
    if kind == "health" then
        color = UnitHealthPercent(unit, true, curve)
    else
        color = UnitPowerPercent(unit, MANA, false, curve)
    end
    -- What's hidden is the color's numbers, not the color itself.
    if not ns.IsReadable(color) or type(color) ~= "table" or not color.GetRGB then
        return false
    end
    return true, color:GetRGB()
end

local function paintBar(frame, bar, holder)
    local on, r, g, b = false, nil, nil, nil
    if isOn(frame) then
        on, r, g, b = colorOf(frame, bar.kind)
    end
    internal.ColorText(holder.LeftText, on, r, g, b)
    internal.ColorText(holder.RightText, on, r, g, b)
    if holder[bar.middle] then
        internal.ColorText(holder[bar.middle], on, r, g, b)
    end
end

local function padBar(frame, bar, holder)
    local by = isOn(frame) and module.db.textPadding or 0
    holder.LeftText:SetPoint("LEFT", holder, "LEFT", bar.left + by, 0)
    holder.RightText:SetPoint("RIGHT", holder, "RIGHT", bar.right - by, 0)
end

module.preview = {
    stage = "unitframes",
    situations = { "target" },
    paint = function(stage, on)
        sampleOn = on
        for _, frame in ipairs({ stage.player, stage.target }) do
            eachBar(frame, paintBar)
            eachBar(frame, padBar)
        end
    end,
}

local function padAll()
    for _, name in pairs(FRAMES) do
        eachBar(_G[name], padBar)
    end
end

local function update()
    for _, name in pairs(FRAMES) do
        eachBar(_G[name], paintBar)
    end
    ns.AfterCombat(padAll)
end

---Colors and moves the texts of a frame's bars as the options have them, for Druid Mana Bar once it
---has made its own.
---@param frame table PlayerFrame or the preview's sample player
function internal.StyleBarText(frame)
    if isOn(frame) then
        eachBar(frame, paintBar)
        eachBar(frame, padBar)
    end
end

-- Only one bar's color, on its unit's event.
local function paintKind(unit, health)
    eachBar(_G[FRAMES[unit]], function(frame, bar, holder)
        if (bar.kind == "health") == health then
            paintBar(frame, bar, holder)
        end
    end)
end

local function onHealth(_, unit)
    paintKind(unit, true)
end

local function onPower(_, unit)
    paintKind(unit, false)
end

-- A new target, or the same one changed kind. In combat too: Blizzard has just put the health bar's
-- right text back, and a text isn't protected as the bar is.
local function onTarget(frame)
    eachBar(frame, paintBar)
    if module.db.textPadding > 0 then
        local health = frame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer
        padBar(frame, TARGET[1], health)
    end
end

-- The bars' events are heard only while their color follows them.
local HEALTH_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH" }
local POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local function listen(events, fn, wanted)
    for _, event in ipairs(events) do
        if wanted and ns.HasEvent(event) then
            module:OnUnit(event, { "player", "target" }, fn)
            module:OnUnit(event, { "focus" }, fn)
        else
            module:Off(event, fn)
        end
    end
end

local function syncEvents()
    listen(HEALTH_EVENTS, onHealth, module.db.healthTextColor == "left")
    listen(POWER_EVENTS, onPower, module.db.powerTextColor == "left")
end

function module:OnEnable()
    self:Hook(_G.TargetFrame, "UpdateHealthBarVisuals", onTarget)
    self:Hook(_G.FocusFrame, "UpdateHealthBarVisuals", onTarget)
    syncEvents()
    update()
end

function module:OnOptionChanged()
    syncEvents()
    update()
end

-- module.enabled is already false here, so every text goes back to Blizzard's.
function module:OnDisable()
    update()
end
