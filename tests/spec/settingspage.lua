-- The Settings page keeps in step without drawing what doesn't show: reopening it, or a change made
-- while a module's page, the search's results, or the whole page is hidden, refreshes only what's on
-- screen, and whatever was hidden is right when it shows again.
local T = ...
local eq = T.eq
local Client = assert(loadfile("tests/lib/client.lua"))()

-- Frames that know their parent, so hiding one hides what's in it and runs its OnHide and OnShow, as
-- the game's do, over the quiet client's.
local frames = setmetatable({}, { __mode = "k" })
local function visible(frame)
    while frame and frames[frame] do
        if not frames[frame].shown then
            return false
        end
        frame = frames[frame].parent
    end
    return true
end
local function run(frame, name)
    local s = frames[frame]
    if s.scripts[name] then
        s.scripts[name](frame)
    end
    for _, fn in ipairs(s.hooks[name] or {}) do
        fn(frame)
    end
    for _, child in ipairs(s.children) do
        if frames[child].shown then
            run(child, name)
        end
    end
end
local Frame = {}
function Frame.SetShown(frame, shown)
    local s = frames[frame]
    shown = shown and true or false
    if s.shown ~= shown then
        s.shown = shown
        if not s.parent or visible(s.parent) then
            run(frame, shown and "OnShow" or "OnHide")
        end
    end
end
function Frame.Show(frame) Frame.SetShown(frame, true) end
function Frame.Hide(frame) Frame.SetShown(frame, false) end
function Frame.IsShown(frame) return frames[frame].shown end
Frame.IsVisible = visible
function Frame.GetParent(frame) return frames[frame].parent end
function Frame.HookScript(frame, name, fn)
    local hooks = frames[frame].hooks
    hooks[name] = hooks[name] or {}
    table.insert(hooks[name], fn)
end
function Frame.SetScript(frame, name, fn) frames[frame].scripts[name] = fn end
function Frame.SetChecked(frame, checked) frames[frame].checked = checked end
for _, name in ipairs({ "GetHorizontalScroll", "GetHorizontalScrollRange", "GetVerticalScrollRange", "GetTextWidth" }) do
    Frame[name] = function() return 0 end
end

local client
local ns = T.Whole(function(env)
    client = Client.New(env, T.env)
    local make = env.CreateFrame
    env.CreateFrame = function(_, _, parent)
        local frame = make()
        frames[frame] = { shown = true, parent = parent, children = {}, scripts = {}, hooks = {} }
        if frames[parent] then
            table.insert(frames[parent].children, frame)
        end
        for name, fn in pairs(Frame) do
            rawset(frame, name, fn)
        end
        return frame
    end
end)
local S, Kit = ns.SettingsUI, ns.SettingsKit
-- The previews draw on stages of their own, which need more of the game than is here.
function ns.Previews.Places() return {}, {} end

-- Every view made (a module's page, the search's results), with how often each is refreshed.
local views, count = {}, 0
local newView = Kit.NewView
function Kit.NewView(...)
    local view = newView(...)
    local refresh = view.Refresh
    function view.Refresh()
        count = count + 1
        refresh()
    end
    views[#views + 1] = view
    return view
end
local function refreshes(fn)
    count = 0
    fn()
    return count
end
local search
local addSearchBox = Kit.AddSearchBox
function Kit.AddSearchBox(parent, a, b, fn)
    search = fn
    return addSearchBox(parent, a, b, fn)
end
local window, page
local portrait = ns.Frames.PortraitWindow
function ns.Frames.PortraitWindow(...)
    window = portrait(...)
    return window
end

ns.Start()
ns.SetEnabled("WorldMap", true) -- a part's checkbox shows it on only while its module is
client.Wait(60)
page = S.showWindow()
local results = views[1] -- the search's list is made with the page

-- What a view's checkboxes say, and what they say once it's refreshed: the same when it's in step.
local function ticks(view)
    local list = {}
    local function walk(frame)
        for _, child in ipairs(frames[frame].children) do
            list[#list + 1] = tostring(frames[child].checked)
            walk(child)
        end
    end
    walk(view)
    return table.concat(list, " ")
end
local function inStep(view, what)
    local now = ticks(view)
    eq(now:find("true", 1, true) ~= nil or now:find("false", 1, true) ~= nil, true, what .. ": has checkboxes")
    view.Refresh()
    eq(now, ticks(view), what)
end
local function pageOf(name)
    local before = #views
    page.Open(name)
    return views[before + 1]
end
local function flip(name, key)
    ns.SetOption(name, key, not ns.modules[name].db[key])
end

local map, chat = pageOf("WorldMap"), pageOf("ChatText")
pageOf("Minimap")
page.Open("ChatText")
eq(refreshes(S.refreshAll), 1, "settingspage: only the page that shows is refreshed, not each one visited")

local option -- a checkbox of World Map's that is saved as it's set
for _, each in ipairs(ns.modules.WorldMap.options) do
    if each.toggle and not option then
        option = each.key
    end
end
eq(refreshes(function() flip("WorldMap", option) client.Wait(1) end), 0, "settingspage: a hidden page waits")
local was = ticks(map)
page.Open("WorldMap")
eq(ticks(map) ~= was, true, "settingspage: a page changed while hidden follows")
inStep(map, "settingspage: a page changed while hidden is right when it's picked")
was = ticks(map)
flip("WorldMap", option)
client.Wait(1)
eq(ticks(map) ~= was, true, "settingspage: the page that shows follows a change from outside")

search("map")
client.Wait(1)
eq(refreshes(S.refreshAll), 2, "settingspage: the results are refreshed once, not once per module listed")
was = ticks(results)
flip("WorldMap", option)
client.Wait(1)
eq(ticks(results) ~= was, true, "settingspage: the results that show follow a change")
search("")
client.Wait(1)
eq(refreshes(S.refreshAll), 1, "settingspage: results that were cleared aren't refreshed")
was = ticks(results)
flip("WorldMap", option)
client.Wait(1)
eq(ticks(results), was, "settingspage: hidden results wait")
search("map") -- the last results show until the new ones are found
eq(ticks(results) ~= was, true, "settingspage: hidden results follow as they show again")
inStep(results, "settingspage: results changed while hidden are right when they show again")
search("")
client.Wait(1)

page.Open("WorldMap")
window:Hide()
client.Wait(1)
was = ticks(map)
eq(refreshes(function()
    flip("WorldMap", option)
    ns.SetEnabled("ChatText", not ns.modules.ChatText.db.enabled)
    client.Wait(1)
end), 0, "settingspage: a closed window refreshes nothing")
eq(refreshes(S.showWindow), 1, "settingspage: opening it refreshes the page that shows")
eq(ticks(map) ~= was, true, "settingspage: a page changed while the window was closed follows as it opens")
inStep(map, "settingspage: a page changed while the window was closed is right as it opens")
page.Open("ChatText")
inStep(chat, "settingspage: and so is the next one picked")
