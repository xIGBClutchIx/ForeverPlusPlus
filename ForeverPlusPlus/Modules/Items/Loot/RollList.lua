-- Loot Rolls' Roll List: the box under a group loot roll that says who picked what. What it shows is
-- worked out here from a drop in the game's loot history (`View`), where each roll and its box go
-- too (`Stack`), both from plain values so the offline tests run them, and the box is drawn here
-- (`NewBox`, `FillBox`). LootRolls.lua says when each one shows.
local _, ns = ...

local ipairs, format, min, type = ipairs, string.format, math.min, type
local CreateFrame, GameTooltip = CreateFrame, GameTooltip

local L = ns.L
local readable = ns.IsReadable

local list = ns.modules.Loot.internal.rollList

-- The choices' icons, as the game's own loot history has them (LootHistory.lua, wow-ui-source's
-- `forever` branch, build 1.60.1.71619).
local ICONS = {
    need = "lootroll-icon-need",
    greed = "lootroll-icon-greed",
    transmog = "lootroll-icon-transmog",
    pass = "lootroll-icon-pass",
}
local CHECK = "lootroll-icon-checkmark"

-- What a box shows ---------------------------------------------------------------------------------

-- A roller's choice: "need", "greed", "transmog", "pass", or "waiting" while they decide
-- (EncounterLootDropRollState). Nil for one this client added since.
local function choiceOf(state)
    local states = Enum and Enum.EncounterLootDropRollState or {}
    if state == (states.NeedMainSpec or 0) or state == (states.NeedOffSpec or 1) then
        return "need"
    elseif state == (states.Transmog or 2) then
        return "transmog"
    elseif state == (states.Greed or 3) then
        return "greed"
    elseif state == (states.NoRoll or 4) then
        return "waiting"
    elseif state == (states.Pass or 5) then
        return "pass"
    end
end

---What a drop of the loot history (EncounterLootDropInfo) says: `over` once it's won or everyone
---passed, `winner` (its roller) or `allPassed`, how many picked each (`need`, `greed` with
---Transmog, `pass`) or are still choosing (`waiting`), and `rollers`, in the history's order, each
---{ choice, info }. An `info` keeps the game's own values, some of which may be secret. Nil when
---who picked what can't be read.
---@param drop table
---@return table?
function list.View(drop)
    local rolls = drop.rollInfos
    if not readable(rolls) or type(rolls) ~= "table" then
        return nil
    end
    local view = { need = 0, greed = 0, pass = 0, waiting = 0, rollers = {} }
    for _, info in ipairs(rolls) do
        if not readable(info.state) then
            return nil
        end
        local choice = choiceOf(info.state)
        if choice then
            view.rollers[#view.rollers + 1] = { choice = choice, info = info }
            local count = choice == "transmog" and "greed" or choice
            view[count] = view[count] + 1
        end
    end
    view.allPassed = ns.IsTrue(drop.allPassed)
    if readable(drop.winner) and drop.winner ~= nil then
        view.winner = drop.winner
        view.won = readable(drop.winner.state) and choiceOf(drop.winner.state) or nil
    end
    view.over = view.allPassed or view.winner ~= nil
    return view
end

---Where rolls and their boxes go. `heights` has for each, in order, how much is above the line
---between a roll and its box (the roll, or its item's name once the roll has gone) and below it
---(the box). The first line is at 0, and each next one is far enough on that nothing overlaps,
---`gap` apart; to the left or right the lines stay level, `width` and the gap apart.
---@param heights number[][] { above, below } for each
---@param grow string "up", "down", "left", or "right"
---@param gap number
---@param width number
---@return number[][] places { x, y } of each line
function list.Stack(heights, grow, gap, width)
    local places = {}
    local x, y = 0, 0
    for i, height in ipairs(heights) do
        local last = heights[i - 1]
        if last then
            if grow == "left" then
                x = x - width - gap
            elseif grow == "right" then
                x = x + width + gap
            elseif grow == "down" then
                y = y - last[2] - gap - height[1]
            else
                y = y + last[1] + gap + height[2]
            end
        end
        places[i] = { x, y }
    end
    return places
end

-- The box ------------------------------------------------------------------------------------------

local WIDTH, PAD = 265, 7
local ROW, ICON = 15, 14
local MAX_ROWS = 10 -- players in a box, or its tooltip, before "and N more"
list.TITLE = 16 -- the item's name over a box whose roll has gone

local function markup(atlas)
    return format("|A:%s:%d:%d|a", atlas, ICON, ICON)
end

-- A roller's name in their class color, an off spec Need marked as the game's loot history marks
-- it. One that may be secret comes back as it is, fit only for SetText.
local function nameOf(info)
    local name = info.playerName
    if not ns.IsText(name, true) then
        return name
    end
    local color = ns.IsText(info.playerClass, true) and ns.Colors.ClassToken(info.playerClass)
    if color then
        name = ns.Colors.Text(color, name)
    end
    local states = Enum and Enum.EncounterLootDropRollState or {}
    if info.state == (states.NeedOffSpec or 1) and ns.IsText(LOOT_HISTORY_OFF_SPEC_FMT, true) then
        name = format(LOOT_HISTORY_OFF_SPEC_FMT, name)
    end
    return name
end

local function moreText(more)
    return ns.Colors.Gray(format(ns.Text.Plural(L.LOOTROLLS_NAMES_MORE, more), more))
end

local function newText(box, justify)
    local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetJustifyH(justify)
    text:SetWordWrap(false)
    box.style(text)
    box.texts[#box.texts + 1] = text
    return text
end

-- One line of a box: an icon, a name with room for the winner's check after it, and at the right
-- the number rolled, with an icon of its own on the top line.
local function newRow(box)
    local row = { icon = box:CreateTexture(nil, "ARTWORK"), check = box:CreateTexture(nil, "ARTWORK"),
        name = newText(box, "LEFT"), number = newText(box, "RIGHT") }
    row.icon:SetSize(ICON, ICON)
    row.check:SetSize(15, 13)
    row.check:SetAtlas(CHECK)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
    row.check:SetPoint("LEFT", row.name, "RIGHT", 3, 0)
    return row
end

local function placeRow(box, row, y)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y)
    row.number:ClearAllPoints()
    row.number:SetPoint("RIGHT", box, "TOPRIGHT", -PAD, y - ICON / 2)
end

local function hideRow(row)
    row.icon:Hide()
    row.check:Hide()
    row.name:SetText("")
    row.number:SetText("")
end

-- Everyone's choice and roll under the item's name. A name that may be secret is only counted.
local function showTooltip(box)
    local view = box.view
    GameTooltip:SetOwner(box, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.IsText(box.title) and box.title or L.LOOTROLLS_TITLE, 1, 1, 1)
    local shown = 0
    for _, roller in ipairs(view.rollers) do
        local info = roller.info
        if shown < MAX_ROWS and ns.IsText(info.playerName, true) then
            local icon = ICONS[roller.choice]
            local right = icon and markup(icon) or ns.Colors.Gray("...") -- still choosing
            if icon and ns.IsNumber(info.roll) then
                right = format("%s %d", right, info.roll)
            end
            GameTooltip:AddDoubleLine(nameOf(info) .. (ns.IsTrue(info.isWinner) and " " .. markup(CHECK) or ""),
                right, 1, 1, 1, 1, 1, 1)
            shown = shown + 1
        end
    end
    if #view.rollers > shown then
        GameTooltip:AddLine(moreText(#view.rollers - shown))
    end
    GameTooltip:Show()
end

local function hideTooltip(box)
    if GameTooltip:GetOwner() == box then
        GameTooltip:Hide()
    end
end

---A box, hidden and empty. `style(text)` gives each text on it the look the player set. With
---`mouse` pointing at it lists everyone in a tooltip; a click always goes to what's behind.
---@param parent table
---@param style fun(text: table)
---@param mouse? boolean
---@return table
function list.NewBox(parent, style, mouse)
    local box = ns.Frames.StyledBox(parent)
    box.style, box.texts, box.rows = style, {}, {}
    box:SetWidth(WIDTH)
    box:EnableMouse(false)
    box.item = newText(box, "LEFT")
    box.item:SetPoint("BOTTOMLEFT", box, "TOPLEFT", PAD, 2)
    box.item:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -PAD, 2)
    box.top = newRow(box)
    box.choice = box:CreateTexture(nil, "ARTWORK")
    box.choice:SetSize(ICON, ICON)
    box.choice:SetPoint("RIGHT", box.top.number, "LEFT", -3, 0)
    box.counts = newText(box, "LEFT")
    box.counts:SetPoint("LEFT", box.top.icon, "LEFT")
    box.line = box:CreateTexture(nil, "ARTWORK")
    box.line:SetColorTexture(1, 1, 1, 0.15)
    box.line:SetHeight(1)
    box.more = newText(box, "LEFT")
    if mouse and box.SetMouseMotionEnabled then
        box:SetMouseMotionEnabled(true)
        box:SetScript("OnEnter", showTooltip)
        box:SetScript("OnLeave", hideTooltip)
        box:SetScript("OnHide", hideTooltip)
    end
    box:Hide()
    return box
end

-- The top line: how many picked each and are still choosing, then who won, or that all passed.
local function fillTop(box, view)
    local top = box.top
    placeRow(box, top, -PAD)
    hideRow(top)
    box.choice:Hide()
    box.counts:SetText("")
    if view.allPassed then
        top.icon:SetAtlas(ICONS.pass)
        top.icon:Show()
        top.name:SetText(LOOT_HISTORY_ALL_PASSED)
    elseif view.winner then
        top.icon:SetAtlas(CHECK)
        top.icon:Show()
        top.name:SetText(nameOf(view.winner))
        top.number:SetText(view.winner.roll)
        if ICONS[view.won] then
            box.choice:SetAtlas(ICONS[view.won])
            box.choice:Show()
        end
    else
        box.counts:SetFormattedText("%s %d   %s %d   %s %d", markup(ICONS.need), view.need,
            markup(ICONS.greed), view.greed, markup(ICONS.pass), view.pass)
        if view.waiting > 0 then
            top.number:SetText(format(ns.Text.Plural(L.LOOTROLLS_LIST_CHOOSING, view.waiting), view.waiting))
        end
    end
end

---Shows a view in a box, and returns the box's height. `compact` leaves only its top line, for when
---several rolls are up. `title` is the item's name or link, shown over the box while `alone`, once
---its roll has gone.
---@param box table from NewBox
---@param view table from View
---@param title string?
---@param compact boolean
---@param alone boolean
---@return number height
function list.FillBox(box, view, title, compact, alone)
    box.view, box.title = view, title
    box.item:SetText(alone and title or "")
    fillTop(box, view)
    local count = compact and 0 or min(#view.rollers, MAX_ROWS)
    local y = -PAD - ROW - 5
    box.line:SetShown(count > 0)
    box.line:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y + 3)
    box.line:SetPoint("TOPRIGHT", box, "TOPRIGHT", -PAD, y + 3)
    for i = 1, count do
        local row = box.rows[i]
        if not row then
            row = newRow(box)
            box.rows[i] = row
        end
        local roller = view.rollers[i]
        local icon = ICONS[roller.choice]
        placeRow(box, row, y)
        if icon then
            row.icon:SetAtlas(icon)
        end
        row.icon:SetShown(icon ~= nil)
        row.name:SetText(nameOf(roller.info))
        row.name:SetAlpha(icon and 1 or 0.5) -- still choosing
        row.number:SetText(roller.info.roll)
        row.check:SetShown(ns.IsTrue(roller.info.isWinner))
        y = y - ROW
    end
    for i = count + 1, #box.rows do
        hideRow(box.rows[i])
    end
    local more = count > 0 and #view.rollers - count or 0
    box.more:SetText(more > 0 and moreText(more) or "")
    if more > 0 then
        box.more:SetPoint("TOPLEFT", box, "TOPLEFT", PAD + ICON + 5, y - 1)
        y = y - ROW
    end
    local height = count > 0 and PAD - y or PAD * 2 + ROW
    box:SetHeight(height)
    box:Show()
    if GameTooltip:GetOwner() == box and GameTooltip:IsVisible() then
        showTooltip(box)
    end
    return height
end
