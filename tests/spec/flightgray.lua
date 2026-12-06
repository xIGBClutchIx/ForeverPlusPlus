-- Points of Interest's flight masters: which are learned (Flights.lua's learned), and which of
-- the rest Gray Out Undiscovered grays as Which to Gray says (grayed).
local T = ...
local eq = T.eq

local nodes = {}
local ns, _, broken = T.Whole(function(env)
    env.C_TaxiMap = {
        GetTaxiNodesForMap = function() return nodes end,
    }
end)
eq(table.concat(broken, "\n  "), "", "flightgray: every file loads")

local internal = ns.modules.WorldMap.internal.pointsOfInterest
local function node(id, x, y, undiscovered)
    return { nodeID = id, isUndiscovered = undiscovered,
        position = { GetXY = function() return x / 100, y / 100 end } }
end
-- Learned (seen at a flight master), undiscovered by the game's list, and neither.
nodes = { node(1, 10, 10, false), node(2, 50, 50, true), node(3, 80, 80, false) }
local db = { flightGray = true, flightGrayWhich = "game", learnedNodes = { [1] = true } }
internal.module.db = db
internal.readTaxiNodes(1429)
local learned = internal.learned({ "flight", 10, 10, "A" })
local undiscovered = internal.learned({ "flight", 50, 50, "A" })
local unknown = internal.learned({ "flight", 80, 80, "A" })
eq(learned, true, "flightgray: seen learned at a flight master")
eq(undiscovered, false, "flightgray: the game calls it undiscovered")
eq(unknown, nil, "flightgray: neither")

local function grays()
    return tostring(internal.grayed(learned)) .. "," .. tostring(internal.grayed(undiscovered))
        .. "," .. tostring(internal.grayed(unknown))
end
eq(grays(), "false,true,false", "flightgray: Undiscovered by the Game grays only the game's")
db.flightGrayWhich = "unlearned"
eq(grays(), "false,true,true", "flightgray: All Not Yet Learned grays every one not learned")
db.flightGray = false
eq(grays(), "false,false,false", "flightgray: off grays none, whichever is picked")
db.flightGrayWhich = "game"
eq(grays(), "false,false,false", "flightgray: off grays none with the default too")
