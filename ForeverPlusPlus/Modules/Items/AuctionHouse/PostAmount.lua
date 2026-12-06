-- Quick Post's amounts: how many of an item can go up, and the amount its Post Some popup holds as
-- the player types, steps, or picks Stack or Max. Only plain numbers in and out, with no calls to
-- the game, so the offline tests run them; QuickPost.lua reads the game and hands them here.
--
-- The auction house posts by quantity, not by stacks: PostCommodity takes how many to sell, from
-- every stack in the bags, and PostItem how many auctions of one each. So any whole number goes up
-- as it is, and nothing here rounds to a stack.
local _, ns = ...

local floor, min, max, tonumber, type = math.floor, math.min, math.max, tonumber, type

local internal = {}
ns.modules.AuctionHouse.internal.postAmount = internal

---The most of an item one post can put up: what the bags hold, as far as the game says can go up
---(`available`, GetAvailablePostCount's answer, nil or 0 when it gave none). Without the game's
---answer, a commodity is taken at what the bags hold and anything else at one, which always goes.
---@param commodity boolean
---@param count number how many the bags hold
---@param available? number
---@return number most
function internal.Most(commodity, count, available)
    count = max(floor(count or 0), 0)
    if type(available) == "number" and available > 0 then
        return min(count, floor(available))
    end
    return commodity and count or min(count, 1)
end

---How many a plain click on Post puts up: all of a commodity, which the house lists together, and
---one of anything else, one auction a click.
---@param commodity boolean
---@param count number
---@param available? number
---@return number
function internal.PlainAmount(commodity, count, available)
    local most = internal.Most(commodity, count, available)
    if commodity then
        return most
    end
    return min(most, 1)
end

---The amount typed or picked, as the popup holds it: a whole number from one to the most, and
---whether it had to be held there (more than can go up, or a part of one). Nil for nothing at all
---or nothing above zero, which posts nothing.
---@param value string|number|nil
---@param most number
---@return number? amount
---@return boolean held
function internal.Amount(value, most)
    local n = tonumber(value)
    if not n or n ~= n or most < 1 then
        return nil, false
    end
    local whole = floor(n)
    if whole < 1 then
        return nil, false
    end
    local amount = min(whole, most)
    return amount, amount ~= n
end

---One step of the popup's arrows or the mouse wheel: one more or one fewer, between one and the
---most.
---@param amount? number
---@param direction number 1 or -1
---@param most number
---@return number
function internal.Step(amount, direction, most)
    return max(1, min((amount or 0) + direction, most))
end

---The Stack button's amount: one full stack of the item, or all there is when that's less.
---@param stackSize? number
---@param most number
---@return number
function internal.Stack(stackSize, most)
    return max(1, min(floor(stackSize or 1), most))
end
