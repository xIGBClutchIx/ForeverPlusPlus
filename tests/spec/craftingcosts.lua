-- Crafting Costs: buying materials and selling the result are separate decisions.
local T = ...
local eq = T.eq
local offers, events, queued = {}, {}, {}
local auction = { [10] = 500, [20] = 100, [30] = 1000 }
local shift, redraw = false, false
local ns, env, broken = T.Whole(function(e)
    e.IsShiftKeyDown = function() return shift end
    e.UIParent = { CreateFontString = function()
        return { Hide = function() end, SetText = function() end, GetStringWidth = function() return 1 end }
    end }
    e.Professions, e.ProfessionsFrame = {}, false
    e.MerchantFrame = { IsShown = function() return true end }
    e.GetMerchantNumItems = function() return #offers end
    e.GetMerchantItemID = function(i) return offers[i].id end
    e.GetMerchantItemLink = function(i) return offers[i].link end
    e.C_MerchantFrame = { GetItemInfo = function(i) return offers[i] end }
    e.C_Item = {
        GetItemInfoInstant = function(link) return tonumber(link:match("item:(%d+)")) end,
        GetItemInfo = function() return "Gear", nil, nil, nil, nil, nil, nil, nil, nil, nil, 1 end,
    }
    e.C_TradeSkillUI = { GetRecipeSchematic = function(id)
        return { outputItemID = 30, reagentSlotSchematics = {
            { required = true, reagents = { { itemID = id } }, quantityRequired = 3 },
        } }
    end }
    e.C_Timer = { NewTimer = function(_, fn)
        queued[#queued + 1] = fn
        return { Cancel = function() end }
    end }
end)
assert(#broken == 0, table.concat(broken))
local professions = ns.modules.Professions
local part, list = professions.partsByKey.crafting, professions.internal.RecipeList
local db = { vendor = {}, craftingSell = "auction", craftingSort = "profit", craftingTooltip = true }
local refreshes, providers, text = 0, {}
ns.AddOns.WhenLoaded = function() end
ns.ItemTooltip.OnPrices = function(fn) providers[fn] = true end
ns.ItemTooltip.RedrawOnShift = function(_, on) redraw = on end
ns.ItemTooltip.AddInfo = function(_, _, amount) text = amount end
ns.Money = function(copper) return tostring(copper) end
ns.Prices.SetSource({ price = function(id) return auction[id] end, inline = function() return false end })
part.On = function(_, event, fn) events[event] = fn end
list.Refresh = function() refreshes = refreshes + 1 end
professions.internal.recipes = { { [4] = 10, [5] = 77 } }
part.enabled, part.db = true, db
part:OnEnable()
local function flush()
    for _, fn in ipairs(queued) do fn() end
    queued = {}
end
local function cost()
    text = nil
    for fn in pairs(providers) do fn({}, { id = 77 }) end
    return text
end
local function first()
    return list.order()({ recipeID = 10, learned = true }, { recipeID = 20, learned = true })
end
eq(cost(), "1500", "before visiting a vendor, use the available auction price")
eq(first(), false, "the expensive craft sorts below the profitable one")
offers = {
    { link = "item:10", price = 250, stackCount = 5, numAvailable = -1 },
    { id = 11, price = 5, numAvailable = 1 },
    { id = 12, price = 5, numAvailable = -1, hasExtendedCost = true },
    { id = 13, price = 5, numAvailable = -1, isPurchasable = false },
    { id = 14, price = 0, numAvailable = -1 },
}
events.MERCHANT_SHOW()
events.MERCHANT_UPDATE()
flush()
eq(db.vendor[10], 50, "learn the unit cost from a link when the slot ID is missing")
for id = 11, 14 do
    eq(db.vendor[id], nil, "skip limited, barter, unavailable or free goods " .. id)
end
eq(cost(), "150", "a recipe takes three, not three packs")
eq(first(), true, "profit sorting uses the cheaper reagent, still selling the result at auction")
eq(refreshes, 1, "refresh open sorted recipes once on learning a price")
events.MERCHANT_UPDATE()
flush()
eq(refreshes, 1, "unchanged stock leaves the list alone")
auction[10] = 20
ns.Prices.Changed()
eq(cost(), "60", "cheaper auction wins")
auction[10] = nil
eq(cost(), "150", "the vendor alone can price a reagent")
offers = { { id = 10, price = 80, numAvailable = -1 } }
events.MERCHANT_UPDATE()
eq(cost(), "240", "a new quote replaces an old one")
-- A reagent slot or the button inside it, but never a bag slot.
local slot = { GetReagentSlotSchematic = function() return { quantityRequired = 3 } end }
local function quote(owner, id)
    local value
    local tip = {
        GetOwner = function() return owner end,
        AddDoubleLine = function(_, _, coins) value = coins end,
    }
    for fn in pairs(providers) do fn(tip, { id = id }) end
    return value
end
eq(professions.defaults.craftingVendorCost, false, "the extra tooltip line starts off")
eq(quote(slot, 10), nil, "off leaves the tooltip alone")
db.craftingVendorCost = true
part:OnOptionChanged("craftingVendorCost")
eq(redraw, true, "Shift redraws while the line is on")
eq(quote(slot, 10), "240c", "the vendor quote counts the required quantity")
shift = true
eq(quote({ GetParent = function() return slot end }, 10), "80c", "Shift shows one")
eq(quote({}, 10), nil, "no line outside the professions window")
eq(quote(slot, 11), nil, "no line without an eligible vendor quote")
shift = false
auction[10] = 20
eq(quote(slot, 10), "240c", "the quote is the actual vendor cost even if auction is cheaper")
eq(cost(), "60", "the display option leaves the cheaper cost in effect")
offers = { { id = 10, price = 53, stackCount = 2, numAvailable = -1 } }
events.MERCHANT_UPDATE()
eq(quote(slot, 10), "80c", "round fractional copper after multiplying by the recipe count")
part.enabled = false
eq(quote(slot, 10), nil, "disabled Crafting Costs leaves the tooltip alone")
part.enabled = true
db.craftingVendorCost = false
part:OnOptionChanged("craftingVendorCost")
eq(redraw, false, "stop requesting Shift redraws when turned off")
auction[10] = nil
env.GetMerchantItemID = false
offers = { { link = "item:10", price = 70, numAvailable = -1 } }
part:OnEnable()
eq(cost(), "210", "learn from an already open merchant when enabling without the ID API")
