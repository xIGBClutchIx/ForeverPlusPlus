-- Unit Frames' Taller Health Bar: use the player's name strip for health too. Camelot's
-- PlayerFrame.lua sets the bar and its shared mask on both art swaps. Mainline's PlayerFrame.xml
-- centers the texts on the container and anchors animated loss and predictions to the bar.
local _, ns = ...

local L = ns.L
local module = ns.modules.UnitFrames:NewPart({
    key = "tallHealthBar", name = L.TALLHEALTHBAR_TITLE, description = L.TALLHEALTHBAR_DESC,
    section = L.TALLHEALTHBAR_TITLE,
}, { tallHealthBar = false })
module.added = "2.0.0"

-- Cover the divider in the frame art even where the bar is empty. Keep it below the fill
-- and animated loss, clipped by the same mask, without changing Blizzard's own Background.
local backgrounds = setmetatable({}, { __mode = "k" })

local function layout(frame, tall)
    local content = frame and frame.PlayerFrameContent
    local main = content and content.PlayerFrameContentMain
    local health = main and main.HealthBarsContainer
    local bar = health and health.HealthBar
    local mask = health and health.HealthBarMask
    local name = frame and frame.name
    if not (bar and mask and name) then
        return
    end

    local background = backgrounds[health]
    if not tall and not background then
        return
    end
    if not background then
        background = health:CreateTexture(nil, "BACKGROUND", nil, -7)
        background:SetColorTexture(0.08, 0.07, 0.06, 1)
        background:SetAllPoints(health)
        background:AddMaskTexture(mask)
        backgrounds[health] = background
    end
    background:SetShown(tall)

    -- The rest/combat flash spans the portrait and the old name strip. Keep the portrait
    -- flashing, with the strip behind the new background and the health numbers.
    if main.StatusTexture then
        main.StatusTexture:SetDrawLayer(tall and "BACKGROUND" or "OVERLAY", tall and -8 or 2)
    end

    -- Vehicle art already reset the points, heights and mask, but not the name width.
    name:SetWidth(tall and 96 or 116)
    if frame.state == "vehicle" then
        return
    end

    -- Keep the bottom at -61, where mana starts. Double the vertical padding of the
    -- texture and mask along with their heights. Neither width nor the unit button changes.
    local scale = tall and 2 or 1
    health:SetHeight(15 * scale)
    health:SetPoint("TOPLEFT", main, "TOPLEFT", 87, -61 + 15 * scale)
    bar:SetHeight(20 * scale)
    bar:SetPoint("TOPLEFT", health, "TOPLEFT", 0, 3 * scale)
    mask:SetHeight(32 * scale)
    mask:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 6 * scale)

    -- Leave the left end for the leader/guide icon and the portrait dragon. Move the
    -- raid group label up a row, even when hidden, so a combat roster change needs no work.
    name:SetPoint("CENTER", main, "TOPLEFT", tall and 158 or 149, tall and -19 or -37)
    local contextual = content.PlayerFrameContentContextual
    local group = contextual and contextual.GroupIndicator
    if group then
        group:SetPoint("BOTTOMRIGHT", frame, "TOPLEFT", 210, tall and -11 or -29)
    end
end

module.preview = {
    stage = "unitframes",
    situations = {},
    paint = function(stage, on)
        layout(stage.player, on)
    end,
}

local pending
local function apply()
    pending = false
    local frame = _G.PlayerFrame
    layout(frame, module.enabled and frame and frame.state ~= "vehicle")
end

local function queue()
    if not pending then
        pending = true
        ns.AfterCombat(apply)
    end
end

function module:OnEnable()
    self:Hook("PlayerFrame_UpdateArt", queue)
    queue()
end

function module:OnDisable()
    queue()
end
