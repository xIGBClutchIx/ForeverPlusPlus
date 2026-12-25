-- The Forever++ window's resizing (Settings/Window.lua): the page is made again once a drag of the
-- grip settles or ends, never all through it, since the game never frees the frames each time leaves.
local T = ...
local eq = T.eq
local Client = assert(loadfile("tests/lib/client.lua"))()

local client, CreateFrame
local hooks = {} -- frame -> script -> the functions hooked to it
local made = {} -- template -> the last frame made from it
local ns, _, broken = T.Whole(function(env)
    client = Client.New(env, T.env)
    local make = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template)
        local frame = make(kind, name, parent, template)
        local mine = {}
        hooks[frame] = mine
        rawset(frame, "HookScript", function(_, script, fn)
            mine[script] = mine[script] or {}
            table.insert(mine[script], fn)
        end)
        if template then
            made[template] = frame
        end
        return frame
    end
    CreateFrame = env.CreateFrame
end)
eq(table.concat(broken, "\n  "), "", "resize: every file loads")
ns.Start()
client.Wait(60)

local function run(frame, script)
    for _, fn in ipairs(hooks[frame][script] or {}) do
        fn(frame)
    end
end

local S = ns.SettingsUI
local content, fits = nil, 0
function S.NewPage(frame)
    content = frame
    return { Resize = function() fits = fits + 1 end, Relayout = function() end }
end
local hasTemplate = ns.Frames.HasTemplate
function ns.Frames.HasTemplate(name)
    return name == "PanelResizeButtonTemplate" or hasTemplate(name)
end
S.showWindow()
local grip = made.PanelResizeButtonTemplate
eq(grip ~= nil, true, "resize: the window has a grip")

-- `count` changes of size, `gap` seconds apart.
local function drag(count, gap)
    for _ = 1, count do
        run(content, "OnSizeChanged")
        client.Wait(gap)
    end
end

drag(180, 1 / 60)
eq(fits, 0, "resize: a drag doesn't make the page again while it goes on")
run(grip, "OnMouseUp")
eq(fits, 1, "resize: letting go of the grip makes it once, at once")
client.Wait(5)
eq(fits, 1, "resize: and nothing is left waiting")

drag(20, 0.15)
eq(fits, 1, "resize: nor does a slow PC's, at 7 frames a second")
client.Wait(0.2)
eq(fits, 2, "resize: a pause makes it, the grip still held or the window closed")
run(grip, "OnMouseUp")
eq(fits, 2, "resize: letting go after that does nothing more")

-- A drag that ends in a change of size the grip's end brings (the game's last one).
drag(3, 1 / 60)
run(grip, "OnMouseUp")
run(content, "OnSizeChanged")
client.Wait(0.3)
eq(fits, 4, "resize: a change after letting go is still followed")

-- Another frame that waits is on its own timer, and ends with the grip too.
local other, others = CreateFrame("Frame"), 0
S.whenSettled(other, function() others = others + 1 end)
run(other, "OnSizeChanged")
client.Wait(0.1)
run(content, "OnSizeChanged")
client.Wait(0.15)
eq(others .. " " .. fits, "1 4", "resize: each frame settles by itself")
run(other, "OnSizeChanged")
run(grip, "OnMouseUp")
eq(others .. " " .. fits, "2 5", "resize: and the grip's end runs all that wait")
eq(table.concat(client.errors, "\n  "), "", "resize: with no error")
