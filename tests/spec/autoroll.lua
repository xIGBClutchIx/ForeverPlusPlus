-- Loot's Auto Roll rules: which roll to make on group loot, and when to leave it to the player.
-- The part's own rules file is loaded onto a stand-in module, so these are its real rules.
local T = ...
local ns, eq = T.ns, T.eq

local internal = {}
ns.modules = { Loot = { internal = { autoRoll = internal } } }
T.load("Modules/Items/Loot/AutoRollRules", ns)

local decide = internal.Decide
eq(internal.PASS, 0, "roll types: Pass is 0, as Blizzard's Pass button")
eq(internal.GREED, 2, "roll types: Greed is 2, as Blizzard's Greed button")
eq(internal.TRANSMOG, 4, "roll types: Transmog is 4, as Blizzard's Transmog button")

local NONE = {} -- a field laid over as nil: something that can't be read, or isn't loaded

local function over(out, fields)
    for key, value in pairs(fields or {}) do
        if value == NONE then
            value = nil
        end
        out[key] = value
    end
    return out
end

-- A green sword the character can use, that binds to nobody, with Greed offered.
local function item(fields)
    return over({ bindOnPickUp = false, canGreed = true, canTransmog = false, quality = 2, gear = true,
        never = false, lighter = false, worse = false, bindsOnEquip = false, goods = false, quest = false },
        fields)
end
-- The options as they ship.
local function rules(fields)
    return over({ unusable = "greed", lighter = "off", worse = "off", greens = "off", goods = "off",
        rest = "off", quality = 3, boundQuality = 3, notInRaids = true }, fields)
end
local function now(fields)
    return over({ inRaid = false, skip = false, canConfirm = true }, fields)
end

-- The result as one string, so a check reads both values.
local function roll(itemFields, ruleFields, nowFields)
    local rollType, why = decide(item(itemFields), rules(ruleFields), now(nowFields))
    return tostring(rollType) .. " " .. tostring(why)
end

-- Gear the character can never use --------------------------------------------------------------

local NEVER = { never = true }
eq(roll(NEVER), "2 unusable", "unusable: Greed, as it ships")
eq(roll(NEVER, { unusable = "pass" }), "0 unusable", "unusable: Pass")
eq(roll(NEVER, { unusable = "off" }), "nil norule", "unusable: Off leaves it")
eq(roll({}), "nil norule", "unusable: gear the character can use is left alone")
eq(roll({ never = NONE }), "nil wait", "unusable: not known yet, so ask again")
eq(roll({ never = NONE }, { unusable = "off" }), "nil norule", "unusable: Off waits for nothing")
eq(roll({ never = true, gear = false }), "nil norule", "unusable: only ever gear")

-- Lighter armor and worse gear --------------------------------------------------------------------

eq(roll({ lighter = true }), "nil norule", "lighter: off as it ships")
eq(roll({ lighter = true }, { lighter = "greed" }), "2 lighter", "lighter: cloth for a Druid, Greed")
eq(roll({ lighter = true }, { lighter = "pass" }), "0 lighter", "lighter: Pass")
eq(roll({}, { lighter = "greed" }), "nil norule", "lighter: not the armor they wear")
eq(roll({ worse = true }), "nil norule", "worse: off as it ships")
eq(roll({ worse = true }, { worse = "greed" }), "2 worse", "worse: Greed")
eq(roll({ worse = false }, { worse = "greed" }), "nil norule", "worse: an upgrade or sidegrade is the player's")
eq(roll({ worse = NONE }, { worse = "greed" }), "nil wait", "worse: not scored yet, so ask again")
eq(roll({ worse = NONE, never = true }, { worse = "greed" }), "2 unusable",
    "worse: an earlier rule doesn't wait for the score")

-- Green items that bind when equipped -------------------------------------------------------------

local GREEN = { bindsOnEquip = true, quality = 2 }
eq(roll(GREEN), "nil norule", "greens: off as it ships")
eq(roll(GREEN, { greens = "greed" }), "2 greens", "greens: Greed, though usable")
eq(roll(GREEN, { greens = "pass" }), "0 greens", "greens: Pass")
eq(roll({ bindsOnEquip = true, quality = 3 }, { greens = "greed" }), "nil norule", "greens: not a blue")
eq(roll({ bindsOnEquip = true, quality = 1 }, { greens = "greed" }), "nil norule", "greens: not a white")
eq(roll({ quality = 2 }, { greens = "greed" }), "nil norule", "greens: not one that doesn't bind when equipped")
eq(roll({ bindsOnEquip = true, bindOnPickUp = true }, { greens = "greed" }), "nil norule",
    "greens: not one that binds when picked up")

-- Materials, recipes, bags, and the rest -----------------------------------------------------------

local GOODS = { gear = false, goods = true }
eq(roll(GOODS), "nil norule", "goods: off as it ships")
eq(roll(GOODS, { goods = "greed" }), "2 goods", "goods: Greed")
eq(roll({ gear = false, goods = false }, { goods = "greed" }), "nil norule",
    "goods: a recipe the character could learn is theirs")
eq(roll({ gear = false, goods = NONE }, { goods = "greed" }), "nil wait", "goods: not known yet, so ask again")
eq(roll({ goods = true }, { goods = "greed" }), "nil norule", "goods: never gear")

eq(roll({}, { rest = "pass" }), "0 rest", "rest: usable gear too")
eq(roll({ gear = false }, { rest = "greed" }), "2 rest", "rest: what no other rule covers")
eq(roll({ gear = false, quest = true }, { rest = "greed", goods = "greed" }), "nil quest",
    "a quest item is the player's under every rule")

local IsGoods, RECIPE = internal.IsGoods, internal.RECIPE
eq(IsGoods(7), true, "kinds: trade goods")
eq(IsGoods(0), true, "kinds: consumables")
eq(IsGoods(1), true, "kinds: bags")
eq(IsGoods(15), false, "kinds: miscellaneous (a mount) isn't")
eq(IsGoods(15, nil, true), true, "kinds: but a lockbox is")
eq(IsGoods(13), false, "kinds: a key isn't")
eq(IsGoods(RECIPE, true), true, "kinds: a recipe for others")
eq(IsGoods(RECIPE, false), false, "kinds: a recipe of the character's own")
eq(IsGoods(RECIPE, nil), nil, "kinds: a recipe not known yet")
eq(IsGoods(nil), false, "kinds: a class that can't be read")

-- Which rule comes first ------------------------------------------------------------------------------

local BOTH = { never = true, bindsOnEquip = true }
eq(roll(BOTH, { unusable = "pass", greens = "greed" }), "0 unusable", "order: the first rule decides")
eq(roll(BOTH, { unusable = "off", greens = "greed" }), "2 greens", "order: one that's off is skipped")
eq(roll({ worse = true, bindsOnEquip = true }, { worse = "pass", greens = "greed" }), "0 worse",
    "order: worse gear before green items")
eq(roll(GOODS, { goods = "greed", rest = "pass" }), "2 goods", "order: everything else comes last")
eq(roll({ never = true, canGreed = false }, { rest = "pass" }), "nil button",
    "order: a rule whose roll can't be made doesn't hand it to the next")
local order = {}
for i, rule in ipairs(internal.RULES) do
    order[i] = rule.key
end
eq(table.concat(order, " "), "unusable lighter worse greens goods rest", "order: as Settings lists them")

-- The quality limits -------------------------------------------------------------------------------

local function limited(quality, bound, ruleFields)
    return roll({ never = true, quality = quality, bindOnPickUp = bound }, ruleFields)
end
eq(limited(3, false), "2 unusable", "quality: a blue up to Rare")
eq(limited(4, false), "nil quality", "quality: an epic is left alone up to Rare")
eq(limited(4, false, { unusable = "pass" }), "nil quality", "quality: nor passed on")
eq(limited(4, false, { rest = "greed", unusable = "off" }), "nil quality", "quality: nor by Everything Else")
eq(limited(4, false, { quality = 4 }), "2 unusable", "quality: an epic up to Epic")
eq(limited(5, false, { quality = 4 }), "nil quality", "quality: a legendary is always left alone")
eq(limited(3, false, { quality = 2 }), "nil quality", "quality: a blue is left alone up to Uncommon")
eq(limited(NONE, false, { quality = 4 }), "nil quality", "quality: one that can't be read is left alone")

eq(limited(3, true), "2 unusable", "bound: a blue up to Rare, as it ships")
eq(limited(4, true), "nil quality", "bound: an epic is left alone up to Rare")
eq(limited(4, true, { quality = 4 }), "nil quality", "bound: the other limit doesn't count")
eq(limited(4, true, { boundQuality = 4 }), "2 unusable", "bound: an epic up to Epic")
eq(limited(4, false, { boundQuality = 4 }), "nil quality", "bound: nor this one for a bind on equip epic")
eq(limited(2, true, { boundQuality = "off" }), "nil bound", "bound: Off leaves them all")
eq(limited(2, true, { boundQuality = "off", unusable = "pass" }), "nil bound", "bound: Off, Pass too")
eq(limited(2, false, { boundQuality = "off" }), "2 unusable", "bound: Off is only for those")
eq(limited(3, NONE), "nil unknown", "bound: unreadable is left alone")

-- The buttons the game offers -------------------------------------------------------------------------

eq(roll({ never = true, canGreed = false }), "nil button", "buttons: no Greed, no roll")
eq(roll({ never = true, canGreed = NONE }), "nil button", "buttons: Greed that can't be read, no roll")
eq(roll({ never = true, canGreed = false }, { unusable = "pass" }), "0 unusable", "buttons: Pass needs none")
eq(roll({ never = true, canTransmog = true }), "4 unusable", "buttons: Transmog in Greed's place")
eq(roll({ never = true, canTransmog = true, canGreed = false }), "4 unusable", "buttons: Transmog alone")
eq(roll({ never = true, canTransmog = NONE }), "2 unusable", "buttons: Transmog that can't be read is no Transmog")
eq(roll({ never = true, bindOnPickUp = true }, nil, { canConfirm = false }), "nil confirm",
    "confirm: no Greed where the game's question can't be answered")
eq(roll({ never = true, bindOnPickUp = true }, { unusable = "pass" }, { canConfirm = false }), "0 unusable",
    "confirm: Pass asks nothing")
eq(roll(NEVER, nil, { canConfirm = false }), "2 unusable", "confirm: only a bind on pickup item asks")

-- Raids and the Skip Key ------------------------------------------------------------------------------

eq(roll(NEVER, nil, { inRaid = true }), "nil raid", "raids: Not in Raids leaves it")
eq(roll(NEVER, { notInRaids = false }, { inRaid = true }), "2 unusable", "raids: with it off, rolls there too")
eq(roll(NEVER, nil, { skip = true }), "nil key", "skip key: held leaves it")

-- Players and what they'd set -----------------------------------------------------------------------------

-- Boosting a friend: everything passed on, epics too.
local BOOST = { unusable = "pass", rest = "pass", quality = 4, boundQuality = 4 }
for _, fields in ipairs({ NEVER, GREEN, GOODS, { quality = 4, bindOnPickUp = true }, { gear = false } }) do
    eq(roll(fields, BOOST):sub(1, 1), "0", "boosting: passes on everything")
end
-- Farming for the auction house: greens and materials, never an epic.
local FARM = { greens = "greed", goods = "greed" }
eq(roll(GREEN, FARM), "2 greens", "farming: a green")
eq(roll(GOODS, FARM), "2 goods", "farming: a material")
eq(roll({ bindsOnEquip = true, quality = 4 }, FARM), "nil norule", "farming: an epic is the player's")
eq(roll({ gear = false, goods = true, quality = 4 }, FARM), "nil quality", "farming: an epic recipe too")

-- Never Need ---------------------------------------------------------------------------------------------

local seen = {}
local CHOICES = { "greed", "pass", "off" }
for _, rule in ipairs(internal.RULES) do
    for _, choice in ipairs(CHOICES) do
        for bits = 0, 127 do
            local function bit(n)
                return math.floor(bits / 2 ^ n) % 2 == 1
            end
            local rollType = decide(item({ never = bit(0), lighter = bit(1), worse = bit(2),
                bindsOnEquip = bit(3), bindOnPickUp = bit(4), canTransmog = bit(5), gear = bit(6) }),
                rules({ [rule.key] = choice }), now())
            seen[tostring(rollType)] = true
        end
    end
end
eq(seen["1"], nil, "never Need, whatever the rules")
eq(seen["3"], nil, "never Disenchant")
eq(seen["0"] and seen["2"] and seen["4"], true, "the others were all seen, so the loop above checks something")
