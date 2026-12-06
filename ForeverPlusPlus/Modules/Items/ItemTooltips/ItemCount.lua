-- Item Tooltips' item count: how many of an item you own, just above the prices: the total,
-- then how many are in your bags and in your bank in gray, with Blizzard's bag and bank icons
-- (or words).
--
-- Bags are counted live. The bank is counted while it's open and kept per character, since the
-- bank's contents only change at the bank. Before a character has opened the bank, the client's
-- own bank count is used, which may be nothing until then.
--
-- Count Other Characters adds a line for each of the player's other characters on this realm that
-- holds the item, its name in its class's color, with the same bag and bank counts. Each
-- character's bags are kept, account-wide beside the banks, after they change (a walk of the bags
-- a second after they start changing, only while the option is on), so a character shows once it has
-- logged in with the option on. The tooltip only looks them up. A character forgotten on the
-- Profiles page is forgotten here too. Mail, the auction house, and what's worn aren't counted:
-- nothing here reads them. The rules, with no game calls, are in ItemCountRules.lua.
local _, ns = ...

local _G, pairs, ipairs, format, strfind = _G, pairs, ipairs, string.format, string.find
local C_Item, C_Container = C_Item, C_Container
local Enum = Enum
local UnitName, GetRealmName, GetFileIDFromPath = UnitName, GetRealmName, GetFileIDFromPath

local L = ns.L
local ItemTooltip = ns.ItemTooltip
local internal = ns.modules.ItemTooltips.internal.itemCount

local module = ns.modules.ItemTooltips:NewPart({
    key = "itemCount", name = L.ITEMCOUNT_TITLE, description = L.ITEMCOUNT_DESC,
    section = L.ITEMCOUNT_TITLE,
}, {
    itemCount = false,
    bank = true,
    labels = "icons", -- "icons" (Blizzard's bag and bank icons) or "words"
    others = false, -- a line for each other character on this realm that holds the item
    -- Data, not a setting: per character ("Realm-Name"), { [itemID] = count } in the bank when it
    -- was last open.
    banks = {},
    -- Data, not a setting: per character ("Realm-Name"), { [itemID] = count } in the bags after
    -- they last changed, kept while Count Other Characters is on.
    bags = {},
})

module:AddOptions({
    { key = "bank", name = L.ITEMCOUNT_BANK, description = L.ITEMCOUNT_BANK_DESC },
    { key = "others", name = L.ITEMCOUNT_OTHERS, description = L.ITEMCOUNT_OTHERS_DESC, added = "2.0.0" },
    {
        key = "labels", name = L.ITEMCOUNT_LABELS, description = L.ITEMCOUNT_LABELS_DESC,
        choices = { { "icons", L.ITEMCOUNT_LABELS_ICONS }, { "words", L.ITEMCOUNT_LABELS_WORDS } },
    },
})

module.notice = {
    text = L.ITEMCOUNT_OTHERS_NOTICE, description = L.ITEMCOUNT_OTHERS_NOTICE_DESC, option = "others",
}

-- Icons ----------------------------------------------------------------------------------------
-- Blizzard's own art at the text's height: an atlas when the client has it, else a texture file
-- the client has, else none (and the words show instead).

local function iconMarkup(atlas, file)
    if ns.Frames.HasAtlas(atlas) then
        return format("|A:%s:0:0|a", atlas)
    end
    if not GetFileIDFromPath or GetFileIDFromPath(file) then
        return format("|T%s:0|t", file)
    end
end

local icons -- { bags = markup|false, bank = markup|false }, found once

-- The places' icons as the Labels option has them, or nil for words.
local function marks(db)
    if db.labels ~= "icons" then
        return nil
    end
    if not icons then
        icons = {
            bags = iconMarkup("bag-main", "Interface\\Buttons\\Button-Backpack-Up") or false,
            bank = iconMarkup("Banker", "Interface\\Minimap\\Tracking\\Banker") or false,
        }
    end
    return icons
end

-- Bank -----------------------------------------------------------------------------------------

-- The bank's bag ids: every Enum.BagIndex with "Bank" in its name, except the account (warband)
-- bank, which isn't this character's. Mainline renamed these over time (Bank and BankBag_1..7,
-- then CharacterBankTab_1..6), so they're found by name instead of listed.
local bankBags

local function bankBagIDs()
    if not bankBags then
        bankBags = {}
        local index = Enum and Enum.BagIndex
        if index then
            for name, id in pairs(index) do
                if strfind(name, "[Bb]ank") and not strfind(name, "Account") then
                    bankBags[#bankBags + 1] = id
                end
            end
        else
            bankBags[1] = -1 -- BANK_CONTAINER
        end
    end
    return bankBags
end

local function characterKey()
    -- UnitName's second value is a surname on Forever, not a realm.
    return internal.Key(GetRealmName(), (UnitName("player")))
end

local bankOpen = false

-- Counts everything in the bank and keeps it for this character.
local function scanBank()
    if not (bankOpen and C_Container and C_Container.GetContainerNumSlots) then
        return
    end
    local counts = {}
    for _, bag in pairs(bankBagIDs()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and ns.IsReadable(id) then
                counts[id] = (counts[id] or 0) + (info.stackCount or 1)
            end
        end
    end
    module.db.banks[characterKey()] = counts
end

-- Many slots change at once when items move; one scan on the next frame covers them all.
local queueNext = ns.Frames.Coalesce(scanBank, nil, module)

local function queueScan()
    if bankOpen then
        queueNext()
    end
end

local function onBankOpened()
    bankOpen = true
    queueScan()
end

local function onBankClosed()
    bankOpen = false
end

-- How many are in the bank: counted live while it's open, else what was kept, else what the
-- client says (nothing kept yet for this character).
local function bankCount(id, bags)
    local kept = module.db.banks[characterKey()]
    if kept and not bankOpen then
        return kept[id] or 0
    end
    local all = C_Item.GetItemCount(id, true, false, true)
    return all and all > bags and all - bags or 0
end

-- Other characters -------------------------------------------------------------------------------

-- Counts everything in this character's bags (the reagent bag too, as the client's count has it)
-- and keeps it.
local function scanBags()
    if not module.db.others then
        return
    end
    local counts = {}
    ns.Bags.Each(function(_, _, info)
        local id = info and info.itemID
        if id and ns.IsReadable(id) then
            counts[id] = (counts[id] or 0) + (info.stackCount or 1)
        end
    end, true)
    module.db.bags[characterKey()] = counts
end

-- Bags change in bursts (looting, sorting, a vendor): one walk a second after the first change.
local queueBags = ns.Frames.Coalesce(scanBags, 1, module)

module:OnWhile("others", { BAG_UPDATE_DELAYED = queueBags })

local classes = {} -- the characters the account knows, by key: their class token, or false

-- Reads the account's characters again, and forgets the bags and banks of any no longer there.
local function learnCharacters()
    if not module.enabled then
        return
    end
    classes = internal.Index(ns.Profiles.Characters())
    internal.Prune({ module.db.bags, module.db.banks }, classes, characterKey())
end

local listening = false -- on Lib/Profiles.lua's changes, which can't be taken away

-- Tooltip --------------------------------------------------------------------------------------

-- "Owned: 45 (bag 30  bank 15)": the total in white, where they are in gray. With all of them in
-- one place, just that place and its count. With Count Other Characters, a line after it for each
-- other character with some, in the same words, looked up in what was kept.
local function addCount(tooltip, data)
    local id = module.enabled and ItemTooltip.ItemID(data)
    if not (id and C_Item.GetItemCount) then
        return
    end
    local db = module.db
    local bags = C_Item.GetItemCount(id) or 0
    local bank = db.bank and bankCount(id, bags) or 0
    local text = internal.CountText(bags, bank, marks(db))
    if text then
        ItemTooltip.AddInfo(tooltip, L.ITEMCOUNT_LINE, text, db.align, "white")
    end
    if not db.others then
        return
    end
    local others = internal.Others(id, GetRealmName() or "", characterKey(), db.bags, db.bank and db.banks or nil)
    for _, line in ipairs(internal.Lines(others, classes, marks(db), ns.Colors.ClassToken)) do
        ItemTooltip.AddInfo(tooltip, line[1], line[2], db.align, "white")
    end
end

local events = {
    BANKFRAME_OPENED = onBankOpened,
    BANKFRAME_CLOSED = onBankClosed,
    BAG_UPDATE_DELAYED = queueScan,
}
-- The bank's own slots (not its bags) say so with these, where the client still has them.
for _, event in pairs({ "PLAYERBANKSLOTS_CHANGED", "PLAYERREAGENTBANKSLOTS_CHANGED" }) do
    events[event] = queueScan
end

function module:OnEnable()
    for event, fn in pairs(events) do
        if ns.HasEvent(event) then
            self:On(event, fn)
        end
    end
    -- Turned on at the bank: count it now. Probe: BankFrame is Blizzard's bank window.
    local bankFrame = _G.BankFrame
    bankOpen = bankFrame and bankFrame:IsShown() or false
    queueScan()
    if not listening then
        listening = true
        ns.Profiles.OnChanged(learnCharacters)
    end
    learnCharacters()
    queueBags()
    -- The hook can't be removed; addCount checks the part is on instead.
    ItemTooltip.OnInfo(addCount, module)
end

function module:OnOptionChanged(key)
    if key == "others" then
        queueBags()
    end
end

function module:OnDisable()
    bankOpen = false
end
