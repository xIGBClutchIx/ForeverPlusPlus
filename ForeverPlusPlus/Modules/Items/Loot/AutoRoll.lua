-- Loot's Auto Roll: rolls on group loot by itself where the player set a rule, and says in chat what
-- it rolled and which rule did it. There are six rules, asked in order (AutoRollRules.lua): gear the
-- character can never use, armor lighter than they wear, gear worse than they wear, green items that
-- bind when equipped, materials and the like, and everything else, each Greed, Pass, or off. Two
-- limits hold for all of them, the best quality rolled on for an item that binds when picked up and
-- for any other. It never rolls Need. The game asks to confirm a Greed on an item that binds when
-- picked up (CONFIRM_LOOT_ROLL), and this answers for the rolls it made itself, and no others.
-- AutoRollRules.lua has the rules; this file reads the roll and the item, and rolls.
--
-- From the `forever` branch of Gethe/wow-ui-source (2026-12-06): START_LOOT_ROLL (rollID, rollTime)
-- opens a roll (LootDocumentation.lua), GetLootRollItemInfo(rollID) gives the item's quality and
-- bindOnPickUp and whether the player may Greed (canGreed; while canTransmog, Blizzard's frame shows a
-- Transmog button in Greed's place, so Greed here is that roll then), and RollOnLoot(rollID,
-- rollType) is what Blizzard's own roll buttons call (GroupLootFrame.xml), with no confirm for
-- anything but a bind on pickup item. Once a roll is made the game takes its frame away
-- (CANCEL_LOOT_ROLL), as after a click. On Mainline RollOnLoot isn't protected and addons call it from
-- START_LOOT_ROLL; on Forever that is **Unverified**, so each call is noted (ns.Errors.Note) and a
-- refusal (ADDON_ACTION_BLOCKED or _FORBIDDEN) stops the part until /reload, with a notice saying so,
-- instead of repeating it on every roll.
local _, ns = ...

local format, pairs, ipairs, wipe, tostring, max = string.format, pairs, ipairs, wipe, tostring, math.max
local GetLootRollItemInfo, GetLootRollItemLink = GetLootRollItemInfo, GetLootRollItemLink
local RollOnLoot, GetTime = RollOnLoot, GetTime
local IsInRaid, C_Item, ConfirmLootRoll = IsInRaid, C_Item, ConfirmLootRoll

local L = ns.L
local Equipment = ns.Equipment
local internal = ns.modules.Loot.internal.autoRoll

local module = ns.modules.Loot:NewPart({
    key = "autoRoll", name = L.AUTOROLL_TITLE, description = L.AUTOROLL_DESC,
    section = L.AUTOROLL_TITLE,
}, {
    autoRoll = false, -- it rolls in the player's name
    -- The rules: "greed", "pass", or "off". Only the one that can't cost the player gear starts on.
    autoRollUnusable = "greed", -- gear the character can never use
    autoRollLighter = "off", -- armor of a lighter type than they can wear
    autoRollWorse = "off", -- gear Upgrade Arrows scores below what they wear
    autoRollGreens = "off", -- green items that bind when equipped
    autoRollGoods = "off", -- materials, consumables, bags, lockboxes, and others' recipes
    autoRollRest = "off", -- anything else
    -- The limits, each the best quality rolled on (Enum.ItemQuality); better is the player's.
    autoRollQuality = 3, -- an item that binds when equipped, or doesn't bind
    autoRollBoundQuality = 3, -- one that binds when picked up, or "off"
    autoRollRaids = true, -- Not in Raids: leave every roll alone in a raid group
    autoRollDelay = 0, -- seconds a roll is left open for the player first
    autoRollSkipKey = "shift",
    autoRollChat = "global",
    autoRollLog = false,
})
module.added = "2.0.0"
module.quickToggle = "loot"
module.chatKey = "autoRollChat"

function module:IsAvailable()
    return RollOnLoot ~= nil and GetLootRollItemInfo ~= nil and GetLootRollItemLink ~= nil
        and C_Item ~= nil and C_Item.GetItemInfo ~= nil
end

local NOTE = "Auto Roll: RollOnLoot"
local refused = false -- the game refused a roll from an addon; stop until /reload

function module:Problem()
    return refused
end

-- A Greed on a bind on pickup item isn't made with the controller interface on (canConfirm below).
local limited = ns.Gamepad.LimitedNotice()
limited.option = "autoRollBoundQuality"

module.notice = {
    limited,
    { text = L.AUTOROLL_NOTICE, description = L.AUTOROLL_NOTICE_DESC },
    {
        text = L.AUTOROLL_REFUSED,
        description = L.AUTOROLL_REFUSED_DESC,
        shown = function()
            return refused
        end,
    },
}

-- Each rule's option and its name, which chat gives as the reason for a roll.
local RULE_OPTIONS = {
    unusable = { "autoRollUnusable", L.AUTOROLL_UNUSABLE },
    lighter = { "autoRollLighter", L.AUTOROLL_LIGHTER },
    worse = { "autoRollWorse", L.AUTOROLL_WORSE },
    greens = { "autoRollGreens", L.AUTOROLL_GREENS },
    goods = { "autoRollGoods", L.AUTOROLL_GOODS },
    rest = { "autoRollRest", L.AUTOROLL_REST },
}

local function ruleOption(rule, description, extra)
    local option = extra or {}
    option.key, option.name = RULE_OPTIONS[rule][1], RULE_OPTIONS[rule][2]
    option.description = description
    option.choices = {
        { "greed", L.AUTOROLL_GREED },
        { "pass", L.AUTOROLL_PASS },
        { "off", L.AUTOROLL_OFF },
    }
    return option
end

local UNCOMMON = { 2, L.LOOTLOG_QUALITY_UNCOMMON }
local RARE = { 3, L.LOOTLOG_QUALITY_RARE }
local EPIC = { 4, L.LOOTLOG_QUALITY_EPIC }

module:AddOptions({
    ruleOption("unusable", L.AUTOROLL_UNUSABLE_DESC),
    ruleOption("lighter", L.AUTOROLL_LIGHTER_DESC),
    ruleOption("worse", L.AUTOROLL_WORSE_DESC, {
        available = function()
            return ns.Providers.Get("upgrades") ~= nil
        end,
        needs = L.SETTINGS_NEEDS_MODULE:format(L.UPGRADEARROWS_TITLE),
    }),
    ruleOption("greens", L.AUTOROLL_GREENS_DESC),
    ruleOption("goods", L.AUTOROLL_GOODS_DESC),
    ruleOption("rest", L.AUTOROLL_REST_DESC),
    {
        key = "autoRollQuality",
        name = L.AUTOROLL_QUALITY,
        description = L.AUTOROLL_QUALITY_DESC,
        section = L.AUTOROLL_SECTION_LIMITS,
        choices = { UNCOMMON, RARE, EPIC },
    },
    {
        key = "autoRollBoundQuality",
        name = L.AUTOROLL_BOUND,
        description = L.AUTOROLL_BOUND_DESC,
        section = L.AUTOROLL_SECTION_LIMITS,
        choices = { { "off", L.AUTOROLL_OFF }, UNCOMMON, RARE, EPIC },
    },
    { key = "autoRollRaids", name = L.AUTOROLL_RAIDS, description = L.AUTOROLL_RAIDS_DESC,
        section = L.AUTOROLL_SECTION_LIMITS },
    {
        key = "autoRollDelay",
        name = L.AUTOROLL_DELAY,
        description = L.AUTOROLL_DELAY_DESC,
        section = L.AUTOROLL_SECTION_LIMITS,
        min = 0, max = 15, step = 1,
        format = function(seconds)
            if seconds == 0 then
                return L.AUTOROLL_NOW
            end
            return ns.Text.Seconds(seconds)
        end,
    },
    ns.Keys.Option("autoRollSkipKey", { name = L.SKIP_KEY, description = L.AUTOROLL_KEY_DESC,
        section = L.AUTOROLL_SECTION_LIMITS }),
    ns.ChatOption({ key = "autoRollChat", description = L.AUTOROLL_CHAT_DESC,
        section = L.SECTION_CHAT }),
    { key = "autoRollLog", name = L.AUTOROLL_LOG, description = L.AUTOROLL_LOG_DESC, debug = true,
        debugSection = L.DEBUG_SECTION_LOGGING },
})

-- The line a roll says in chat: what was rolled on the item, and the rule that said so.
local LINES = {
    [internal.PASS] = L.AUTOROLL_LINE_PASS,
    [internal.GREED] = L.AUTOROLL_LINE_GREED,
    [internal.TRANSMOG] = L.AUTOROLL_LINE_TRANSMOG,
}
local function rolledText(rollType, rule, link)
    return format(LINES[rollType], link, RULE_OPTIONS[rule][2])
end

-- The options as AutoRollRules.lua reads them. A rule whose option is greyed out is off.
local function readRules(db)
    local rules = {
        quality = db.autoRollQuality,
        boundQuality = db.autoRollBoundQuality,
        notInRaids = db.autoRollRaids,
    }
    for rule, option in pairs(RULE_OPTIONS) do
        rules[rule] = db[option[1]]
    end
    if not ns.Providers.Get("upgrades") then
        rules.worse = "off"
    end
    return rules
end

-- The Settings page's example: the roll the first rule that's on would make, on a made-up item it
-- covers, once the client has the item.
function module:example()
    local rules, ITEM = readRules(self.db), ns.Previews.ITEM
    local items = { lighter = ITEM.boots, goods = ITEM.lockbox }
    for _, rule in ipairs(internal.RULES) do
        local action = rules[rule.key]
        if action ~= "off" then
            local link = ns.Previews.ItemLink(items[rule.key] or ITEM.green)
            local rollType = action == "pass" and internal.PASS or internal.GREED
            return link and rolledText(rollType, rule.key, link) or nil
        end
    end
    return nil
end

-- What it did or didn't do with a roll, for finding out why (the Debug page's Logging).
local WHY = {
    key = L.AUTOROLL_LOG_KEY, raid = L.AUTOROLL_LOG_RAID, unknown = L.AUTOROLL_LOG_UNKNOWN,
    quest = L.AUTOROLL_LOG_QUEST, norule = L.AUTOROLL_LOG_NORULE, quality = L.AUTOROLL_LOG_QUALITY,
    bound = L.AUTOROLL_LOG_BOUND, button = L.AUTOROLL_LOG_BUTTON, confirm = L.AUTOROLL_LOG_CONFIRM,
    player = L.AUTOROLL_LOG_PLAYER, refused = L.AUTOROLL_LOG_REFUSED,
}
local function log(rollID, why, item)
    if not module.db.autoRollLog then
        return
    end
    local rule = RULE_OPTIONS[why]
    local facts = item and format(L.AUTOROLL_LOG_FACTS, item.link, tostring(item.quality),
        tostring(item.bindOnPickUp), tostring(item.canGreed), tostring(item.canTransmog),
        tostring(item.never), tostring(item.lighter), tostring(item.worse), tostring(item.goods)) or ""
    ns.Print(format(L.AUTOROLL_LOG_LINE, rollID, rule and rule[2] or WHY[why] or why, facts))
end

-- A flag from the game as true or false, or nil when it can't be read.
local function flag(value)
    if not ns.IsReadable(value) then
        return nil
    end
    return value and true or false
end

-- What a trinket or relic is worth is mostly its effect, which stat weights can't price.
local UNSCORED = { INVTYPE_TRINKET = true, INVTYPE_RELIC = true }

-- Whether Upgrade Arrows, while it's on, scores a piece of gear below what the character wears. Nil
-- while an item it compares isn't loaded.
local function isWorse(link, equipLoc)
    local upgrades = ns.Providers.Get("upgrades")
    if not upgrades or not upgrades.Profile() or UNSCORED[equipLoc] then
        return false
    end
    local result = upgrades.Evaluate(link)
    if result == nil then
        return nil
    end
    return result ~= false and result.downgrade == true
end

-- Whether a recipe is for others: a profession the character hasn't, or another class's book. Nil
-- while a book's tooltip isn't loaded.
local function isForeign(link, classID, subclassID)
    if subclassID == 0 then -- Enum.ItemRecipeSubclass.Book
        return Equipment.NeverUse(link, classID, subclassID)
    end
    return ns.Professions.IsForeignRecipe(subclassID)
end

-- The roll and its item as AutoRollRules.lua reads them, or nil while the client hasn't loaded
-- the item (GET_ITEM_INFO_RECEIVED follows).
local function readRoll(rollID, rules)
    local _, _, _, quality, bindOnPickUp, _, canGreed, _, _, _, _, _, canTransmog = GetLootRollItemInfo(rollID)
    local link = GetLootRollItemLink(rollID)
    if not ns.IsText(link, true) then
        return nil
    end
    local name, _, _, _, _, _, _, _, equipLoc, _, _, classID, subclassID = C_Item.GetItemInfo(link)
    if not name then
        return nil
    end
    local gear = (classID == Equipment.WEAPON or classID == Equipment.ARMOR)
        and ns.IsText(equipLoc, true) and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE"
    local item = {
        link = link,
        bindOnPickUp = flag(bindOnPickUp),
        canGreed = flag(canGreed),
        canTransmog = flag(canTransmog),
        quality = ns.IsNumber(quality) and quality or nil,
        gear = gear,
        quest = classID == internal.QUEST,
        bindsOnEquip = Equipment.BindsOnEquip(link) == true,
    }
    if gear then
        item.never = Equipment.NeverUse(link, classID, subclassID)
        item.lighter = Equipment.IsLighterArmor(equipLoc, classID, subclassID, Equipment.HeaviestArmor())
        item.worse = rules.worse ~= "off" and isWorse(link, equipLoc) -- asked only when it's needed
    else
        local boxes = ns.TableData and ns.TableData.lockboxSkills
        local itemID = C_Item.GetItemInfoInstant(link)
        item.goods = internal.IsGoods(classID, classID == internal.RECIPE and isForeign(link, classID, subclassID),
            boxes ~= nil and itemID ~= nil and boxes[itemID] ~= nil)
    end
    return item
end

-- The rolls not settled yet: rollID -> { due, inRaid, skip }, `due` when its wait ends (GetTime). A
-- roll stays here while it waits for that, or for its item to load.
local waiting = {}
local rolling -- the roll being made here right now, whose events aren't the player's doing
local timer = ns.Frames.Timer(module)
local settle

-- Rolls of ours on bind on pickup items, by rollID the roll made, whose question the game hasn't
-- asked yet. Not cleared by CANCEL_LOOT_ROLL, which might come before the question (not known on
-- Forever), but as a new roll takes the ID.
local confirming = {}

-- Whether the game's question about such a roll can be answered here. Not with the controller
-- interface on, where its popup can't be closed for the player (ns.ClosePopup).
local function canConfirm()
    return ConfirmLootRoll ~= nil and ns.HasEvent("CONFIRM_LOOT_ROLL") and not ns.Gamepad.On()
end

-- Rolls on `rollID` as the rules say, with the state it opened in. False while something about its
-- item isn't loaded yet.
local function try(rollID, state)
    local rules = readRules(module.db)
    local item = readRoll(rollID, rules)
    if not item then
        return false
    end
    state.canConfirm = canConfirm()
    state.skip = state.skip or ns.Keys.IsDown(module.db.autoRollSkipKey)
    local rollType, why = internal.Decide(item, rules, state)
    if why == "wait" then
        return false
    end
    log(rollID, why, item)
    if rollType then
        ns.Errors.Note(NOTE)
        -- Before the call, in case the game asks inside it.
        confirming[rollID] = item.bindOnPickUp and rollType ~= internal.PASS and rollType or nil
        rolling = rollID
        RollOnLoot(rollID, rollType)
        rolling = nil
        if not refused then
            module:Print(rolledText(rollType, why, item.link))
        end
    end
    return true
end

local function onItemInfo()
    settle()
end

-- Tries every roll whose wait is over, and comes back when the next one's is, or as item data
-- arrives while one lacks it.
function settle()
    local now, soonest, loading = GetTime(), nil, false
    for rollID, state in pairs(waiting) do
        if state.due > now then
            soonest = (not soonest or state.due < soonest) and state.due or soonest
        elseif refused or try(rollID, state) then
            waiting[rollID] = nil
        else
            loading = true
        end
    end
    if soonest then
        timer:Start(max(soonest - now, 0.05), settle)
    else
        timer:Cancel()
    end
    if loading then
        module:On("GET_ITEM_INFO_RECEIVED", onItemInfo)
    else
        module:Off("GET_ITEM_INFO_RECEIVED", onItemInfo)
    end
end

-- Leaves a roll that's waiting to the player: they picked something (RollOnLoot, hooked, so a Need the
-- game then asks about counts too), or it closed.
local function drop(rollID)
    if ns.IsNumber(rollID) and rollID ~= rolling and waiting[rollID] then
        waiting[rollID] = nil
        log(rollID, "player")
        settle()
    end
end

local function onStart(_, rollID)
    if not ns.IsNumber(rollID) then
        return
    end
    confirming[rollID] = nil
    if refused then
        log(rollID, "refused")
        return
    end
    waiting[rollID] = {
        due = GetTime() + module.db.autoRollDelay,
        inRaid = ns.IsTrue(IsInRaid()),
        skip = ns.Keys.IsDown(module.db.autoRollSkipKey),
    }
    settle()
end

-- The game's question about a roll made here is answered. One about any other roll is the player's
-- (or Auto Confirm Rolls').
local function onConfirm(_, rollID, rollType)
    local ours = ns.IsNumber(rollID) and confirming[rollID]
    if not ours then
        return
    end
    confirming[rollID] = nil
    if not refused and ns.IsNumber(rollType) and rollType == ours then
        ns.Errors.Note(NOTE)
        if ns.Loot.ConfirmRoll(rollID, rollType) and not refused then
            ns.ClosePopup("CONFIRM_LOOT_ROLL")
        end
    end
end

local function onCancel(_, rollID)
    drop(rollID)
end

local function onCancelAll()
    wipe(waiting)
    settle()
end

local function onRefused(_, addon)
    if not refused and ns.Errors.Refused(addon, NOTE) then
        refused = true
        onCancelAll()
        ns.RefreshSetting(module.name)
    end
end

function module:OnEnable()
    self:Hook("RollOnLoot", drop) -- not run by the call above, which is to the game's own function
    self:On("START_LOOT_ROLL", onStart)
    self:On("CANCEL_LOOT_ROLL", onCancel)
    if ns.HasEvent("CANCEL_ALL_LOOT_ROLLS") then
        self:On("CANCEL_ALL_LOOT_ROLLS", onCancelAll)
    end
    if ns.HasEvent("CONFIRM_LOOT_ROLL") then
        self:On("CONFIRM_LOOT_ROLL", onConfirm)
    end
    self:On("ADDON_ACTION_BLOCKED", onRefused)
    self:On("ADDON_ACTION_FORBIDDEN", onRefused)
end

function module:OnDisable()
    wipe(confirming)
    wipe(waiting)
end
