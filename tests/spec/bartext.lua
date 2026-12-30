-- Bar Text: the numbers' colors and places on the player, target, and focus frames, put back as they
-- were when the part or the choice is off, with health and power that may be hidden.
local T = ...
local eq = T.eq

local units = {
    player = { health = 1, power = 1, kind = 0 },
    target = { health = 0.2, power = 0.5, kind = 1 },
}
local HIDDEN = "hidden" -- a color the client worked out, which our code may only pass on
UnitExists = function(unit) return units[unit] ~= nil end
UnitPowerType = function(unit) return units[unit].kind end
local function color(value)
    return { GetRGB = function() return HIDDEN, value, 0 end }
end
UnitHealthPercent = function(unit) return color(units[unit].health) end
UnitPowerPercent = function(unit, kind)
    eq(kind, 0, "only mana is asked for")
    return color(units[unit].power)
end
CreateColor = function(r, g, b) return { r, g, b } end
C_CurveUtil = { CreateColorCurve = function() return { AddPoint = function() end } end }
Enum = {}

local function newText()
    local text = { color = { 1, 1, 1, 1 } }
    function text:GetTextColor() return unpack(self.color) end
    function text:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
    function text:SetPoint(_, _, _, x) self.x = x end
    return text
end
local function newBar(middle, left, right)
    local bar = { LeftText = newText(), RightText = newText(), [middle] = newText() }
    bar.LeftText.x, bar.RightText.x = left, right
    return bar
end
local own = { health = newBar("HealthBarText", 2, -2), mana = newBar("ManaBarText", 2, -2) }
local druid = newBar("Text", 2, -2)
local target = { health = newBar("HealthBarText", 2, -3), mana = newBar("ManaBarText", 6, -7) }
PlayerFrame = { unit = "player", PlayerFrameContainer = {}, PlayerFrameContent = { PlayerFrameContentMain = {
    HealthBarsContainer = own.health, ManaBarArea = { ManaBar = own.mana },
} } }
TargetFrame = { unit = "target", TargetFrameContent = { TargetFrameContentMain = {
    HealthBarsContainer = target.health, ManaBar = target.mana,
} } }

local c = T.Core()
local ns = c.ns
ns.Colors, ns.CVars = T.ns.Colors, { OffNotice = function() end }
T.load("Locales/enUS/Units", ns)
T.load("Modules/Units/UnitFrames/UnitFrames", ns)
local internal = ns.modules.UnitFrames.internal
-- Class Colors' own, which keeps a text's first color to put it back in.
local old = {}
function internal.ColorText(text, on, r, g, b)
    if on then
        old[text] = old[text] or text.color
        text:SetTextColor(r, g, b)
    elseif old[text] then
        text.color, old[text] = old[text], nil
    end
end
T.load("Modules/Units/UnitFrames/BarText", ns)
local onTarget
function ns.modules.UnitFrames.partsByKey.barText:Hook(frame, _, fn)
    if frame then
        onTarget = function() if self.enabled then fn(frame) end end
    end
end
c.Login()

local function shade(text) return text.color[1] == HIDDEN and text.color[2] or "own" end
eq(shade(own.health.LeftText), "own", "off to start: the game's color")
eq(own.health.LeftText.x, 2, "and its place")

ns.SetOption("UnitFrames", "barText", true)
eq(shade(own.health.LeftText), 1, "health by amount left: the client's color, passed on")
eq(shade(own.health.HealthBarText), 1, "the middle text too")
eq(shade(target.health.RightText), 0.2, "the target's")
eq(shade(own.mana.LeftText), "own", "power stays the game's own")
eq(own.health.LeftText.x, 5, "moved in on the left")
eq(own.health.RightText.x, -5, "and on the right")
eq(target.mana.RightText.x, -10, "from where each text was")

units.target.health = 0.1
c.fire("UNIT_HEALTH", "target")
eq(shade(target.health.LeftText), 0.1, "health follows its event")
target.health.RightText.x = -3 -- as Blizzard does on every new target
onTarget()
eq(target.health.RightText.x, -6, "a new target's text is moved in again")

ns.SetOption("UnitFrames", "powerTextColor", "left")
eq(shade(own.mana.LeftText), 1, "mana by amount left")
eq(shade(target.mana.LeftText), "own", "not rage")
units.player.power = 0.3
c.fire("UNIT_POWER_UPDATE", "player")
eq(shade(own.mana.LeftText), 0.3, "mana follows its event")

internal.druidBar[PlayerFrame.PlayerFrameContainer] = druid
internal.StyleBarText(PlayerFrame)
eq(shade(druid.LeftText), 0.3, "Druid Mana Bar's own text")
eq(druid.LeftText.x, 5, "and its place")

ns.SetOption("UnitFrames", "healthTextColor", "#ff8000")
eq(own.health.LeftText.color[1], 1, "a color of the player's own")
eq(math.floor(own.health.LeftText.color[2] * 255 + 0.5), 128, "all of it")
eq(c.registered("UNIT_HEALTH"), false, "a color that doesn't change hears no health")
units.target = nil
onTarget()

ns.SetOption("UnitFrames", "healthTextColor", "default")
eq(own.health.LeftText.color[2], 1, "Default puts the game's color back")
ns.SetOption("UnitFrames", "barText", false)
for name, text in pairs({ health = own.health.LeftText, mana = own.mana.LeftText, druid = druid.LeftText }) do
    eq(shade(text), "own", "turned off: the game's color, " .. name)
    eq(text.x, 2, "turned off: the game's place, " .. name)
end
eq(target.mana.RightText.x, -7, "turned off: the target's too")
eq(c.registered("UNIT_POWER_UPDATE"), false, "turned off: nothing heard")
