local ADDON, ns = ...
local HS = ns.HS
local db
ns.OnDB(function(d) db = d end)
local NO_DETAILS, Print, Usable = ns.NO_DETAILS, ns.Print, ns.Usable

----------------------------------------------------------------------
-- Options > AddOns > HordeSense > Blacklist: every player on the list,
-- with their note, when they were last seen and how many times.
----------------------------------------------------------------------
local bp = CreateFrame("Frame")
bp.name = "Blacklist"
bp.parent = "HordeSense"
bp:Hide()

local head = bp:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
head:SetPoint("TOPLEFT", 16, -16)
head:SetText("HordeSense: Blacklist")
local about = bp:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
about:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8)
about:SetWidth(580)
about:SetJustifyH("LEFT")
about:SetText("")

local function Btn(text, width, x, onClick)
    local b = CreateFrame("Button", nil, bp, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetPoint("TOPLEFT", about, "BOTTOMLEFT", x, -12)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end
Btn("Add player", 110, 0, function() HS.BLAskName() end)
Btn("Send my list to group", 170, 116, function() HS.BLSend() end)
-- destructive: off to the right, away from the others
Btn("Clear list", 90, 490, function() HS.BLAskClear() end)

-- columns: name, note, last seen, times seen, then two buttons
local COLS = { { "Name", 0, 105 }, { "Note", 110, 200 }, { "Last seen", 315, 125 }, { "Times", 445, 35 } }
for _, c in ipairs(COLS) do
    local fs = bp:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", about, "BOTTOMLEFT", c[2] + 4, -48)
    fs:SetText(c[1])
end
local count = bp:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
count:SetPoint("TOPRIGHT", about, "BOTTOMLEFT", 606, -48)
count:SetJustifyH("RIGHT")

local sf = CreateFrame("ScrollFrame", "HordeSenseBlacklistScroll", bp, "UIPanelScrollFrameTemplate")
sf:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -64)
sf:SetPoint("BOTTOMRIGHT", bp, "BOTTOMRIGHT", -30, 44)
-- test buttons under the list: the KOS banner, and sample players to
-- see the page filled in (pressing again removes them)
local kosT = CreateFrame("Button", nil, bp, "UIPanelButtonTemplate")
kosT:SetSize(130, 24)
kosT:SetPoint("BOTTOMLEFT", bp, "BOTTOMLEFT", 16, 12)
kosT:SetText("Test KOS alert")
kosT:SetScript("OnClick", function() HS.RunKosTest() end)
local listT = CreateFrame("Button", nil, bp, "UIPanelButtonTemplate")
listT:SetSize(130, 24)
listT:SetPoint("LEFT", kosT, "RIGHT", 6, 0)
listT:SetText("Test list")
listT:SetScript("OnClick", function() HS.BLTestToggle() end)
local child = CreateFrame("Frame", nil, sf)
child:SetSize(610, 20)
sf:SetScrollChild(child)
HS.SmoothScroll(sf, 48)
local empty = child:CreateFontString(nil, "ARTWORK", "GameFontDisable")
empty:SetPoint("TOPLEFT", 4, -8)
empty:SetText("Your blacklist is empty.")

local function Ago(t)
    if not t or t == 0 then return "never" end
    local d = time() - t
    if d < 60 then return "just now" end
    if d < 3600 then return math.floor(d / 60) .. "m ago" end
    if d < 86400 then return math.floor(d / 3600) .. "h ago" end
    return math.floor(d / 86400) .. "d ago"
end

local lines = {}
local function Line(i)
    local l = lines[i]
    if l then return l end
    l = CreateFrame("Frame", nil, child)
    l:SetSize(610, 22)
    l:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
    l.bg = l:CreateTexture(nil, "BACKGROUND")
    l.bg:SetAllPoints()
    l.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.08)
    l.cells = {}
    for n, c in ipairs(COLS) do
        local fs = l:CreateFontString(nil, "ARTWORK", n == 1 and "GameFontNormal" or "GameFontHighlightSmall")
        fs:SetPoint("LEFT", c[2] + 4, 0)
        fs:SetWidth(c[3])
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        l.cells[n] = fs
    end
    l.cells[1]:SetTextColor(1, 0.35, 0.3)
    l.edit = CreateFrame("Button", nil, l, "UIPanelButtonTemplate")
    l.edit:SetSize(52, 20)
    l.edit:SetPoint("LEFT", 485, 0)
    l.edit:SetText("Edit")
    l.edit:SetScript("OnClick", function(self) HS.BLAskNote(self:GetParent().name) end)
    l.del = CreateFrame("Button", nil, l, "UIPanelButtonTemplate")
    l.del:SetSize(66, 20)
    l.del:SetPoint("LEFT", 541, 0)
    l.del:SetText("Remove")
    l.del:SetScript("OnClick", function(self) HS.BLAskRemove(self:GetParent().name) end)
    -- the full note and where it came from, on hover
    l:EnableMouse(true)
    l:SetScript("OnEnter", function(self)
        local e = db.blacklist[self.name or ""]
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:AddLine(self.name, 1, 0.35, 0.3)
        if e.note and e.note ~= "" then GameTooltip:AddLine(e.note, 1, 1, 1, true) end
        if e.added then GameTooltip:AddLine("Added " .. date("%Y-%m-%d", e.added)
            .. (e.from and (" from " .. e.from .. "'s list") or ""), 0.7, 0.7, 0.7) end
        if e.last and e.last > 0 then
            GameTooltip:AddLine(("Last seen %s%s%s"):format(date("%Y-%m-%d %H:%M", e.last),
                e.zone and (" in " .. e.zone) or "", e.by and (", spotted by " .. e.by) or ""), 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
    end)
    l:SetScript("OnLeave", function() GameTooltip:Hide() end)
    lines[i] = l
    return l
end

-- most recently seen first, then most recently added
local order = {}
local function Recent(a, b)
    local ea, eb = db.blacklist[a], db.blacklist[b]
    local la, lb = ea.last or 0, eb.last or 0
    if la ~= lb then return la > lb end
    if (ea.added or 0) ~= (eb.added or 0) then return (ea.added or 0) > (eb.added or 0) end
    return a < b
end

function HS.BLRefresh()
    if not db or not bp:IsVisible() then return end
    wipe(order)
    for name in pairs(db.blacklist) do order[#order + 1] = name end
    table.sort(order, Recent)
    for i, name in ipairs(order) do
        local e = db.blacklist[name]
        local l = Line(i)
        l.name = name
        l.cells[1]:SetText(name)
        local note = e.note or ""
        if e.from then note = note .. (note ~= "" and " " or "") .. "|cff888888(from " .. e.from .. ")|r" end
        l.cells[2]:SetText(note)
        l.cells[3]:SetText(Ago(e.last) .. ((e.last or 0) > 0 and e.zone and (", " .. e.zone) or ""))
        l.cells[4]:SetText(e.count or 0)
        l:Show()
    end
    for i = #order + 1, #lines do lines[i]:Hide() end
    empty:SetShown(#order == 0)
    count:SetText(#order > 0 and (#order .. (#order == 1 and " player" or " players")) or "")
    child:SetHeight(math.max(20, #order * 24))
end
bp:SetScript("OnShow", HS.BLRefresh)

if ns.settingsCategory and Settings.RegisterCanvasLayoutSubcategory then
    local ok, sub = pcall(Settings.RegisterCanvasLayoutSubcategory, ns.settingsCategory, bp, "Blacklist")
    if ok then HS.blCategory = sub end
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(bp)
end

function HS.OpenBlacklist()
    if HS.blCategory and Settings.OpenToCategory then
        Settings.OpenToCategory(HS.blCategory:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory and not ns.settingsCategory then
        InterfaceOptionsFrame_OpenToCategory(bp)
        InterfaceOptionsFrame_OpenToCategory(bp)
    else
        ns.OpenSettings()
    end
end

----------------------------------------------------------------------
-- History: every Horde player you met, newest first. One line per
-- encounter (meeting the same player again after the memory time is a
-- new line), the last HIST_MAX kept (shown PER_PAGE at a time), saved per account like the blacklist.
--   db.history[i] = { name, t (time()), zone, level, class, classTag }
----------------------------------------------------------------------
local HIST_MAX = 1000
local PER_PAGE = 50
local pageNo = 1

-- from CheckUnit: start the line for a new encounter, or fill in
-- level and class once the game hands them out
function HS.HistNote(e)
    local name = e.name
    if not name or name == "?" or not db.history then return end
    local d = e.details or NO_DETAILS
    local h = e.hist
    -- the surname came after the line was started
    if h and h.name ~= name and ns.HasSurname(name) then h.name = name end
    if not h then
        local zone = GetZoneText and GetZoneText()
        h = { name = name, t = time(), zone = (Usable(zone) and zone ~= "") and zone or nil }
        e.hist = h
        local list = db.history
        list[#list + 1] = h
        while #list > HIST_MAX do table.remove(list, 1) end
    elseif h.level and h.classTag then
        return
    end
    h.level = h.level or (Usable(d.level) and d.level or nil)
    h.class = h.class or d.class
    h.classTag = h.classTag or d.classTag
    if HS.HistRefresh then HS.HistRefresh() end
end

local hp = CreateFrame("Frame")
hp.name = "History"
hp.parent = "HordeSense"
hp:Hide()
local head = hp:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
head:SetPoint("TOPLEFT", 16, -16)
head:SetText("HordeSense: History")
local about = hp:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
about:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8)
about:SetWidth(580)
about:SetJustifyH("LEFT")
about:SetText("")
local clear = CreateFrame("Button", nil, hp, "UIPanelButtonTemplate")
clear:SetSize(120, 24)
clear:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -12)
clear:SetText("Clear history")
StaticPopupDialogs.HORDESENSE_HIST_CLEAR = {
    text = "Clear your HordeSense history (%s lines)? Your blacklist stays.",
    button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() wipe(db.history) HS.HistRefresh() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
clear:SetScript("OnClick", function()
    if #db.history > 0 then StaticPopup_Show("HORDESENSE_HIST_CLEAR", #db.history) end
end)
local count = hp:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
count:SetPoint("LEFT", clear, "RIGHT", 12, 0)
-- paging: newest page first
local nextB = CreateFrame("Button", nil, hp, "UIPanelButtonTemplate")
nextB:SetSize(70, 22)
nextB:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 536, -13)
nextB:SetText("Next")
local pageText = hp:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
pageText:SetPoint("RIGHT", nextB, "LEFT", -8, 0)
local prevB = CreateFrame("Button", nil, hp, "UIPanelButtonTemplate")
prevB:SetSize(70, 22)
prevB:SetPoint("RIGHT", pageText, "LEFT", -8, 0)
prevB:SetText("Previous")
prevB:SetScript("OnClick", function() pageNo = pageNo - 1 HS.HistRefresh(true) end)
nextB:SetScript("OnClick", function() pageNo = pageNo + 1 HS.HistRefresh(true) end)

-- columns: when, name, level, class, zone, then the blacklist button
local COLS = { { "When", 0, 70 }, { "Name", 75, 120 }, { "Level", 200, 40 }, { "Class", 245, 80 },
    { "Zone", 330, 150 } }
for _, c in ipairs(COLS) do
    local fs = hp:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", about, "BOTTOMLEFT", c[2] + 4, -48)
    fs:SetText(c[1])
end
local sf = CreateFrame("ScrollFrame", "HordeSenseHistoryScroll", hp, "UIPanelScrollFrameTemplate")
sf:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -64)
sf:SetPoint("BOTTOMRIGHT", hp, "BOTTOMRIGHT", -30, 44)
-- under the list: sample encounters (two pages) to see the page and
-- its paging; pressing again removes them
local testB = CreateFrame("Button", nil, hp, "UIPanelButtonTemplate")
testB:SetSize(130, 24)
testB:SetPoint("BOTTOMLEFT", hp, "BOTTOMLEFT", 16, 12)
testB:SetText("Test history")
testB:SetScript("OnClick", function() HS.HistTestToggle() end)
local child = CreateFrame("Frame", nil, sf)
child:SetSize(610, 20)
sf:SetScrollChild(child)
HS.SmoothScroll(sf, 48)
local empty = child:CreateFontString(nil, "ARTWORK", "GameFontDisable")
empty:SetPoint("TOPLEFT", 4, -8)
empty:SetText("Nobody yet. Horde players you meet show up here.")

local function Ago(t)
    local d = time() - (t or 0)
    if d < 60 then return "just now" end
    if d < 3600 then return math.floor(d / 60) .. "m ago" end
    if d < 86400 then return math.floor(d / 3600) .. "h ago" end
    return math.floor(d / 86400) .. "d ago"
end

local lines = {}
local function Line(i)
    local l = lines[i]
    if l then return l end
    l = CreateFrame("Frame", nil, child)
    l:SetSize(610, 20)
    l:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
    l.bg = l:CreateTexture(nil, "BACKGROUND")
    l.bg:SetAllPoints()
    l.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.08)
    l.cells = {}
    for n, c in ipairs(COLS) do
        local fs = l:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", c[2] + 4, 0)
        fs:SetWidth(c[3])
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        l.cells[n] = fs
    end
    l.bl = CreateFrame("Button", nil, l, "UIPanelButtonTemplate")
    l.bl:SetSize(110, 18)
    l.bl:SetPoint("LEFT", 492, 0)
    l.bl:SetScript("OnClick", function(self)
        local name = self:GetParent().name
        local key = HS.BLKey(name)
        if key then HS.BLAskRemove(key) else HS.BLAskNote(name) end
    end)
    l:EnableMouse(true)
    l:SetScript("OnEnter", function(self)
        local h = self.h
        if not h then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:AddLine(h.name, 1, 1, 1)
        GameTooltip:AddLine(date("%Y-%m-%d %H:%M", h.t) .. (h.zone and (" in " .. h.zone) or ""), 0.7, 0.7, 0.7)
        local e = HS.BLEntry(h.name)
        if e then
            GameTooltip:AddLine(HS.KOS_ICON .. " on your blacklist", 1, 0.3, 0.3)
            if e.note and e.note ~= "" then GameTooltip:AddLine(e.note, 1, 1, 1, true) end
        end
        GameTooltip:Show()
    end)
    l:SetScript("OnLeave", function() GameTooltip:Hide() end)
    lines[i] = l
    return l
end

-- toTop: a page change, so start at the top of the new page
function HS.HistRefresh(toTop)
    if not db or not db.history or not hp:IsVisible() then return end
    local list, total = db.history, #db.history
    local pages = math.max(1, math.ceil(total / PER_PAGE))
    pageNo = math.max(1, math.min(pageNo, pages))
    local first = (pageNo - 1) * PER_PAGE      -- lines skipped, newest first
    local n = math.min(PER_PAGE, total - first)
    pageText:SetText(("Page %d of %d"):format(pageNo, pages))
    if pageNo > 1 then prevB:Enable() else prevB:Disable() end
    if pageNo < pages then nextB:Enable() else nextB:Disable() end
    if toTop == true then sf.glideTo = nil sf:SetVerticalScroll(0) end
    for i = 1, n do
        local h = list[total - first - i + 1]   -- newest first
        local l = Line(i)
        l.h, l.name = h, h.name
        local kos = HS.IsKos(h.name)
        local c = h.classTag and RAID_CLASS_COLORS and RAID_CLASS_COLORS[h.classTag]
        l.cells[1]:SetText(Ago(h.t))
        l.cells[2]:SetText((kos and HS.KOS_ICON or "") .. (c and ("|cff%02x%02x%02x"):format(c.r * 255,
            c.g * 255, c.b * 255) or "|cffffffff") .. h.name .. "|r")
        l.cells[3]:SetText(h.level and (h.level > 0 and h.level or "??") or "")
        l.cells[4]:SetText(h.class or "")
        l.cells[5]:SetText(h.zone or "")
        l.bl:SetText(kos and "Remove from list" or "Add to blacklist")
        l:Show()
    end
    for i = n + 1, #lines do lines[i]:Hide() end
    empty:SetShown(total == 0)
    count:SetText(total > 0 and (total .. (total == 1 and " encounter" or " encounters")) or "")
    child:SetHeight(math.max(20, n * 22))
end
hp:SetScript("OnShow", function() pageNo = 1 HS.HistRefresh(true) end)

if ns.settingsCategory and Settings.RegisterCanvasLayoutSubcategory then
    local ok, sub = pcall(Settings.RegisterCanvasLayoutSubcategory, ns.settingsCategory, hp, "History")
    if ok then HS.histCategory = sub end
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(hp)
end

function HS.OpenHistory()
    if HS.histCategory and Settings.OpenToCategory then
        Settings.OpenToCategory(HS.histCategory:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory and not ns.settingsCategory then
        InterfaceOptionsFrame_OpenToCategory(hp)
        InterfaceOptionsFrame_OpenToCategory(hp)
    else
        ns.OpenSettings()
    end
end


----------------------------------------------------------------------
-- Test data for the Blacklist and History pages (/hs test blacklist,
-- /hs test history, or the pages' Test buttons). Test entries are marked
-- and a second press removes exactly them, never your real ones.
----------------------------------------------------------------------
HS.TEST_PLAYERS = {
    { "Testgorzak", 60, "Rogue", "ROGUE", "camped me at the Crossroads" },
    { "Testurka", 58, "Warrior", "WARRIOR", "ganks lowbies in Ashenvale" },
    { "Testzul", 55, "Shaman", "SHAMAN", "" },
    { "Testmorg", 60, "Warlock", "WARLOCK", "fears into mobs" },
    { "Testgrul", 49, "Hunter", "HUNTER", "" },
}
HS.TEST_ZONES = { "The Barrens", "Ashenvale", "Stranglethorn Vale", "Hillsbrad Foothills", "Tanaris" }

function HS.BLTestToggle()
    local had = false
    for name, e in pairs(db.blacklist) do
        if e.test then db.blacklist[name] = nil had = true end
    end
    if had then
        Print("test players removed from your blacklist")
    else
        local now = time()
        for i, t in ipairs(HS.TEST_PLAYERS) do
            if not db.blacklist[t[1]] then
                db.blacklist[t[1]] = { note = t[5], added = now - i * 86400, count = (6 - i) * 2,
                    last = (i == 5) and 0 or (now - i * i * 1800), zone = HS.TEST_ZONES[i], test = true }
            end
        end
        Print("5 test players added to your blacklist (press Test list again to remove them)")
    end
    if HS.BLRefresh then HS.BLRefresh() end
    if HS.HistRefresh then HS.HistRefresh() end
end

function HS.HistTestToggle()
    local list, kept = db.history, {}
    for _, h in ipairs(list) do if not h.test then kept[#kept + 1] = h end end
    if #kept < #list then
        wipe(list)
        for i, h in ipairs(kept) do list[i] = h end
        Print("test encounters removed from your history")
    else
        -- 70 encounters over the last two days, oldest first: two pages
        local now = time()
        for i = 70, 1, -1 do
            local t = HS.TEST_PLAYERS[(i % #HS.TEST_PLAYERS) + 1]
            list[#list + 1] = { name = t[1], t = now - i * 2400, zone = HS.TEST_ZONES[(i % 5) + 1],
                level = t[2], class = t[3], classTag = t[4], test = true }
        end
        while #list > 1000 do table.remove(list, 1) end
        Print("70 test encounters added to your history (press Test history again to remove them)")
    end
    if HS.HistRefresh then HS.HistRefresh(true) end
end
