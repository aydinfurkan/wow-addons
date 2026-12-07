-- MageKit: welcome. A Glass window that pops up once (first login with MageKit)
-- and lists every feature: icon, one line, an On switch and a Settings button
-- that opens its options tab. The main MageKit options page shows the same list.
-- /magekit welcome (or "Show welcome" on the options page) opens it again.
local _, ns = ...
local Glass = ns.Glass

local Welcome = {}
ns.Welcome = Welcome

local ICON = "Interface\\Icons\\"
Welcome.LOGO = ICON .. "Spell_Holy_MagicalSentry"
-- One icon per feature, by its tab name.
Welcome.ICONS = {
    ["Macros"] = ICON .. "Spell_Arcane_PortalStormwind",
    ["Quick Buff"] = ICON .. "Spell_Holy_ArcaneIntellect",
    ["Reagents"] = ICON .. "INV_Misc_Dust_01",
    ["Reminder"] = ICON .. "INV_Misc_Dust_01",
    ["Range"] = ICON .. "INV_Misc_Spyglass_02",
    ["Barrier"] = ICON .. "Spell_Ice_Lament",
}

local ROW_H, ROW_GAP, ICON_SIZE = 50, 6, 36

-- A feature list: one soft row per feature. Returns the list's height and a
-- function that sets every switch from the saved settings.
-- onSettings(name) runs when a row's Settings button is clicked.
function Welcome.Rows(parent, x, y, width, onSettings)
    local rows = {}
    for i, ft in ipairs(ns.FEATURES) do
        local r = CreateFrame("Frame", nil, parent)
        r:SetSize(width, ROW_H)
        r:SetPoint("TOPLEFT", x, y - (i - 1) * (ROW_H + ROW_GAP))
        local bg = Glass.Panel(r)
        bg:SetColors({ 1, 1, 1, .05 }, { 1, 1, 1, .03 }, ROW_H)

        local icon = r:CreateTexture(nil, "ARTWORK")
        icon:SetSize(ICON_SIZE, ICON_SIZE)
        icon:SetPoint("LEFT", 8, 0)
        icon:SetTexture(Welcome.ICONS[ft.name] or 134400)
        icon:SetTexCoord(.07, .93, .07, .93)
        Glass.RoundIcon(r, icon)

        local name = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
        name:SetText(ft.name)
        local desc = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        desc:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
        desc:SetPoint("RIGHT", r, "RIGHT", -170, 0)
        desc:SetJustifyH("LEFT")
        desc:SetText(ft.desc)

        local btn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        btn:SetSize(84, 22)
        btn:SetPoint("RIGHT", -10, 0)
        btn:SetText("Settings")
        btn:SetScript("OnClick", function() onSettings(ft.name) end)

        local cb = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("RIGHT", btn, "LEFT", -40, 0)
        local on = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        on:SetPoint("LEFT", cb, "RIGHT", 1, 0)
        on:SetText("On")
        cb:SetHitRectInsets(0, -26, 0, 0)
        cb:SetScript("OnClick", function(self)
            ft.set(self:GetChecked() and true or false)
            ns.Options.Changed()
        end)
        rows[ft.name] = { frame = r, check = cb, icon = icon }
    end
    local function refresh()
        for _, ft in ipairs(ns.FEATURES) do
            local row = rows[ft.name]
            local isOn = ft.get() and true or false
            row.check:SetChecked(isOn)
            row.icon:SetDesaturated(not isOn)
        end
    end
    return #ns.FEATURES * (ROW_H + ROW_GAP) - ROW_GAP, refresh, rows
end

-- The big "Welcome to MageKit" title with the MageKit icon, shared by the
-- window and the options page. Returns the subtitle font string.
function Welcome.Title(parent, x, y, subText)
    local logo = parent:CreateTexture(nil, "ARTWORK")
    logo:SetSize(44, 44)
    logo:SetPoint("TOPLEFT", x, y)
    logo:SetTexture(Welcome.LOGO)
    logo:SetTexCoord(.07, .93, .07, .93)
    Glass.RoundIcon(parent, logo)
    local title = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -2)
    title:SetText("Welcome to MageKit")
    local sub = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    sub:SetTextColor(.71, .69, .77)
    sub:SetText(subText)
    return sub
end

local WIDTH = 600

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
    bg:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], height)
    f:SetScript("OnShow", refresh)
    self.frame, self.refresh = f, refresh
    return f
end

function Welcome:Show()
    self:Create():Show()
    self.refresh()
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
