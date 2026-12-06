-- Item Count's rules: the count's text, the other characters' counts of an item from the bags and
-- banks kept for each, forgetting a character the account no longer knows, and their lines. The
-- module's own rules file is loaded onto a stand-in module, so these are its real rules.
local T = ...
local ns, eq, same = T.ns, T.eq, T.same

-- A color as Blizzard's ColorMixin wraps text, written so a check can read it.
local function color(name)
    return { WrapTextInColorCode = function(_, text) return "<" .. name .. ">" .. text .. "</" .. name .. ">" end }
end
T.env.GRAY_FONT_COLOR = color("gray")
T.load("Locales/enUS/Items")
local L = ns.L

local internal = {}
ns.modules = { ItemTooltips = { internal = { itemCount = internal } } }
T.load("Modules/Items/ItemTooltips/ItemCountRules", ns)

-- Keys ------------------------------------------------------------------------------------------

eq(internal.Key("Classic Beta PvE", "Thorin"), "Classic Beta PvE-Thorin", "key: realm, then name")
eq(internal.Key(nil, nil), "-", "key: nothing known")
local realm, name = internal.Split("Classic Beta PvE-Thorin")
eq(realm, "Classic Beta PvE", "split: the realm")
eq(name, "Thorin", "split: the name")
realm, name = internal.Split("Old-Realm-Name-Thorin")
eq(realm, "Old-Realm-Name", "split: a realm with dashes keeps them")
eq(name, "Thorin", "split: the name after the last dash")
eq(internal.Split("NoDash"), nil, "split: not a key")

-- The count's text ------------------------------------------------------------------------------

local count = internal.CountText
eq(count(0, 0), nil, "count: none is no line")
eq(count(30, 0), "30 in bags", "count: bags alone, in words")
eq(count(0, 15), "15 in bank", "count: bank alone, in words")
eq(count(30, 15), "45 <gray>(30 in bags  15 in bank)</gray>", "count: both, the total and where in gray")
local marks = { bags = "[bag]", bank = "[bank]" }
eq(count(30, 15, marks), "45 <gray>([bag] 30  [bank] 15)</gray>", "count: both, with icons")
eq(count(7, 0, marks), "[bag] 7", "count: bags alone, with its icon")
eq(count(0, 7, { bags = false, bank = false }), "7 in bank", "count: an icon the client lacks is words")

-- Other characters ------------------------------------------------------------------------------

local R = "Classic Beta PvE"
local ME = R .. "-Me"
local bags = {
    [ME] = { [2589] = 40 },
    [R .. "-Alt"] = { [2589] = 5, [2447] = 3 },
    [R .. "-Banker"] = { [2447] = 1 },
    ["Other Realm-Faraway"] = { [2589] = 99 },
    [R .. "-Broken"] = { [2589] = "lots" },
    [R .. "-Odd"] = "not a table",
}
local banks = {
    [ME] = { [2589] = 10 },
    [R .. "-Alt"] = { [2589] = 20 },
    [R .. "-Banker"] = { [2589] = 200 },
    [R .. "-BankOnly"] = { [2589] = 25 },
}

local list = internal.Others(2589, R, ME, bags, banks)
same(list, {
    { key = R .. "-Banker", name = "Banker", bags = 0, bank = 200, total = 200 },
    { key = R .. "-Alt", name = "Alt", bags = 5, bank = 20, total = 25 },
    { key = R .. "-BankOnly", name = "BankOnly", bags = 0, bank = 25, total = 25 },
}, "others: this realm's other characters with some, the most first, then by name")

list = internal.Others(2589, R, ME, bags, nil)
same(list, { { key = R .. "-Alt", name = "Alt", bags = 5, bank = 0, total = 5 } },
    "others: without the bank, only the bags count")

eq(#internal.Others(2589, "Other Realm", ME, bags, banks), 1, "others: another realm's own characters")
eq(#internal.Others(12345, R, ME, bags, banks), 0, "others: an item nobody has")
eq(#internal.Others(2589, R, ME, {}, {}), 0, "others: nothing kept")

-- Knowing and forgetting characters -------------------------------------------------------------

local known = internal.Index({
    { name = "Me", realm = R, class = "MAGE" },
    { name = "Alt", realm = R, class = "WARRIOR" },
    { name = "Banker", realm = R },
    { name = 5, realm = R },
})
same(known, { [ME] = "MAGE", [R .. "-Alt"] = "WARRIOR", [R .. "-Banker"] = false },
    "index: each character by key, with its class or false")

local keptBags = { [ME] = {}, [R .. "-Alt"] = {}, [R .. "-Gone"] = {} }
local keptBanks = { [R .. "-Banker"] = {}, [R .. "-Deleted"] = {} }
eq(internal.Prune({ keptBags, keptBanks }, known, ME), 2, "prune: two characters forgotten")
same(keptBags, { [ME] = {}, [R .. "-Alt"] = {} }, "prune: the bags of known characters stay")
same(keptBanks, { [R .. "-Banker"] = {} }, "prune: the banks of known characters stay")

local untouched = { [R .. "-Alt"] = {}, [R .. "-Gone"] = {} }
eq(internal.Prune({ untouched }, {}, ME), 0, "prune: nothing while the list doesn't hold this character")
eq(untouched[R .. "-Gone"] ~= nil, true, "prune: so nothing is lost before the list is there")

-- Lines ------------------------------------------------------------------------------------------

local function classColor(class)
    return class == "WARRIOR" and color("warrior") or nil
end
list = internal.Others(2589, R, ME, bags, banks)
same(internal.Lines(list, known, nil, classColor), {
    { "Banker", "200 in bank" },
    { "<warrior>Alt</warrior>", "25 <gray>(5 in bags  20 in bank)</gray>" },
    { "BankOnly", "25 in bank" },
}, "lines: a name in its class's color where known, and its count")

local many = {}
for i = 1, internal.MAX_LINES + 3 do
    many[i] = { key = R .. "-C" .. i, name = "C" .. i, bags = 2, bank = 0, total = 2 }
end
local lines = internal.Lines(many, {}, nil, classColor)
eq(#lines, internal.MAX_LINES + 1, "lines: at most MAX_LINES characters, and one for the rest")
same(lines[#lines], { "3 more characters", "6" }, "lines: the rest, how many and their total")
lines = internal.Lines({ many[1], many[2], many[3], many[4], many[5], many[6], many[7], many[8], many[9],
    many[10], many[11] }, {}, nil, classColor)
same(lines[#lines], { "1 more character", "2" }, "lines: one more is said as one")
same(internal.Lines({}, {}, nil, classColor), {}, "lines: none for nobody")
