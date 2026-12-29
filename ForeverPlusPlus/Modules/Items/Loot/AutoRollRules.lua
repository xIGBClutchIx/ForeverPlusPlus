-- Loot's Auto Roll rules: which roll to make on group loot, from plain values in and out, with no
-- calls to the game, so the offline tests run them; AutoRoll.lua reads the roll and the item and
-- hands them here.
local _, ns = ...

local ipairs = ipairs

local internal = ns.modules.Loot.internal.autoRoll

-- The roll types RollOnLoot takes, as Blizzard's own roll buttons pass them (GroupLootFrame.xml
-- and .lua, Gethe/wow-ui-source `forever`, 2026-12-06): Pass 0, Need 1, Greed 2, Disenchant 3,
-- Transmog 4. Auto Roll makes only these three: never Need, which is the player's call, and there is
-- no Disenchant button on Forever.
internal.PASS = 0
internal.GREED = 2
internal.TRANSMOG = 4

local UNCOMMON = 2 -- Enum.ItemQuality.Uncommon, a green item

-- The rules in the order they're asked, each under its option's name in `rules`. `covers(item)` says
-- whether the rule is about the item, or nil while that isn't known yet (the item's tooltip, or
-- something it's compared with, isn't loaded).
internal.RULES = {
    { key = "unusable", covers = function(item)
        if not item.gear then
            return false
        end
        return item.never
    end },
    { key = "lighter", covers = function(item)
        return item.gear and item.lighter == true
    end },
    { key = "worse", covers = function(item)
        if not item.gear then
            return false
        end
        return item.worse
    end },
    { key = "greens", covers = function(item)
        return item.bindOnPickUp == false and item.bindsOnEquip == true and item.quality == UNCOMMON
    end },
    { key = "goods", covers = function(item)
        if item.gear then
            return false
        end
        return item.goods
    end },
    { key = "rest", covers = function()
        return true
    end },
}

---Which roll to make and the rule that says so, or nil and why the roll is left to the player:
---"key" (the Skip Key is held), "raid" (Not in Raids), "unknown" (it can't be read whether the item
---binds when picked up), "quest" (a quest item), "norule" (no rule covers it), "quality" (better than
---the limit, or of a quality that can't be read), "bound" (it binds when picked up, and those are off),
---"button" (the game offers neither Greed nor Transmog), "confirm" (the game would ask about it and the
---answer can't be given for the player), or "wait" (something about the item isn't loaded: ask again).
---The first rule that covers the item decides, whatever comes of it. Greed is the button the game
---shows in that place: Transmog where it offers that, else Greed.
---`item` is the roll and its item: `bindOnPickUp`, `canGreed`, `canTransmog`, `quality`
---(Enum.ItemQuality), `gear` (armor or a weapon), `never` (the character can never use it), `lighter`
---(armor of a lighter type than they can wear), `worse` (than what they wear), `bindsOnEquip`, `goods`
---(a material, bag, or recipe for others), and `quest`. `rules` are the options: each rule's "greed",
---"pass", or "off" by its key in `internal.RULES`, `quality` and `boundQuality` (the best quality rolled
---on, for an item that binds when picked up `boundQuality`, or "off"), and `notInRaids`. `state` is now:
---`inRaid`, `skip` (the Skip Key is held), and `canConfirm` (the game's question about a bind on pickup
---roll can be answered for the player).
---@param item table
---@param rules table
---@param state table
---@return number? rollType internal.PASS, internal.GREED, or internal.TRANSMOG
---@return string why the rule's key, or why there's no roll
function internal.Decide(item, rules, state)
    local bound = item.bindOnPickUp
    if state.skip then
        return nil, "key"
    elseif rules.notInRaids and state.inRaid then
        return nil, "raid"
    elseif bound == nil then
        return nil, "unknown"
    elseif item.quest then
        return nil, "quest"
    end
    local key
    for _, rule in ipairs(internal.RULES) do
        if rules[rule.key] ~= "off" then
            local covers = rule.covers(item)
            if covers == nil then
                return nil, "wait"
            elseif covers then
                key = rule.key
                break
            end
        end
    end
    if not key then
        return nil, "norule"
    end
    local limit = rules.quality
    if bound then
        limit = rules.boundQuality
    end
    if limit == "off" then
        return nil, "bound"
    elseif not item.quality or item.quality > limit then
        return nil, "quality"
    elseif rules[key] == "pass" then
        return internal.PASS, key
    end
    local rollType = item.canTransmog and internal.TRANSMOG or item.canGreed and internal.GREED or nil
    if not rollType then
        return nil, "button"
    elseif bound and not state.canConfirm then
        return nil, "confirm"
    end
    return rollType, key
end

-- Enum.ItemClass of what a player trades or uses up, not wears: Consumable, Container (a bag), Gem,
-- Reagent, Projectile, Tradegoods, Item Enhancement, and Quiver. Not a key, a mount, a pet, or
-- anything else of Miscellaneous (Everything Else's).
local GOODS = { [0] = true, [1] = true, [3] = true, [5] = true, [6] = true, [7] = true, [8] = true, [11] = true }
internal.RECIPE = 9 -- Enum.ItemClass.Recipe
internal.QUEST = 12 -- Enum.ItemClass.Questitem

---Whether an item that isn't gear is one Materials, Recipes, and Bags covers. `foreign` is for a
---recipe: true when the character can't learn it for want of the profession or class, nil while that
---isn't known. `lockbox` is true for a box that needs Lockpicking.
---@param classID number? Enum.ItemClass
---@param foreign? boolean
---@param lockbox? boolean
---@return boolean? goods nil while it isn't known yet
function internal.IsGoods(classID, foreign, lockbox)
    if classID == internal.RECIPE then
        return foreign
    end
    return lockbox == true or GOODS[classID] == true
end
