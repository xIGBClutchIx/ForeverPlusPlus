-- Item Count's rules: the count's text, and how many of an item the player's other characters
-- hold, from the bags and bank kept for each. Only plain values in and out, with no calls to the
-- game, so the offline tests run them; ItemCount.lua reads the game and hands them here.
local _, ns = ...

local pairs, ipairs, type = pairs, ipairs, type
local format, match, sort, tconcat = string.format, string.match, table.sort, table.concat
local GRAY_FONT_COLOR = GRAY_FONT_COLOR

local L = ns.L

local internal = ns.modules.ItemTooltips.internal.itemCount

-- Other characters with a line of their own on a tooltip; any more share one line after them.
internal.MAX_LINES = 10

---A character's key in what's kept: "Realm-Name". The bank's counts were kept by it before the
---other characters' were, so both use it.
---@param realm string?
---@param name string?
---@return string
function internal.Key(realm, name)
    return format("%s-%s", realm or "", name or "")
end

---The realm and name in a key. A name has no "-", a realm may.
---@param key string
---@return string? realm
---@return string? name
function internal.Split(key)
    return match(key, "^(.*)%-([^%-]*)$")
end

---One place's count: with its icon (`mark`, Blizzard's art as text), else in words.
---@param place string "bags" or "bank"
---@param count number
---@param mark string? the place's icon, nil for words
---@return string
function internal.Place(place, count, mark)
    if mark then
        return format(L.ITEMCOUNT_ICON_COUNT, mark, count)
    end
    return format(place == "bags" and L.ITEMCOUNT_IN_BAGS or L.ITEMCOUNT_IN_BANK, count)
end

---"45 (bag 30  bank 15)": the total, then where they are in gray. With all of them in one place,
---just that place and its count. Nil for none.
---@param bags number
---@param bank number
---@param marks table? { bags = icon, bank = icon }, or nil for words
---@return string?
function internal.CountText(bags, bank, marks)
    local total = bags + bank
    if total <= 0 then
        return nil
    end
    marks = marks or {}
    if bags > 0 and bank > 0 then
        local where = tconcat({ internal.Place("bags", bags, marks.bags), internal.Place("bank", bank, marks.bank) },
            L.ITEMCOUNT_SEPARATOR)
        return format(L.ITEMCOUNT_TOTAL, total, GRAY_FONT_COLOR:WrapTextInColorCode(format(L.ITEMCOUNT_WHERE, where)))
    end
    local place = bags > 0 and "bags" or "bank"
    return internal.Place(place, total, marks[place])
end

-- A count kept for a character, or 0 for none or anything that isn't one.
local function kept(t, key, id)
    local counts = t and t[key]
    local count = type(counts) == "table" and counts[id]
    return type(count) == "number" and count > 0 and count or 0
end

---The player's other characters on `realm` that hold item `id`, in their bags (`bags`) or bank
---(`banks`, nil to leave the bank out), each kept by key: { key, name, bags, bank, total }, the
---most first, then by name.
---@param id number
---@param realm string
---@param own string this character's key, left out
---@param bags table<string, table<number, number>>
---@param banks table<string, table<number, number>>?
---@return table[]
function internal.Others(id, realm, own, bags, banks)
    local list, seen = {}, {}
    local function add(key)
        if seen[key] or key == own or type(key) ~= "string" then
            return
        end
        seen[key] = true
        local where, name = internal.Split(key)
        if where ~= realm or not name or name == "" then
            return
        end
        local inBags, inBank = kept(bags, key, id), kept(banks, key, id)
        if inBags + inBank > 0 then
            list[#list + 1] = { key = key, name = name, bags = inBags, bank = inBank, total = inBags + inBank }
        end
    end
    for key in pairs(bags or {}) do
        add(key)
    end
    for key in pairs(banks or {}) do
        add(key)
    end
    sort(list, function(a, b)
        if a.total ~= b.total then
            return a.total > b.total
        end
        return a.name < b.name
    end)
    return list
end

---The characters the account knows (Lib/Profiles.lua's list), by key, each with its class token,
---or false when it isn't known.
---@param characters table[] { name, realm, class }
---@return table<string, string|false>
function internal.Index(characters)
    local index = {}
    for _, character in pairs(characters or {}) do
        if type(character.name) == "string" and type(character.realm) == "string" then
            index[internal.Key(character.realm, character.name)] = type(character.class) == "string"
                and character.class or false
        end
    end
    return index
end

---Forgets what's kept in each of `tables` for a character the account no longer knows: one
---forgotten on the Profiles page. Nothing goes while `known` doesn't hold this character (`own`),
---since then the list isn't there to go by.
---@param tables table[] tables kept by key
---@param known table<string, any> Index's
---@param own string
---@return number dropped
function internal.Prune(tables, known, own)
    if known[own] == nil then
        return 0
    end
    local dropped = 0
    for _, t in pairs(tables) do
        for key in pairs(t) do
            if known[key] == nil and key ~= own then
                t[key] = nil
                dropped = dropped + 1
            end
        end
    end
    return dropped
end

---The lines for the other characters: { label, text } each, a line per character up to
---MAX_LINES, its name in its class's color (`color(class)` gives the color, or nil for none), and
---after them one line for the rest, how many and their total.
---@param list table[] Others'
---@param classes table<string, string|false> Index's
---@param marks table? as CountText's
---@param color fun(class: string): table? a color with WrapTextInColorCode
---@return table[]
function internal.Lines(list, classes, marks, color)
    local lines, more, rest = {}, 0, 0
    for _, entry in ipairs(list) do
        if #lines < internal.MAX_LINES then
            local class = classes and classes[entry.key]
            local paint = class and color and color(class)
            local name = paint and paint:WrapTextInColorCode(entry.name) or entry.name
            lines[#lines + 1] = { name, internal.CountText(entry.bags, entry.bank, marks) }
        else
            more, rest = more + 1, rest + entry.total
        end
    end
    if more > 0 then
        lines[#lines + 1] = { format(ns.Text.Plural(L.ITEMCOUNT_MORE, more), more), format("%d", rest) }
    end
    return lines
end
