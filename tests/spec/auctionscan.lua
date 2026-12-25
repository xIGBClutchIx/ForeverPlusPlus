-- Auction Prices' scan (Modules/Items/AuctionHouse/Scan.lua): which updates of the browse results
-- are read whole and which only take one searched item's price, on the real Core and Lib/Prices.lua
-- against a stand-in auction house whose answers the spec sends by hand.
local T = ...
local c, eq, same = T.Core(), T.eq, T.same
local ns = c.ns
local START = 1700000000
local now = 0
GetTime = function() return now end
wipe = function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end
time = function() return START + now end

local rows, full, reads = {}, true, 0 -- the client's browse results
local listings = {} -- [itemID] = that item's own search results
local allIn = true -- every one of an item's results has come
local sent = 0
local hooks = {}
local function send() sent = sent + 1 end
C_AuctionHouse = {
    GetBrowseResults = function() reads = reads + 1 return rows end,
    HasFullBrowseResults = function() return full end,
    SendBrowseQuery = send, RequestMoreBrowseResults = send, SearchForItemKeys = send, SearchForFavorites = send,
    IsThrottledMessageSystemReady = function() return true end,
    GetNumCommoditySearchResults = function(id) return #(listings[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, i) return listings[id][i] end,
    GetNumItemSearchResults = function(key) return #(listings[key.itemID] or {}) end,
    GetItemSearchResultInfo = function(key, i) return listings[key.itemID][i] end,
    HasFullItemSearchResults = function() return allIn end,
}

T.load("Locales/enUS/Items", ns)
T.load("Lib/Prices", ns)
ns.ChatOption = ns.ChatOption or function() end
local module = ns.NewModule("AuctionHouse", "items", { enabled = true, scanOnOpen = false, scanInterval = 15 })
function module:Hook(object, name, fn)
    if hooks[name] then
        return
    end
    hooks[name] = true
    local original = object[name]
    object[name] = function(...)
        original(...)
        fn(...)
    end
end
local house = { scannedAt = 0, items = {} }
module.internal = { auction = { part = module, House = function() return house end, NameSoon = function() end } }
local scan -- /fpp scan
local addCommand = ns.AddCommand
function ns.AddCommand(name, usage, text, fn, ...)
    scan = name == "scan" and fn or scan
    return addCommand(name, usage, text, fn, ...)
end
T.load("Modules/Items/AuctionHouse/Scan", ns)
local auction = module.internal.auction
function module:OnEnable()
    ns.Prices.SetSource({ learn = function(id, copper) house.items[id] = ns.Prices.Pack(copper, time()) end })
    auction.EnableScan()
end
function module:OnDisable() auction.DisableScan() end
c.Login()

local UPDATED, ADDED = "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
local COMMODITY, ITEM = "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED"
local function key(id, level, suffix) return { itemID = id, itemLevel = level or 0, itemSuffix = suffix or 0 } end
local function row(id, price, level) return { itemKey = key(id, level), minPrice = price, totalQuantity = 1 } end
local function wait(seconds)
    now = now + seconds
    c.wait(seconds)
end
local function price(id) return (ns.Prices.Unpack(house.items[id])) end
local function age(id) return time() - select(2, ns.Prices.Unpack(house.items[id])) end
-- The player's browse, answered on its own with these rows.
local function browse(list)
    rows = list
    C_AuctionHouse.SendBrowseQuery({})
    c.fire(UPDATED)
    wait(1)
    reads = 0
end
-- Reads of the browse results since the last ask, once everything has settled.
local function readSince()
    wait(1)
    local n = reads
    reads = 0
    return n
end

-- A search for one item, the update after its answer and before it.
browse({ row(1, 100), row(2, 200), row(3, 300) })
same({ price(1), price(2), price(3) }, { 100, 200, 300 }, "scan: a browse's prices are kept")
wait(600)
for _, first in ipairs({ true, false }) do
    listings[2] = { { unitPrice = first and 150 or 250 }, { unitPrice = 260 } }
    if first then c.fire(COMMODITY, 2) end
    c.fire(UPDATED)
    if not first then
        wait(0.1)
        c.fire(COMMODITY, 2)
    end
    eq(readSince(), 0, "scan: an item's search doesn't read the house again")
    eq(price(2), first and 150 or 250, "scan: it keeps the searched item's price, lower or higher")
end
eq(age(2) < 60, true, "scan: the searched item was seen now")
eq(age(1) >= 600, true, "scan: the others keep the time they were seen")

-- Gear: the search for every one of an item settles its price, one level's or suffix's doesn't.
listings[1] = { { buyoutAmount = 90 }, { bidAmount = 5 }, { buyoutAmount = 80 } }
c.fire(ITEM, key(1))
c.fire(UPDATED)
eq(readSince(), 0, "scan: a gear item's own search")
eq(price(1), 80, "scan: the lowest buyout, a bid no price")
rows = { row(1, 500, 20), row(1, 400, 25), row(2, 200), row(3, 300) }
listings[1] = { { buyoutAmount = 500 } }
c.fire(ITEM, key(1, 20))
c.fire(UPDATED)
eq(readSince(), 1, "scan: one item level's search reads the browse results")
eq(price(1), 400, "scan: and keeps the lowest of the item's levels")

-- Anything that doesn't settle the item's price is read whole.
rows = { row(3, 310) }
local function unsettled(why)
    c.fire(ITEM, key(3))
    c.fire(UPDATED)
    eq(readSince(), 1, "scan: read whole: " .. why)
    eq(price(3), 310, "scan: price from the browse results: " .. why)
end
listings[3] = nil
unsettled("no results")
listings[3] = { { bidAmount = 5 } }
unsettled("only bids")
listings[3], allIn = { { buyoutAmount = 900 } }, false
unsettled("results not all in")
allIn = true
c.fire(UPDATED)
eq(readSince(), 1, "scan: read whole: an update with no item search")

-- A browse's answer is read whatever comes with it.
listings[2] = { { unitPrice = 250 } }
rows = { row(3, 320) }
for _, name in ipairs({ "SendBrowseQuery", "SearchForItemKeys", "SearchForFavorites", "RequestMoreBrowseResults" }) do
    C_AuctionHouse[name]()
    c.fire(COMMODITY, 2)
    c.fire(UPDATED)
    eq(reads, 1, "scan: read at once: " .. name)
    c.fire(UPDATED)
    eq(readSince() >= 2, true, "scan: which of two updates was the browse's isn't known: " .. name)
    c.fire(UPDATED)
    readSince()
end
C_AuctionHouse.SendBrowseQuery({})
c.fire(COMMODITY, 2)
c.fire(UPDATED) -- the item's, before the browse's own answer
wait(1)
rows, reads = { row(3, 330) }, 0
c.fire(COMMODITY, 2)
c.fire(UPDATED)
eq(readSince(), 1, "scan: a browse's answer still due after an item's")
eq(price(3), 330, "scan: its price kept")

-- An empty reply first, then the same search again with rows (Waylaid Crates' search).
browse({ { itemKey = key(3), minPrice = 0, totalQuantity = 0 } })
eq(price(3), 330, "scan: an empty row keeps the old price")
browse({ row(3, 340) })
eq(price(3), 340, "scan: the search sent again is read")

-- More rows added to a list whose update was an item's.
browse({ row(1, 100) })
c.fire(COMMODITY, 2)
c.fire(UPDATED)
readSince()
c.fire(ADDED, { row(1, 70, 30), row(3, 350) })
same({ price(1), price(3) }, { 70, 350 }, "scan: a page added after it")

-- Off with an update waiting, then on with the house open: a search may be out already.
c.fire(UPDATED)
ns.SetEnabled("AuctionHouse", false)
eq(readSince(), 0, "scan: nothing read once off")
ns.SetEnabled("AuctionHouse", true)
c.fire(COMMODITY, 2)
c.fire(UPDATED)
eq(readSince(), 1, "scan: the first update after turning on is read")

-- Closing the house settles what waits.
browse({ row(1, 100) })
rows = { row(1, 110) }
c.fire(UPDATED)
c.fire("AUCTION_HOUSE_CLOSED")
eq(price(1), 110, "scan: an update just before closing isn't lost")

-- A browse's answer still waiting as the next search goes out is read before it's replaced.
C_AuctionHouse.SendBrowseQuery({})
c.fire(COMMODITY, 2)
c.fire(UPDATED)
rows = { row(3, 360) }
c.fire(UPDATED)
C_AuctionHouse.SendBrowseQuery({})
rows = { row(1, 120) }
c.fire(UPDATED)
wait(1)
same({ price(1), price(3) }, { 120, 360 }, "scan: two browses' answers close together")

-- A page asked for before a search doesn't stand for the search's own answer.
browse({ row(1, 100) })
C_AuctionHouse.SendBrowseQuery({})
c.fire(ADDED, { row(1, 90) })
rows = { row(3, 370) }
c.fire(COMMODITY, 2)
c.fire(UPDATED)
wait(1)
eq(price(3), 370, "scan: a search's answer after a late page of the last one")

-- An item's answer from before a scan asks is never taken as the scan's.
c.fire("AUCTION_HOUSE_SHOW")
browse({ row(1, 100) })
local ready = false
C_AuctionHouse.IsThrottledMessageSystemReady = function() return ready end
house.scannedAt = 0
scan()
c.fire(COMMODITY, 7) -- nothing listed
c.fire(UPDATED)
ready = true
c.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
wait(0.3)
eq(house.scannedAt, 0, "scan: a scan isn't done before it's answered")
