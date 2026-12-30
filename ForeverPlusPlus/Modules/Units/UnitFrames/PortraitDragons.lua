-- Unit Frames' Portrait Dragons (a module of its own, PlayerPortrait, up to 1.10.0): the dragon
-- the target frame puts around an elite or rare mob's portrait, around your own and around a
-- player you target. The level circle's size, once its option too, is Level Size's (LevelSize.lua).
--
-- Forever's player frame is Mainline's (Blizzard_UnitFrame/Mainline/PlayerFrame.xml) with
-- Camelot's overrides (Camelot/PlayerFrame.lua): the portrait is 60x60 at TOPLEFT 24, -19 of
-- PlayerFrame.PlayerFrameContainer.
--
-- The target frame is its mirror (Mainline/TargetFrame.xml with Camelot/TargetFrame.lua). It draws
-- its dragon as TargetFrameContainer.BossPortraitFrameTexture at TOPRIGHT of its container, with the
-- atlas and offsets of Camelot/TargetFrameUtils.lua's GetBossPortraitFrameData, and only for a mob: a
-- player's classification is "normal", so ours and Blizzard's never show together (Gethe
-- `forever` branch, checked 2026-11-27).
--
-- The dragon is a texture of ours on the container. Nothing of Blizzard's is moved, sized, shown,
-- hidden, or reparented, so the secure frames are never touched. It's laid out out of combat
-- (ns.AfterCombat); in combat only its alpha changes, which is all a new target needs.
local _, ns = ...

local ipairs = ipairs
local C_Texture, UnitIsPlayer = C_Texture, UnitIsPlayer

local L = ns.L

local module = ns.modules.UnitFrames:NewPart({
    key = "portraitDragons", name = L.PORTRAITDRAGONS_TITLE, description = L.PLAYERPORTRAIT_DESC,
    section = L.PORTRAITDRAGONS_TITLE,
}, {
    portraitDragons = false,
    chain = "elite",
    targetChain = "off", -- around a player you target
})
module.added = "1.10.0"

-- The target frame's dragons, by the atlas names Blizzard's own code uses (Forever draws them
-- from its `-c60` sheet: Gold and Rare-Silver 100x100, Rare-Silver-Winged 110x89; wago.tools
-- UiTextureAtlasMember, build 1.60.1.71139). Camelot's target uses Gold for an elite and the winged
-- silver for a rare or rare elite; Mainline's plain silver, at Gold's place, is Rare here, as the
-- silver dragon without wings is Classic's rare.
local ATLAS = {
    elite = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold",
    rare = "ui-hud-unitframe-target-portraiton-boss-rare-silver",
    rareelite = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Silver-Winged",
}
-- Where each goes, { x, y }. On the target, TOPRIGHT of its container, as Camelot's code places
-- them. On the player, TOPLEFT of its container with those mirrored: x -1 - x and y - 1, since the
-- player's portrait sits 1 further in and 1 lower than the target's.
local TARGET_OFFSETS = { elite = { 0, 1 }, rare = { 0, 1 }, rareelite = { 8, -7 } }
local PLAYER_OFFSETS = { elite = { -1, 0 }, rare = { -1, 0 }, rareelite = { -9, -8 } }

-- The two frames. Each holds its option's key and where its dragon goes, the dragon once laid out
-- (chain), and what it was last laid out as (chainStyle), so a change made in combat shows only once
-- it's laid out.
local player = {
    chainKey = "chain", offsets = PLAYER_OFFSETS, point = "TOPLEFT", mirrored = true,
    -- Above the frame art and the combat glow, as the target frame's dragon is.
    layer = "OVERLAY", sublevel = 1,
}
local target = {
    chainKey = "targetChain", offsets = TARGET_OFFSETS, point = "TOPRIGHT",
    -- BossPortraitFrameTexture's own layer, over the threat glow.
    layer = "ARTWORK", sublevel = 2,
}

-- Whether the target is a player: only then does the target frame get our dragon.
local targetPlayer = false

-- The container of Blizzard's frame art, which our dragon sits in, or nil on a client without it.
function player.container()
    return PlayerFrame and PlayerFrame.PlayerFrameContainer
end

function target.container()
    return _G.TargetFrame and _G.TargetFrame.TargetFrameContainer
end

-- Whether the frame shows the player's own art: in a vehicle Blizzard swaps it for the vehicle's
-- ring and portrait (PlayerFrame_ToVehicleArt), which the dragon doesn't fit.
function player.wanted()
    local frame = PlayerFrame
    return frame ~= nil and (frame.state == nil or frame.state == "player")
end

function target.wanted()
    return targetPlayer
end

function module:IsAvailable()
    return player.container() ~= nil
end

local function hasTargetFrame()
    return target.container() ~= nil
end

local CHAIN_CHOICES = {
    { "off", L.PLAYERPORTRAIT_CHAIN_OFF },
    { "elite", L.PLAYERPORTRAIT_CHAIN_ELITE },
    { "rare", L.PLAYERPORTRAIT_CHAIN_RARE },
    { "rareelite", L.PLAYERPORTRAIT_CHAIN_RAREELITE },
}

module:AddOptions({
    {
        key = "chain",
        name = L.PLAYERPORTRAIT_CHAIN,
        description = L.PLAYERPORTRAIT_CHAIN_DESC,
        choices = CHAIN_CHOICES,
    },
    {
        key = "targetChain",
        name = L.PLAYERPORTRAIT_TARGET_CHAIN,
        description = L.PLAYERPORTRAIT_TARGET_CHAIN_DESC,
        choices = CHAIN_CHOICES,
        available = hasTargetFrame, needs = L.SETTINGS_NEEDS_CLIENT,
    },
})

local function atlasInfo(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
end

-- The module's page draws on two sample frames (ns.Previews' unit frames stage), each a side
-- like the two above with `sample` set. They show while `sampleOn`, whether or not the module is
-- on, and the real ones while it is.
local sampleOn = false

local function sideOn(side)
    if side.sample then
        return sampleOn
    end
    return module.enabled
end

-- Draws one of the dragons on a frame's own texture. The target's as Blizzard's code does, at the
-- atlas's size. The player's left to right, through the atlas's file and coordinates, so it
-- doesn't depend on how this client treats tex coords set over an atlas. False when the client
-- hasn't the atlas.
local function drawChain(side, atlas)
    local info = atlasInfo(atlas)
    if not info then
        return false
    end
    if not side.mirrored then
        side.chain:SetAtlas(atlas, true)
        return true
    end
    local file = info.file or info.filename
    if not file then
        return false
    end
    side.chain:SetTexture(file)
    side.chain:SetTexCoord(info.rightTexCoord, info.leftTexCoord, info.topTexCoord, info.bottomTexCoord)
    side.chain:SetSize(info.width, info.height)
    return true
end

-- Alpha only, so this is safe in combat.
local function updateShown(side)
    if side.chain then
        local wanted = sideOn(side) and side.chainStyle ~= nil
            and side.chainStyle == module.db[side.chainKey] and side.wanted()
        side.chain:SetAlpha(wanted and 1 or 0)
    end
end

-- Draws and places the dragon, made the first time. Out of combat only, though it's our own: it sits
-- on a secure frame.
local function layout(side)
    local container = side.container()
    if not (sideOn(side) and container) then
        return
    end
    if not side.chain then
        side.chain = container:CreateTexture(nil, side.layer, nil, side.sublevel)
        side.chain:SetAlpha(0)
    end
    local style = module.db[side.chainKey]
    local offset = side.offsets[style]
    if offset and drawChain(side, ATLAS[style]) then
        side.chain:ClearAllPoints()
        side.chain:SetPoint(side.point, container, side.point, offset[1], offset[2])
        side.chainStyle = style
    else
        side.chainStyle = nil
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

local function updatePlayer()
    updateShown(player)
end

-- The module's page: the dragons on the sample player and target frames, laid out by the same code as
-- the real ones. Each is a side as `player` and `target` are; nothing here is secure, so they're laid
-- out at once.
local samplePlayer, sampleTarget

local function sampleSide(base, container)
    local side = { sample = true }
    for _, key in ipairs({ "chainKey", "offsets", "point", "mirrored", "layer", "sublevel" }) do
        side[key] = base[key]
    end
    function side.container()
        return container
    end
    return side
end

module.preview = {
    stage = "unitframes",
    situations = { "target" },
    paint = function(stage, on)
        if not samplePlayer then
            samplePlayer = sampleSide(player, stage.player.PlayerFrameContainer)
            sampleTarget = sampleSide(target, stage.target.TargetFrameContainer)
            function samplePlayer.wanted()
                return true
            end
            -- A sample with a class is a player, as only a targeted player gets our dragon.
            function sampleTarget.wanted()
                return stage.target.sample.class ~= nil
            end
        end
        sampleOn = on
        for _, side in ipairs({ samplePlayer, sampleTarget }) do
            layout(side)
            updateShown(side)
        end
    end,
}

local function onTarget()
    targetPlayer = ns.IsTrue(UnitIsPlayer("target"))
    updateShown(target)
end

function module:OnEnable()
    -- Vehicle art in and out.
    self:Hook("PlayerFrame_UpdateArt", updatePlayer)
    self:On("PLAYER_TARGET_CHANGED", onTarget)
    targetPlayer = ns.IsTrue(UnitIsPlayer("target"))
    ns.AfterCombat(layoutAll)
end

-- What was turned off goes at once; what was turned on shows once laid out.
function module:OnOptionChanged()
    updateAll()
    ns.AfterCombat(layoutAll)
end

-- module.enabled is already false, so the dragons fade out.
function module:OnDisable()
    updateAll()
end
