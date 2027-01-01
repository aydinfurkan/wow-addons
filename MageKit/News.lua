-- MageKit: What's new. A small Glass window that pops up once after an update and
-- lists what that version brought. Missed a few versions? It lists those too.
-- /magekit news opens it again.
local _, ns = ...
local Glass = ns.Glass

local News = {}
ns.News = News

-- Newest first. Every release gets an entry here (the tests check that the first one
-- is the .toc's version). Keep it short: one row per thing a player notices.
--   icon, name, text; tab = the options tab its Settings button opens (optional)
News.LIST = {
    { version = "2.1.0", items = {
        { icon = "Interface\\Icons\\INV_Drink_18", name = "Water button on the trade window", tab = "Trade",
          text = "Left of the Trade button. Each click does the next step: conjure a stack of water, put it in, accept." },
    } },
}

local MAX_ROWS = 6
local WIDTH, ROW_H, ROW_GAP, ICON_SIZE = 480, 58, 6, 32

-- "2.10.0" is newer than "2.9.1"
local function Newer(a, b)
    local function parts(v)
        local x, y, z = tostring(v):match("^(%d+)%.?(%d*)%.?(%d*)")
        return { tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0 }
    end
    a, b = parts(a), parts(b)
    for i = 1, 3 do if a[i] ~= b[i] then return a[i] > b[i] end end
    return false
end

-- The rows for everything after version `since`, or only the newest version without one.
function News.Since(since)
    local out = {}
    for i, v in ipairs(News.LIST) do
        if since and not Newer(v.version, since) or not since and i > 1 then break end
        for _, item in ipairs(v.items) do
            if #out < MAX_ROWS then out[#out + 1] = item end
        end
    end
    return out
end

local function Row(f, item, y)
    local r = CreateFrame("Frame", nil, f)
    r:SetSize(WIDTH - 40, ROW_H)
    r:SetPoint("TOPLEFT", 20, y)
    Glass.Panel(r):SetColors({ 1, 1, 1, .05 }, { 1, 1, 1, .03 }, ROW_H)
    local icon = r:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("LEFT", 12, 0)
    icon:SetTexture(item.icon or 134400)
    icon:SetTexCoord(.07, .93, .07, .93)
    Glass.RoundIcon(r, icon)
    local name = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, 4)
    name:SetText(item.name)
    local text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
    text:SetPoint("RIGHT", r, "RIGHT", item.tab and -106 or -12, 0)
    text:SetJustifyH("LEFT")
    text:SetText(item.text)
    if item.tab then
        local btn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        btn:SetSize(84, 22)
        btn:SetPoint("RIGHT", -10, 0)
        btn:SetText("Settings")
        btn:SetScript("OnClick", function()
            f:Hide()
            ns.Options:Open(item.tab)
        end)
        r.settings = btn
    end
    return r
end

function News:Create(since)
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "MageKitNews", UIParent)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 80)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "MageKitNews")   -- Esc closes it

    local shadow = Glass.Halo(f)
    shadow:SetAllPoints(f)
    shadow:SetColor(unpack(Glass.colors.shadow))
    local bg = Glass.Panel(f)
    ns.Welcome.Title(f, 20, -18, "Version " .. News.LIST[1].version, "What's new in MageKit")

    f.rows = {}
    for i, item in ipairs(News.Since(since)) do
        f.rows[i] = Row(f, item, -78 - (i - 1) * (ROW_H + ROW_GAP))
    end

    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(84, 22)
    close:SetPoint("BOTTOMRIGHT", -20, 16)
    close:SetText("Got it")
    close:SetScript("OnClick", function() f:Hide() end)
    local note = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("LEFT", f, "BOTTOMLEFT", 20, 27)
    note:SetText("Open this again with /magekit news.")

    local height = 78 + #f.rows * (ROW_H + ROW_GAP) + 50
    f:SetSize(WIDTH, height)
    bg:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], height)
    self.frame = f
    return f
end

function News:Show(since) self:Create(since):Show() end

-- On login, after an update. Someone new to MageKit gets the welcome window instead.
-- In combat it waits for the next login.
function News:MaybeShow(db, isNew)
    local now, seen = News.LIST[1].version, db.newsSeen
    if isNew then db.newsSeen = now return end
    if seen and not Newer(now, seen) or InCombatLockdown() then return end
    db.newsSeen = now
    self:Show(seen)
end
