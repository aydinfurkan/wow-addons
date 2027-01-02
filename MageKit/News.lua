-- MageKit: What's new. A parchment scroll with the MageKit logo as its seal, shown once
-- after an update: a picture and what that version brought. Missed a few versions? It
-- lists those too. Textures: docs/media/magekit_news.py.
-- /magekit news opens it again.
local _, ns = ...

local News = {}
ns.News = News

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"

-- Newest first. Every release gets an entry here (the tests check that the first one
-- is the .toc's version). Keep it short: one row per thing a player notices.
--   name, text (up to 3 lines); tab = the options tab the Settings button opens (optional)
--   picture = { texture, width, height, right, bottom } (optional; right and bottom are
--   where the picture ends in the texture, 0 to 1). Only the newest item shows its picture.
News.LIST = {
    { version = "2.1.1", items = {
        { name = "Heating Up: a ring per stack",
          text = "Heating Up shows one fire ring per stack, so you can count 1, 2 or 3. The game draws it, so it shows your real stacks in combat too.",
          tab = "Spell Overlay" },
    } },
    { version = "2.1.0", items = {
        { name = ns.Trade.ABOUT.name, text = ns.Trade.ABOUT.text, picture = ns.Trade.ABOUT.picture, tab = "Trade" },
    } },
}

local MAX_ITEMS = 6
-- The paper's texture is PAPER wide, its soft shadow at both sides included. The rolls
-- at the top and bottom stick out past the sheet.
local WIDTH, PAPER, ROD, SEAL = 452, 440, 56, 72
local PICTURE, TEXT = 336, 340
local INK, FADED = { .20, .12, .05 }, { .42, .30, .16 }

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

-- The items for everything after version `since`, or only the newest version without one.
function News.Since(since)
    local out = {}
    for i, v in ipairs(News.LIST) do
        if since and not Newer(v.version, since) or not since and i > 1 then break end
        for _, item in ipairs(v.items) do
            if #out < MAX_ITEMS then out[#out + 1] = item end
        end
    end
    return out
end

-- Ink on paper: dark text, no shadow.
local function Ink(f, font, y, text, color)
    local t = f:CreateFontString(nil, "ARTWORK", font)
    t:SetPoint("TOP", 0, y)
    t:SetWidth(TEXT)
    t:SetTextColor(unpack(color or INK))
    t:SetShadowColor(0, 0, 0, 0)
    t:SetText(text)
    return t
end

local function Texture(f, layer, file, sub)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(MEDIA .. file)
    return t
end

local function TextButton(f, text, onClick)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(100, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

function News:Create(since)
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "MageKitNews", UIParent)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 60)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "MageKitNews")   -- Esc closes it

    local y = -ROD - 4
    Ink(f, "GameFontNormalHuge", y, "What's new in MageKit")
    y = y - 26
    Ink(f, "GameFontHighlightSmall", y, "Version " .. News.LIST[1].version, FADED)
    y = y - 24

    f.items = News.Since(since)
    local tab
    for i, item in ipairs(f.items) do
        local p = i == 1 and item.picture
        if p then
            local h = math.floor(PICTURE * p[3] / p[2] + .5)
            local edge = f:CreateTexture(nil, "ARTWORK")
            edge:SetColorTexture(.35, .23, .09, 1)
            edge:SetSize(PICTURE + 4, h + 4)
            edge:SetPoint("TOP", 0, y)
            local pic = f:CreateTexture(nil, "ARTWORK", nil, 1)
            pic:SetTexture(p[1])
            pic:SetTexCoord(0, p[4], 0, p[5])
            pic:SetSize(PICTURE, h)
            pic:SetPoint("TOP", 0, y - 2)
            f.picture = pic
            y = y - h - 16
        end
        Ink(f, "GameFontNormal", y, item.name)
        y = y - 18
        Ink(f, "GameFontHighlight", y, item.text)
        y = y - 48
        tab = tab or item.tab
    end

    y = y - 2
    local close = TextButton(f, "Got it", function() f:Hide() end)
    if tab then
        f.settings = TextButton(f, "Settings", function()
            f:Hide()
            ns.Options:Open(tab)
        end)
        f.settings:SetPoint("TOPRIGHT", f, "TOP", -6, y)
        close:SetPoint("TOPLEFT", f, "TOP", 6, y)
    else
        close:SetPoint("TOP", 0, y)
    end
    f:SetSize(WIDTH, 22 - y + 14 + ROD)

    -- The scroll itself: paper, the two rolled ends, the seal on the corner.
    local paper = Texture(f, "BACKGROUND", "NewsPaper")
    paper:SetPoint("TOP", 0, -ROD / 2)
    paper:SetPoint("BOTTOM", 0, ROD / 2)
    paper:SetWidth(PAPER)
    for _, side in ipairs({ "TOP", "BOTTOM" }) do
        local rod = Texture(f, "BORDER", "NewsRod")
        rod:SetSize(WIDTH, ROD)
        rod:SetPoint(side)
    end
    local seal = Texture(f, "OVERLAY", "NewsSeal")
    seal:SetSize(SEAL, SEAL)
    seal:SetPoint("CENTER", f, "BOTTOMRIGHT", -26, 22)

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
