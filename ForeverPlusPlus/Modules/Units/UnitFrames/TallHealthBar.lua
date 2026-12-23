-- Unit Frames' Taller Health Bar: use the player's name strip for health too. Camelot's
-- PlayerFrame.lua sets the bar and its shared mask on both art swaps. Mainline's PlayerFrame.xml
-- centers the texts on the container and anchors animated loss and predictions to the bar.
local _, ns = ...

local C_Texture, ipairs = C_Texture, ipairs

local L = ns.L
local module = ns.modules.UnitFrames:NewPart({
    key = "tallHealthBar", name = L.TALLHEALTHBAR_TITLE, description = L.TALLHEALTHBAR_DESC,
    section = L.TALLHEALTHBAR_TITLE,
}, { tallHealthBar = false })
module.added = "2.0.0"

-- Cover the divider in the frame art even where the bar is empty. Keep it below the fill
-- and animated loss, clipped by the same mask, without changing Blizzard's own Background.
local backgrounds = setmetatable({}, { __mode = "k" })

-- Where the fill shows between the border's top edge and the line over the mana bar, in the
-- frame's units: measured on a tester's screenshot (2026-12-23), where a bar twice as tall stopped
-- 3 units short of the border. Blizzard's own shows 13.25 of its 15 units, down from its top edge.
local TOP, SHOWN, OWN_SHOWN = -28, 31.25, 13.25

-- The old divider's ends are part of the border's art, past the bar's ends where the background
-- can't reach. Each is covered with the same strip of the art from 10 units lower, where the
-- border is plain. The art (198x71, both of the frame's own looks alike) starts at 17, -14.5.
local ART = "UI-HUD-UnitFrame-Player-PortraitOn"
local ART_X, ART_Y, ART_WIDTH, ART_HEIGHT = 17, 14.5, 198, 71
local ENDS = { { 86.2, 88 }, { 209.6, 212.6 } } -- left and right of each strip
local END_TOP, END_HEIGHT, LOWER = 40, 7.5, 10

-- The strips over the divider's ends, on `health`, placed from the frame's corner.
local function newEnds(frame, health)
    local ends = {}
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ART)
    if not (info and info.file and info.leftTexCoord) then
        return ends
    end
    local across, down = info.rightTexCoord - info.leftTexCoord, info.bottomTexCoord - info.topTexCoord
    for i, x in ipairs(ENDS) do
        local strip = health:CreateTexture(nil, "BACKGROUND", nil, -8)
        strip:SetTexture(info.file)
        local top = END_TOP + LOWER - ART_Y
        strip:SetTexCoord(info.leftTexCoord + (x[1] - ART_X) / ART_WIDTH * across,
            info.leftTexCoord + (x[2] - ART_X) / ART_WIDTH * across,
            info.topTexCoord + top / ART_HEIGHT * down,
            info.topTexCoord + (top + END_HEIGHT) / ART_HEIGHT * down)
        strip:SetSnapToPixelGrid(false) -- as the art itself is drawn
        strip:SetTexelSnappingBias(0)
        strip:SetSize(x[2] - x[1], END_HEIGHT)
        strip:SetPoint("TOPLEFT", frame, "TOPLEFT", x[1], -END_TOP)
        ends[i] = strip
    end
    return ends
end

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
        background.ends = newEnds(frame, health)
    end
    background:SetShown(tall)
    for _, strip in ipairs(background.ends) do
        strip:SetShown(tall)
    end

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

    -- Keep the bottom at -61, where mana starts. Grow the vertical padding of the
    -- texture and mask along with their heights. Neither width nor the unit button changes.
    local scale = tall and SHOWN / OWN_SHOWN or 1
    local top = tall and TOP or -46
    health:SetHeight(61 + top)
    health:SetPoint("TOPLEFT", main, "TOPLEFT", 87, top)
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
