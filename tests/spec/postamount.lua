-- Quick Post's amounts: how many of an item can go up, what a plain click posts, and the amount its
-- Post Some popup holds as the player types, steps, or picks Stack or Max. The module's own
-- amounts file is loaded onto a stand-in module, so these are its real rules.
local T = ...
local ns, eq = T.ns, T.eq

ns.modules = { AuctionHouse = { internal = {} } }
T.load("Modules/Items/AuctionHouse/PostAmount", ns)
local A = ns.modules.AuctionHouse.internal.postAmount

-- The most one post can put up ------------------------------------------------------------------

local most = A.Most
eq(most(true, 45), 45, "most: a commodity, no answer from the game, all in the bags")
eq(most(true, 45, 0), 45, "most: a commodity, the game answered 0, all in the bags")
eq(most(true, 45, 40), 40, "most: a commodity, the game allows fewer than the bags hold")
eq(most(true, 45, 60), 45, "most: never more than the bags hold")
eq(most(false, 3), 1, "most: an item, no answer from the game, one")
eq(most(false, 3, 3), 3, "most: an item, the game allows three auctions")
eq(most(false, 3, 2), 2, "most: an item, the game allows fewer")
eq(most(false, 0), 0, "most: nothing in the bags")
eq(most(true, nil), 0, "most: no count")

-- What a plain click on Post posts, as before Post Some ---------------------------------------------

local plain = A.PlainAmount
eq(plain(true, 45), 45, "plain: all of a commodity")
eq(plain(true, 45, 40), 40, "plain: all of a commodity the game allows")
eq(plain(false, 3, 3), 1, "plain: one of an item, one auction a click")
eq(plain(false, 1), 1, "plain: the one item")

-- The amount typed --------------------------------------------------------------------------------

local function amount(value, limit)
    local n, held = A.Amount(value, limit)
    return { n, held }
end
T.same(amount("7", 45), { 7, false }, "amount: typed, under the most")
T.same(amount(7, 45), { 7, false }, "amount: a number")
T.same(amount("45", 45), { 45, false }, "amount: the most itself")
T.same(amount("100", 45), { 45, true }, "amount: more than the bags hold is held to the most")
T.same(amount("7.5", 45), { 7, true }, "amount: a part of one is dropped")
T.same(amount("7", 20), { 7, false }, "amount: not a whole stack posts as typed, never rounded to a stack")
T.same(amount("21", 45), { 21, false }, "amount: a stack and one more posts as typed")
T.same(amount("0", 45), { nil, false }, "amount: zero posts nothing")
T.same(amount("-3", 45), { nil, false }, "amount: below zero posts nothing")
T.same(amount("", 45), { nil, false }, "amount: an empty box posts nothing")
T.same(amount(nil, 45), { nil, false }, "amount: no text")
T.same(amount("abc", 45), { nil, false }, "amount: not a number")
T.same(amount("5", 0), { nil, false }, "amount: nothing can go up")

-- The arrows and the wheel ------------------------------------------------------------------------

eq(A.Step(7, 1, 45), 8, "step: one more")
eq(A.Step(7, -1, 45), 6, "step: one fewer")
eq(A.Step(45, 1, 45), 45, "step: not past the most")
eq(A.Step(1, -1, 45), 1, "step: not below one")
eq(A.Step(nil, 1, 45), 1, "step: from nothing, one")

-- Stack -------------------------------------------------------------------------------------------

eq(A.Stack(20, 45), 20, "stack: one full stack")
eq(A.Stack(20, 12), 12, "stack: all there is, when less than a stack")
eq(A.Stack(nil, 45), 1, "stack: an item the game gave no stack size for")
eq(A.Stack(1, 3), 1, "stack: an item that doesn't stack")
