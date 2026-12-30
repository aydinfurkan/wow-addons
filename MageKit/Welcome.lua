-- MageKit: welcome. A Glass window that pops up once (first login with MageKit)
-- and lists every feature: icon, one line, an On switch and a Settings button
-- that opens its options tab. The main MageKit options page shows the same list.
-- /magekit welcome (or "Show welcome" on the options page) opens it again.
local _, ns = ...
local Glass = ns.Glass
local Util = ns.Util

local Welcome = {}
ns.Welcome = Welcome

local ICON = "Interface\\Icons\\"
Welcome.LOGO = "Interface\\AddOns\\MageKit\\Media\\Logo"   -- the MageKit logo (mage hat)
-- One icon per feature, by its tab name.
Welcome.ICONS = {
    ["Macros"] = ICON .. "Spell_Arcane_PortalStormwind",
    ["Quick Buff"] = ICON .. "Spell_Holy_ArcaneIntellect",
    ["Curse Squares"] = ICON .. "Spell_Nature_RemoveCurse",
    ["Reagents"] = ICON .. "INV_Misc_Dust_01",
    ["Reminder"] = ICON .. "INV_Misc_Dust_01",
    ["Range"] = ICON .. "INV_Misc_Spyglass_02",
    ["Barrier"] = ICON .. "Spell_Ice_Lament",
    ["Arcane Blast"] = ICON .. "Spell_Arcane_Blast",
    ["Scrolls"] = ICON .. "INV_Scroll_11",
    ["Spell Overlay"] = ICON .. "Spell_Nature_StarFall",
}

-- A picture of each feature from Furkan's in-game screenshots (256x128,
-- made by docs/media/magekit_welcome.py). Reminder has none: it shows the
-- reagent icons themselves.
local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"
Welcome.PICTURES = {
    ["Macros"] = MEDIA .. "WelcomeMacros",
    ["Quick Buff"] = MEDIA .. "WelcomeQuickBuff",
    ["Range"] = MEDIA .. "WelcomeRange",
    ["Barrier"] = MEDIA .. "WelcomeBarrier",
}
local REAGENTS = { 17020, 17031, 17032 }   -- Arcane Powder, Rune of Teleportation, Rune of Portals

local ROW_H, ROW_GAP, ICON_SIZE = 76, 6, 18
local PIC_W, PIC_H = 136, 68

-- The picture box at the left of a row. Returns the textures to grey out when off.
local function Picture(r, name)
    local box = CreateFrame("Frame", nil, r)
    box:SetSize(PIC_W, PIC_H)
    box:SetPoint("LEFT", 4, 0)
    local bg = Glass.Panel(box)
    bg:SetColors({ 0, 0, 0, .35 }, { 0, 0, 0, .45 }, PIC_H)
    local greys = {}
    if Welcome.PICTURES[name] then
        local pic = box:CreateTexture(nil, "ARTWORK")
        pic:SetSize(PIC_W, PIC_W / 2)
        pic:SetPoint("CENTER")
        pic:SetTexture(Welcome.PICTURES[name])
        greys[1] = pic
    elseif name == "Arcane Blast" then
        -- A small drawing of the bar: 3 of 4 stacks lit, the time line under them.
        local B = ns.Blast
        local num = box:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        num:SetPoint("CENTER", -50, 4)
        num:SetText("3")
        num:SetTextColor(1, .65, .95)
        for i = 1, B.MAX do
            local t = box:CreateTexture(nil, "ARTWORK")
            t:SetSize(20, 10)
            t:SetPoint("CENTER", -32 + i * 23, 6)
            t:SetTexture("Interface\\Buttons\\WHITE8x8")
            if i <= 3 then t:SetVertexColor(B.StackColor(i)) else t:SetVertexColor(1, 1, 1, .1) end
            greys[#greys + 1] = t
        end
        local track = box:CreateTexture(nil, "ARTWORK")
        track:SetSize(89, 2)
        track:SetPoint("LEFT", box, "CENTER", -35, -6)
        track:SetColorTexture(1, 1, 1, .12)
        local line = box:CreateTexture(nil, "ARTWORK", nil, 1)
        line:SetSize(56, 2)
        line:SetPoint("LEFT", track, "LEFT")
        line:SetTexture("Interface\\Buttons\\WHITE8x8")
        line:SetVertexColor(1, .45, .85)
        greys[#greys + 1] = line
    elseif name == "Scrolls" then
        -- Three bag slots, the middle one an untranslated scroll with its glow.
        for i = 1, 3 do
            local t = box:CreateTexture(nil, "ARTWORK")
            t:SetSize(26, 26)
            t:SetPoint("CENTER", (i - 2) * 32, 8)
            t:SetTexture(i == 2 and (ICON .. "INV_Scroll_11") or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
            t:SetTexCoord(.07, .93, .07, .93)
            Glass.RoundIcon(box, t)
            greys[#greys + 1] = t
            if i == 2 then
                local g = box:CreateTexture(nil, "OVERLAY")
                g:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
                g:SetBlendMode("ADD")
                g:SetSize(48, 48)
                g:SetPoint("CENTER", t)
                g:SetVertexColor(.70, .45, 1)
                greys[#greys + 1] = g
            end
        end
        local hint = box:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        hint:SetPoint("BOTTOM", 0, 7)
        hint:SetTextColor(.75, .6, 1)
        hint:SetText("Right-click: Comprehend")
    elseif name == "Curse Squares" then
        -- Four squares, the second one cursed.
        for i = 1, 4 do
            local t = box:CreateTexture(nil, "ARTWORK")
            t:SetSize(24, 24)
            t:SetPoint("CENTER", (i - 2.5) * 30, 0)
            t:SetTexture(ICON .. (i == 2 and "Spell_Shadow_CurseOfTounges" or "Spell_Nature_RemoveCurse"))
            t:SetTexCoord(.07, .93, .07, .93)
            t:SetAlpha(i == 2 and 1 or .25)
            Glass.RoundIcon(box, t)
            greys[#greys + 1] = t
            if i == 2 then
                local g = box:CreateTexture(nil, "OVERLAY")
                g:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
                g:SetBlendMode("ADD")
                g:SetSize(45, 45)
                g:SetPoint("CENTER", t)
                g:SetVertexColor(unpack(ns.Curses.COLOR))
                greys[#greys + 1] = g
            end
        end
    elseif name == "Spell Overlay" then
        -- The Missile Barrage art left and right of Arcane Missiles, its countdown layer part way down.
        local O = ns.Overlay
        for i, flip in ipairs({ false, true }) do
            -- the whole art, and the countdown layer over it (70% left)
            for _, cut in ipairs({ 1, .7 }) do
                local t = box:CreateTexture(nil, cut < 1 and "OVERLAY" or "ARTWORK")
                t:SetSize(30, 60 * cut)
                t:SetPoint("CENTER", i == 1 and -40 or 40, 0)
                t:SetTexture(O.ART.arcane_missiles)
                local lo, hi = (1 - cut) / 2, (1 + cut) / 2
                if flip then t:SetTexCoord(1, 0, lo, hi) else t:SetTexCoord(0, 1, lo, hi) end
                t:SetBlendMode("ADD")
                if cut < 1 then t:SetAlpha(O.CD_ALPHA) end
                greys[#greys + 1] = t
            end
        end
        local _, icon = Util.SpellNameIcon(O.SPELLS.missiles)
        local b = box:CreateTexture(nil, "ARTWORK")
        b:SetSize(26, 26)
        b:SetPoint("CENTER")
        b:SetTexture(icon or 136096)
        b:SetTexCoord(.07, .93, .07, .93)
        Glass.RoundIcon(box, b)
        greys[#greys + 1] = b
    else
        -- Reminder: the reagents it watches, as their bag icons.
        for i, id in ipairs(REAGENTS) do
            local t = box:CreateTexture(nil, "ARTWORK")
            t:SetSize(28, 28)
            t:SetPoint("CENTER", (i - 2) * 34, 8)
            t:SetTexture((ns.Supplies.ItemIcon and ns.Supplies.ItemIcon(id)) or 134400)
            t:SetTexCoord(.07, .93, .07, .93)
            Glass.RoundIcon(box, t)
            greys[#greys + 1] = t
        end
        local warn = box:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        warn:SetPoint("BOTTOM", 0, 7)
        warn:SetTextColor(1, .45, .2)
        warn:SetText("Buy Arcane Powder")
    end
    return greys
end

-- A feature list: one soft row per feature, with its picture. Returns the
-- list's height and a function that greys the pictures of features that are
-- off (the switches follow the options' own refresh).
-- onSettings(name) runs when a row's Settings button is clicked.
function Welcome.Rows(parent, x, y, width, onSettings)
    local rows = {}
    for i, ft in ipairs(ns.FEATURES) do
        local r = CreateFrame("Frame", nil, parent)
        r:SetSize(width, ROW_H)
        r:SetPoint("TOPLEFT", x, y - (i - 1) * (ROW_H + ROW_GAP))
        local bg = Glass.Panel(r)
        bg:SetColors({ 1, 1, 1, .05 }, { 1, 1, 1, .03 }, ROW_H)

        local greys = Picture(r, ft.name)

        local icon = r:CreateTexture(nil, "ARTWORK")
        icon:SetSize(ICON_SIZE, ICON_SIZE)
        icon:SetPoint("TOPLEFT", PIC_W + 16, -14)
        icon:SetTexture(Welcome.ICONS[ft.name] or 134400)
        icon:SetTexCoord(.07, .93, .07, .93)
        Glass.RoundIcon(r, icon)
        greys[#greys + 1] = icon

        local name = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        name:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        name:SetText(ft.name)
        local desc = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        desc:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -6)
        desc:SetPoint("RIGHT", r, "RIGHT", -160, 0)
        desc:SetJustifyH("LEFT")
        desc:SetText(ft.desc)

        local btn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        btn:SetSize(84, 22)
        btn:SetPoint("RIGHT", -10, 0)
        btn:SetText("Settings")
        btn:SetScript("OnClick", function() onSettings(ft.name) end)

        -- The same on / off switch as the options tabs, no label.
        local sw = ns.Options.Switch(r, "", nil, 0, 0, ft.get, ft.set)
        sw:ClearAllPoints()
        sw:SetPoint("RIGHT", btn, "LEFT", -14, 0)
        sw:SetHitRectInsets(-4, -4, -4, -4)
        rows[ft.name] = { frame = r, switch = sw, icon = icon, greys = greys }
    end
    local function refresh()
        for _, ft in ipairs(ns.FEATURES) do
            local off = not ft.get()
            for _, t in ipairs(rows[ft.name].greys) do t:SetDesaturated(off) end
        end
    end
    return #ns.FEATURES * (ROW_H + ROW_GAP) - ROW_GAP, refresh, rows
end

-- The big "Welcome to MageKit" title with the MageKit icon, shared by the
-- window and the options page. Returns the subtitle font string.
function Welcome.Title(parent, x, y, subText)
    local logo = parent:CreateTexture(nil, "ARTWORK")
    logo:SetSize(52, 52)
    logo:SetPoint("TOPLEFT", x, y + 4)
    ns.Theme.Logo(logo)
    local title = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -2)
    title:SetText("Welcome to MageKit")
    local sub = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    sub:SetTextColor(.71, .69, .77)
    sub:SetText(subText)
    return sub
end

local WIDTH = 640

function Welcome:Create()
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "MageKitWelcome", UIParent)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 40)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "MageKitWelcome")   -- Esc closes it

    local shadow = Glass.Halo(f)
    shadow:SetAllPoints(f)
    shadow:SetColor(unpack(Glass.colors.shadow))
    local bg = Glass.Panel(f)

    Welcome.Title(f, 20, -18, "Mage helper for WoW Forever. Here is what it does.")
    ns.Options.ThemePicker(f, 410, -22)
    local h, refresh = Welcome.Rows(f, 20, -78, WIDTH - 40, function(name)
        f:Hide()
        ns.Options:Open(name)
    end)

    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(84, 22)
    close:SetPoint("BOTTOMRIGHT", -20, 16)
    close:SetText("Got it")
    close:SetScript("OnClick", function() f:Hide() end)

    local note = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("LEFT", f, "BOTTOMLEFT", 20, 27)
    note:SetText("Open this again with /magekit welcome. All options: /magekit.")

    local height = 78 + h + 56
    f:SetSize(WIDTH, height)
    ns.Theme.Decorate(f, { scale = 1.6, lights = true, flakes = 40, figure = 56, paint = function()
        local col = Glass.Colors(f)
        shadow:SetColor(unpack(col.shadow))
        bg:SetColors(col.normal[1], col.normal[2], height)
    end })
    f:SetScript("OnShow", refresh)
    self.frame, self.refresh = f, refresh
    return f
end

function Welcome:Show()
    self:Create():Show()
    ns.Options.RefreshAll()
end

function Welcome:Refresh()
    if self.frame and self.frame:IsShown() then self.refresh() end
end

-- On login: once per account, the first time MageKit runs.
function Welcome:MaybeShow(db)
    if db.welcomeSeen then return end
    db.welcomeSeen = true
    self:Show()
end
