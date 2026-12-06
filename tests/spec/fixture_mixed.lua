-- Fixture, mixed: the `fixture` spec saves every 1.10.0 module switched from its default at once,
-- and a player's file is a mix: some of a merged module's old modules turned on, some off, most
-- never touched. For each module 2.0.0 made of more than one 1.10.0 module (or renamed or made a
-- part), this saves its old modules' on/off in every mix (each one alone and against the rest when
-- there are many) and checks each still reads as the player had it, nothing saved reading its
-- 1.10.0 default. 1.10.0's defaults are the fixture's values switched back.
local T = ...
local eq = T.eq

local ns, _, broken = T.Whole()
eq(table.concat(broken, "\n  "), "", "fixture, mixed: every file loads")

local Store = ns.Store
ns.Call = function(fn, ...) return fn(...) end

local fixture = assert(loadfile("tests/data/Saved-1.10.0.lua"))()

-- Each 1.10.0 module that is still a module and now also holds another's part as that part's
-- host: with it off and the guest on, it comes on with only the guest's part, so it reads on.
local HOSTS = {
    FishingKey = "FishingCast",
    WorldMap = "HideFilterReset",
}

-- 1.10.0 modules that can be turned off, by the module that reads their on/off now.
local groups = {}
for _, name in ipairs(fixture.modules) do
    local saved = fixture.settings[name]
    if saved and saved.enabled ~= nil then
        local to = not ns.modules[name] and Store.MovedModule(name)
        local target = to and to.module or name
        groups[target] = groups[target] or {}
        table.insert(groups[target], name)
    end
end

local function oldDefault(name)
    return not fixture.settings[name].enabled
end

local function view(db, name)
    local module = ns.modules[name]
    return Store.Load(db, {}, name, module.defaults, module.perCharacter, nil, module.perProfile)
end

local function readOn(db, name)
    local module, to = ns.modules[name], Store.MovedModule(name)
    if module then
        return module.alwaysOn or (not module.locked and view(db, name).enabled)
    elseif to and ns.modules[to.module] then
        local target = view(db, to.module)
        return Store.MovedOn(to, target.enabled, target)
    end
    return "nowhere"
end

-- Each mix of a group: per old module 0 (nothing saved), 1 (on), or 2 (off).
local function mixes(count)
    local out = {}
    if count <= 6 then
        for c = 0, 3 ^ count - 1 do
            local x, mix = c, {}
            for i = 1, count do
                local s = x % 3
                x = (x - s) / 3
                mix[i] = s
            end
            out[#out + 1] = mix
        end
        return out
    end
    for i = 1, count do
        for s = 1, 2 do
            local alone, against = {}, {}
            for j = 1, count do
                alone[j], against[j] = 0, s == 1 and 2 or 1
            end
            alone[i], against[i] = s, s
            out[#out + 1], out[#out + 2] = alone, against
        end
    end
    local on, off = {}, {}
    for j = 1, count do
        on[j], off[j] = 1, 2
    end
    out[#out + 1], out[#out + 2] = on, off
    return out
end

local targets = {}
for target, list in pairs(groups) do
    if #list > 1 or not ns.modules[list[1]] then
        table.sort(list)
        targets[#targets + 1] = target
    end
end
table.sort(targets)
eq(#targets > 20, true, "fixture, mixed: the merged modules are there")

local wrong, hosted, runs = {}, {}, 0
for _, target in ipairs(targets) do
    local list = groups[target]
    for _, mix in ipairs(mixes(#list)) do
        local settings, want = {}, {}
        for i, name in ipairs(list) do
            if mix[i] == 0 then
                want[name] = oldDefault(name)
            else
                want[name] = mix[i] == 1
                settings[name] = { enabled = want[name] }
            end
        end
        -- Hide Combat Log Tab and Movable Combat Log Tab both on was a hidden tab (see `fixture`).
        if want.HideCombatLogTab and want.MovableCombatLogTab then
            want.MovableCombatLogTab = false
        end
        local db = { version = fixture.version, settings = settings, data = {} }
        Store.Upgrade(db, { version = fixture.version })
        runs = runs + 1
        for _, name in ipairs(list) do
            local now = readOn(db, name)
            local guest = HOSTS[name]
            if now ~= want[name] and guest and want[guest] and now == true then
                hosted[name] = true
            elseif now ~= want[name] and #wrong < 20 then
                local shown = {}
                for _, each in ipairs(list) do
                    shown[#shown + 1] = each .. "=" .. tostring(settings[each] and settings[each].enabled)
                end
                wrong[#wrong + 1] = ("%s: wants %s, reads %s (%s)"):format(name, tostring(want[name]),
                    tostring(now), table.concat(shown, " "))
            end
        end
    end
end
eq(runs > 1000, true, "fixture, mixed: every mix is tried")
eq(table.concat(wrong, "\n    "), "", "fixture, mixed: every old module is on or off as the player had it")

local stale = {}
for name in pairs(HOSTS) do
    if not hosted[name] then
        stale[#stale + 1] = name
    end
end
table.sort(stale)
eq(table.concat(stale, ", "), "", "fixture, mixed: every host listed still comes on for its guest")
