-- Unit Frames' Level Size: the level circle and its number on the player and target frames, smaller or
-- bigger than Blizzard's. Up to 1.10.0 its options were the module PlayerPortrait's, beside the
-- dragons that are Portrait Dragons now.
--
-- Forever's player frame is Mainline's (Blizzard_UnitFrame/Mainline/PlayerFrame.xml) with Camelot's
-- overrides (Camelot/PlayerFrame.lua): the level is PlayerLevelText centered on
-- PlayerFrameContentMain.LevelBackgroundCircle (UI-HUD-UnitFrame-SmallCircle, BOTTOMLEFT 13, 7),
-- which Camelot always shows. The target frame is its mirror (Mainline/TargetFrame.xml with
-- Camelot/TargetFrame.lua): the level is TargetFrameContentMain.LevelText centered on its
-- LevelBackgroundCircle (BOTTOMRIGHT -13, 7), and the skull of a target too high to tell,
-- TargetFrameContentContextual's HighLevelTexture, is centered on the same circle (Gethe `forever`
-- branch, checked 2026-11-27).
--
-- Everything shown is ours: a circle, a number, and on the target a skull, while Blizzard's are faded
-- with SetAlpha(0). Nothing of Blizzard's is moved, sized, shown, hidden, or reparented, so the secure
-- frames are never touched. Our own regions are laid out out of combat (ns.AfterCombat); in combat
-- they only change text, color, and alpha, which is all a new target needs.
local _, ns = ...

local ipairs = ipairs
local C_Texture, UnitIsPlayer = C_Texture, UnitIsPlayer

local L = ns.L
local Store = ns.Store

local module = ns.modules.UnitFrames:NewPart({
    key = "levelCircle", name = L.LEVELSIZE_TITLE, description = L.LEVELSIZE_DESC,
    section = L.LEVELSIZE_TITLE,
}, {
    levelCircle = false,
    levelSize = 80, -- percent of Blizzard's level circle and number; 100 leaves Blizzard's alone
    targetLevelSize = 100, -- the target frame's
    targetLevelPlayers = false, -- that size only while the target is a player
})
module.added = "2.0.0"

-- Layout 56: these were Portrait Dragons' options, and did nothing while it was off. The part is on
-- where that one was on and either size wasn't Blizzard's own.
Store.Move(56, function(root)
    local name = "UnitFrames"
    local sized = Store.Was(root, name, "levelSize", 80) ~= 100 or Store.Was(root, name, "targetLevelSize", 100) ~= 100
    Store.Put(root, name, "levelCircle", sized and Store.Was(root, name, "portraitDragons", false) and true or false)
end)

local CIRCLE = "UI-HUD-UnitFrame-SmallCircle"
local SKULL = "UI-HUD-UnitFrame-Target-HighLevelTarget_Icon"

-- The two frames. Each holds its option's key, what's ours on it once laid out (circle, level,
-- skull), the size ours were last laid out at (levelSize), so a change made in combat shows only once
-- it's laid out, and what Blizzard last did to its own level (textShown, circleShown, skullShown),
-- mirrored onto ours.
local player = { sizeKey = "levelSize", textShown = true, circleShown = true, skullShown = false, follows = {} }
local target = { sizeKey = "targetLevelSize", textShown = true, circleShown = true, skullShown = false, follows = {} }

-- Whether the target is a player: with Target Level Size Only on Players, only then is its level ours.
local targetPlayer = false

-- The parts of Blizzard's player frame we stand in for, or nil on a client without them: the
-- content frame, its level circle, and its level text.
function player.parts()
    local content = PlayerFrame and PlayerFrame.PlayerFrameContent
    local main = content and content.PlayerFrameContentMain
    if main and main.LevelBackgroundCircle and PlayerLevelText then
        return main, main.LevelBackgroundCircle, PlayerLevelText
    end
end

-- The same of the target frame, and its skull.
function target.parts()
    local content = _G.TargetFrame and _G.TargetFrame.TargetFrameContent
    local main = content and content.TargetFrameContentMain
    local contextual = content and content.TargetFrameContentContextual
    if main and main.LevelBackgroundCircle and main.LevelText then
        return main, main.LevelBackgroundCircle, main.LevelText, contextual and contextual.HighLevelTexture
    end
end

-- Whether the frame's level is ours to draw now. Asked only while the part is on.
function player.wanted()
    return true
end

function target.wanted()
    return targetPlayer or not module.db.targetLevelPlayers
end

function module:IsAvailable()
    return player.parts() ~= nil
end

local function hasTargetFrame()
    return target.parts() ~= nil
end

module:AddOptions({
    ns.Frames.ScaleOption("levelSize", { name = L.PLAYERPORTRAIT_LEVEL_SIZE, description = L.PLAYERPORTRAIT_LEVEL_SIZE_DESC }),
    ns.Frames.ScaleOption("targetLevelSize", { name = L.PLAYERPORTRAIT_TARGET_LEVEL_SIZE,
        description = L.PLAYERPORTRAIT_TARGET_LEVEL_SIZE_DESC, available = hasTargetFrame, needs = L.SETTINGS_NEEDS_CLIENT }),
    {
        key = "targetLevelPlayers",
        name = L.PLAYERPORTRAIT_TARGET_LEVEL_PLAYERS,
        description = L.PLAYERPORTRAIT_TARGET_LEVEL_PLAYERS_DESC,
        available = hasTargetFrame, needs = L.SETTINGS_NEEDS_CLIENT,
    },
})

local function atlasInfo(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
end

-- The module's page draws on two sample frames (ns.Previews' unit frames stage), each a side
-- like the two above with `sample` set. They show while `sampleOn`, whether or not the part is
-- on, and the real ones while it is.
local sampleOn = false

local function sideOn(side)
    if side.sample then
        return sampleOn
    end
    return module.enabled
end

-- Alpha only, so this is safe in combat.
local function updateShown(side)
    local _, blizzCircle, blizzText, blizzSkull = side.parts()
    if not blizzCircle then
        return
    end
    local on = sideOn(side) and side.circle ~= nil and module.db[side.sizeKey] ~= 100
        and side.levelSize == module.db[side.sizeKey] and side.wanted()
    if side.circle then
        side.circle:SetAlpha(on and side.circleShown and 1 or 0)
        side.level:SetAlpha(on and side.textShown and 1 or 0)
    end
    if side.skull then
        side.skull:SetAlpha(on and side.skullShown and 1 or 0)
        blizzSkull:SetAlpha(on and 0 or 1)
    end
    blizzCircle:SetAlpha(on and 0 or 1)
    blizzText:SetAlpha(on and 0 or 1)
end

-- Our number and color from Blizzard's level text. A color can carry an alpha, so ours is set
-- again after it.
local function copyLevel(side)
    local _, _, blizzText = side.parts()
    if not (side.level and blizzText) then
        return
    end
    side.level:SetText(blizzText:GetText())
    if blizzText.GetVertexColor then
        local r, g, b = blizzText:GetVertexColor()
        side.level:SetVertexColor(r, g, b)
    end
    updateShown(side)
end

-- Ours, once: added to Blizzard's frames, never set on them.
local function build(side, main, blizzCircle, blizzSkull)
    if side.circle then
        return
    end
    local info = atlasInfo(CIRCLE)
    local font = WhiteLargeNumberFont -- the level text template's font (Camelot), on both frames
    if not (info and font) then
        return -- the level is left as Blizzard draws it
    end
    side.circleWidth, side.circleHeight = info.width, info.height
    side.fontPath, side.fontSize, side.fontFlags = font:GetFont()
    -- In Blizzard's circle's layer, centered where its circle is.
    side.circle = main:CreateTexture(nil, "OVERLAY", nil, 3)
    side.circle:SetAtlas(CIRCLE)
    side.circle:SetPoint("CENTER", blizzCircle, "CENTER", 0, 0)
    side.circle:SetAlpha(0)
    side.level = main:CreateFontString(nil, "OVERLAY", "WhiteLargeNumberFont")
    side.level:SetDrawLayer("OVERLAY", 4)
    -- As Camelot's PlayerFrame_OnLoad and TargetFrameMixin:OnLoad place theirs.
    side.level:SetPoint("CENTER", side.circle, "CENTER", 0, -0.5)
    side.level:SetAlpha(0)
    -- The skull, on the frame and in the layer Blizzard's is, so it sorts as Blizzard's does.
    local skull = blizzSkull and atlasInfo(SKULL)
    if skull then
        side.skullWidth, side.skullHeight = skull.width, skull.height
        side.skull = blizzSkull:GetParent():CreateTexture(nil, "OVERLAY", nil, 1)
        side.skull:SetAtlas(SKULL)
        side.skull:SetPoint("CENTER", side.circle, "CENTER", 0, 0)
        side.skull:SetAlpha(0)
    end
    copyLevel(side)
end

-- Sizes and places ours. Out of combat only, though they're our own regions: they sit on a
-- secure frame.
local function layout(side)
    local main, blizzCircle, _, blizzSkull = side.parts()
    if not (sideOn(side) and main) then
        return
    end
    build(side, main, blizzCircle, blizzSkull)
    local size = module.db[side.sizeKey]
    if side.circle and size ~= 100 then
        local scale = size / 100
        side.circle:SetSize(side.circleWidth * scale, side.circleHeight * scale)
        side.level:SetFont(side.fontPath, side.fontSize * scale, side.fontFlags)
        if side.skull then
            side.skull:SetSize(side.skullWidth * scale, side.skullHeight * scale)
        end
        side.levelSize = size
    end
    updateShown(side)
end

local function layoutAll()
    layout(player)
    layout(target)
end

local function updateAll()
    updateShown(player)
    updateShown(target)
end

-- Follows one of Blizzard's regions as it's shown and hidden, into side[field]. The hooks are
-- made once for a side and field, as module:Hook knows a hook by its function.
local function follow(side, region, field)
    if not region then
        return
    end
    side[field] = ns.IsTrue(region:IsShown())
    local hooks = side.follows[field]
    if not hooks then
        hooks = {
            show = function()
                side[field] = true
                updateShown(side)
            end,
            hide = function()
                side[field] = false
                updateShown(side)
            end,
            set = function(_, shown)
                side[field] = ns.IsTrue(shown)
                updateShown(side)
            end,
        }
        side.follows[field] = hooks
    end
    module:Hook(region, "Show", hooks.show)
    module:Hook(region, "Hide", hooks.hide)
    module:Hook(region, "SetShown", hooks.set)
end

-- Blizzard sets the level's number and color (PlayerFrame_UpdateLevel, TargetFrameMixin's
-- CheckLevel), hides it in a vehicle and where a role icon takes its place
-- (PlayerFrame_ToVehicleArt, PlayerFrame_UpdateRolesAssigned), and swaps it for the skull on a
-- target too high to tell: ours follow each. The number may be secret, and goes straight on.
local function watch(side)
    local _, blizzCircle, blizzText, blizzSkull = side.parts()
    if not blizzCircle then
        return
    end
    side.onText = side.onText or function(_, text)
        if side.level then
            side.level:SetText(text)
        end
    end
    side.onColor = side.onColor or function(_, r, g, b)
        if side.level then
            side.level:SetVertexColor(r, g, b)
            updateShown(side)
        end
    end
    module:Hook(blizzText, "SetText", side.onText)
    module:Hook(blizzText, "SetVertexColor", side.onColor)
    follow(side, blizzText, "textShown")
    follow(side, blizzCircle, "circleShown")
    follow(side, blizzSkull, "skullShown")
    copyLevel(side)
end

-- The module's page: the level circles on the sample player and target frames, laid out by the same
-- code as the real ones. Each is a side as `player` and `target` are, with the sample's parts for
-- Blizzard's; nothing here is secure, so they're laid out at once.
local samplePlayer, sampleTarget

local function sampleSide(base, frame, contentKey, mainKey)
    local side = { sample = true, sizeKey = base.sizeKey, follows = {}, textShown = true, circleShown = true,
        skullShown = false }
    function side.parts()
        local main = frame[contentKey][mainKey]
        return main, main.LevelBackgroundCircle, main.LevelText
    end
    return side
end

module.preview = {
    stage = "unitframes",
    situations = { "target" },
    paint = function(stage, on)
        if not samplePlayer then
            samplePlayer = sampleSide(player, stage.player, "PlayerFrameContent", "PlayerFrameContentMain")
            sampleTarget = sampleSide(target, stage.target, "TargetFrameContent", "TargetFrameContentMain")
            samplePlayer.wanted = player.wanted
            -- A sample with a class is a player.
            function sampleTarget.wanted()
                return stage.target.sample.class ~= nil or not module.db.targetLevelPlayers
            end
        end
        sampleOn = on
        for _, side in ipairs({ samplePlayer, sampleTarget }) do
            layout(side)
            copyLevel(side) -- the stage wrote the level again, with no hook of ours to hear it
            updateShown(side)
        end
    end,
}

local function onTarget()
    targetPlayer = ns.IsTrue(UnitIsPlayer("target"))
    updateShown(target)
end

function module:OnEnable()
    watch(player)
    watch(target)
    self:On("PLAYER_TARGET_CHANGED", onTarget)
    targetPlayer = ns.IsTrue(UnitIsPlayer("target"))
    ns.AfterCombat(layoutAll)
end

-- What was turned off goes at once; what was turned on or resized shows once laid out.
function module:OnOptionChanged()
    updateAll()
    ns.AfterCombat(layoutAll)
end

-- module.enabled is already false: ours fade out and Blizzard's level comes back.
function module:OnDisable()
    updateAll()
end
