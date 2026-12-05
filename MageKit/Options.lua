-- MageKit: options page (Esc > Options > AddOns > MageKit, or /magekit).
local addonName, ns = ...
local Util = ns.Util

local Options = {}
ns.Options = Options

local BACKDROP_TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil
local SLIDER_BACKDROP = {
    bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
    edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
    tile = true, tileSize = 8, edgeSize = 8,
    insets = { left = 3, right = 3, top = 6, bottom = 6 },
}

local panel, category
local refreshers = {}
local function OnRefresh(fn) refreshers[#refreshers + 1] = fn end
local function RefreshAll() for _, fn in ipairs(refreshers) do fn() end end

-- Apply a change: settings take effect right away (out of combat).
local function Changed()
    RefreshAll()
    if ns.QuickBuff.button then ns.QuickBuff:ApplyLayout() end
end

-- ---------------------------------------------------------------------------
-- Widgets
-- ---------------------------------------------------------------------------

local function Header(parent, text, x, y)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

local function Check(parent, text, desc, x, y, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x, y)
    cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.label:SetText(text)
    cb:SetHitRectInsets(0, -math.max(cb.label:GetStringWidth() + 8, 120), 0, 0)
    if desc then
        cb.desc = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        cb.desc:SetPoint("TOPLEFT", cb.label, "BOTTOMLEFT", 0, -2)
        cb.desc:SetWidth(270)
        cb.desc:SetJustifyH("LEFT")
        cb.desc:SetText(desc)
    end
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); Changed() end)
    OnRefresh(function() cb:SetChecked(get() and true or false) end)
    function cb:SetUsable(on)
        self:SetEnabled(on)
        self.label:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
    end
    return cb
end

-- A row of checkboxes acting as radio buttons.
local function Radio(parent, label, x, y, choices, get, set)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(label)
    local cx = x
    for _, c in ipairs(choices) do
        local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        cb:SetSize(22, 22)
        cb:SetPoint("TOPLEFT", cx, y - 16)
        local t = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        t:SetPoint("LEFT", cb, "RIGHT", 0, 0)
        t:SetText(c.text)
        cb:SetHitRectInsets(0, -(t:GetStringWidth() + 4), 0, 0)
        cb:SetScript("OnClick", function() set(c.value); Changed() end)
        OnRefresh(function() cb:SetChecked(get() == c.value) end)
        cx = cx + 30 + t:GetStringWidth()
    end
end

local function Slider(parent, text, x, y, minV, maxV, step, get, set, fmt)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(240, 40)
    holder:SetPoint("TOPLEFT", x, y)
    local label = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", 2, 0)
    label:SetText(text)
    local value = holder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    value:SetPoint("TOPRIGHT", -2, 0)

    local s = CreateFrame("Slider", nil, holder, BACKDROP_TEMPLATE)
    s:SetOrientation("HORIZONTAL")
    s:SetHeight(17)
    s:SetPoint("TOPLEFT", 0, -17)
    s:SetPoint("TOPRIGHT", 0, -17)
    s:SetHitRectInsets(0, 0, -6, -6)
    if s.SetBackdrop then s:SetBackdrop(SLIDER_BACKDROP) end
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)

    local function show(v) value:SetText(fmt and fmt(v) or tostring(v)) end
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        show(v)
        if self.updating or get() == v then return end
        set(v)
        Changed()
    end)
    s:SetScript("OnMouseWheel", function(self, delta)
        if self:IsEnabled() then self:SetValue(self:GetValue() + delta * step) end
    end)
    function holder:SetUsable(on)
        if on then s:Enable() else s:Disable() end
        label:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
    end
    OnRefresh(function()
        s.updating = true
        s:SetValue(get())
        s.updating = false
        show(get())
    end)
    return holder
end

-- ---------------------------------------------------------------------------
-- Page
-- ---------------------------------------------------------------------------

local function db() return ns.db end

local ICON_SIZE = 40

local function Build()
    local p = CreateFrame("Frame")
    p.name = "MageKit"
    p:Hide()

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("MageKit")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("Quick Buff: one button that casts your next missing mage buff on you or your party. Right-click it to open these options.")

    local L = 16

    -- Left column: the button
    Header(p, "Button", L, -70)
    Check(p, "Show Quick Buff", nil, L, -96,
        function() return db().shown end, function(v) db().shown = v end)
    local pin = Check(p, "Pin under party frames", "Sits under your bottom party frame, or your player frame when solo.", L, -122,
        function() return db().anchor == "party" end,
        function(v) db().anchor = v and "party" or "free"; if not v then db().locked = false end end)
    local lock = Check(p, "Lock position", "Unpin and unlock to drag the button anywhere.", L, -172,
        function() return db().locked end, function(v) db().locked = v end)
    Slider(p, "Button height", L + 4, -222, 20, 60, 1,
        function() return db().size end, function(v) db().size = v end)
    local ox = Slider(p, "Offset X (pinned)", L + 4, -268, -200, 200, 1,
        function() return db().anchorX end, function(v) db().anchorX = v end)
    local oy = Slider(p, "Offset Y (pinned)", L + 4, -314, -200, 200, 1,
        function() return db().anchorY end, function(v) db().anchorY = v end)
    OnRefresh(function()
        local pinned = db().anchor == "party"
        lock:SetUsable(not pinned)
        ox:SetUsable(pinned)
        oy:SetUsable(pinned)
    end)

    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(140, 22)
    reset:SetPoint("TOPLEFT", L, -380)
    reset:SetText("Reset to defaults")
    reset:SetScript("OnClick", function()
        if InCombatLockdown() then return end
        ns.ResetSettings()
        Changed()
    end)

    -- Right column: the macros, as icons to drag to an action bar
    local R = 330
    Header(p, "Macros", R, -70)
    local hint = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", R, -94)
    hint:SetWidth(280)
    hint:SetJustifyH("LEFT")
    hint:SetText("Drag an icon to your action bar.")
    for i, m in ipairs(ns.MACRO_LIST) do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(ICON_SIZE, ICON_SIZE)
        b:SetPoint("TOPLEFT", R + (i - 1) * 90 + 20, -116)
        b:RegisterForDrag("LeftButton")
        b:RegisterForClicks("LeftButtonUp")
        local tex = b:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints()
        local border = b:CreateTexture(nil, "OVERLAY")
        border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        border:SetPoint("CENTER")
        border:SetSize(ICON_SIZE * 1.7, ICON_SIZE * 1.7)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        local label = p:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOP", b, "BOTTOM", 0, -4)
        label:SetText(m.name)
        local function pickup() ns.PickupMacro(m.key) end
        b:SetScript("OnDragStart", pickup)
        b:SetScript("OnClick", pickup)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(m.name)
            GameTooltip:AddLine(m.desc, 1, 1, 1, true)
            GameTooltip:AddLine("Drag to your action bar.", 0.5, 0.8, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        OnRefresh(function() tex:SetTexture(m.icon() or 134400) end)
    end

    local note = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", L, -412)
    note:SetWidth(600)
    note:SetJustifyH("LEFT")
    note:SetText("Pick your buffs on the Buffs page, and how much water, food, gems and reagents to keep on the Supplies page (under MageKit in the list on the left).\nKeybind: Options > Keybindings > AddOns > MageKit > Quick Buff. Quick Buff works out of combat only.")

    p:SetScript("OnShow", RefreshAll)
    return p
end

-- ---------------------------------------------------------------------------
-- Buffs page: click the icons to choose what Quick Buff keeps up
-- ---------------------------------------------------------------------------


-- A clickable spell icon. selected() says if it's on; click() toggles it.
local function SpellIcon(parent, spellID, fallbackLabel, x, y, selected, click)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ICON_SIZE, ICON_SIZE)
    b:SetPoint("TOPLEFT", x, y)

    local name, icon = Util.SpellNameIcon(spellID)
    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:SetTexture(icon or 134400)

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    border:SetBlendMode("ADD")
    border:SetPoint("CENTER")
    border:SetSize(ICON_SIZE * 1.8, ICON_SIZE * 1.8)

    local check = b:CreateTexture(nil, "OVERLAY", nil, 2)
    check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetSize(20, 20)
    check:SetPoint("BOTTOMRIGHT", 6, -6)

    local label = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("TOP", b, "BOTTOM", 0, -4)
    label:SetWidth(ICON_SIZE + 34)
    label:SetText(name or fallbackLabel)

    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    local function paint()
        local on = selected()
        tex:SetDesaturated(not on)
        tex:SetVertexColor(on and 1 or 0.6, on and 1 or 0.6, on and 1 or 0.6)
        border:SetShown(on)
        check:SetShown(on)
        label:SetFontObject(on and "GameFontHighlightSmall" or "GameFontDisableSmall")
    end
    OnRefresh(paint)

    b:SetScript("OnClick", function()
        if InCombatLockdown() then return end
        click()
        Changed()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(spellID) else GameTooltip:AddLine(name or fallbackLabel) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(selected() and "On: click to turn off" or "Off: click to turn on", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function GroupLabel(parent, text, x, y)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
end

local function BuildBuffs()
    local p = CreateFrame("Frame")
    p.name = "Buffs"
    p.parent = "MageKit"
    p:Hide()

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("MageKit Buffs")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("Click an icon to choose what Quick Buff keeps up. Lit icons are on.")

    local X, STEP = 24, 90

    -- Intellect: single and group version
    GroupLabel(p, "Intellect", 16, -70)
    SpellIcon(p, 10157, "Arcane Intellect", X, -92,
        function() return db().enabled.intellect end,
        function() db().enabled.intellect = not db().enabled.intellect end)
    SpellIcon(p, 23028, "Arcane Brilliance", X + STEP, -92,
        function() return db().enabled.intellect and db().useBrilliance end,
        function()
            if not db().enabled.intellect then db().enabled.intellect = true; db().useBrilliance = true
            else db().useBrilliance = not db().useBrilliance end
        end)

    -- Armor: pick one (click the lit one to turn armor off)
    GroupLabel(p, "Armor (pick one)", 16 + STEP * 3, -70)
    local armors = { { "mage", 22783, "Mage Armor" }, { "ice", 10220, "Ice Armor" }, { "frost", 7301, "Frost Armor" } }
    for i, a in ipairs(armors) do
        SpellIcon(p, a[2], a[3], X + STEP * (2 + i), -92,
            function() return db().enabled.armor and db().choice.armor == a[1] end,
            function()
                if db().enabled.armor and db().choice.armor == a[1] then db().enabled.armor = false
                else db().enabled.armor = true; db().choice.armor = a[1] end
            end)
    end

    -- Amplify / Dampen: pick one or none
    GroupLabel(p, "Magic (pick one or none)", 16, -170)
    local magics = { { "amplify", 10170, "Amplify Magic" }, { "dampen", 10174, "Dampen Magic" } }
    for i, m in ipairs(magics) do
        SpellIcon(p, m[2], m[3], X + STEP * (i - 1), -192,
            function() return db().enabled.magic and db().choice.magic == m[1] end,
            function()
                if db().enabled.magic and db().choice.magic == m[1] then db().enabled.magic = false
                else db().enabled.magic = true; db().choice.magic = m[1] end
            end)
    end

    -- Details
    Header(p, "Details", 16, -280)
    local ab = Slider(p, "Arcane Brilliance when this many need it", 20, -308, 1, 5, 1,
        function() return db().groupThreshold end, function(v) db().groupThreshold = v end)
    Slider(p, "Counts as missing with less than", 20, -356, 0, 30, 1,
        function() return db().expireMinutes end, function(v) db().expireMinutes = v end,
        function(v) return v == 0 and "only when gone" or (v .. " min") end)
    local melee = Check(p, "Arcane Intellect for warriors and rogues", nil, 330, -306,
        function() return not db().skipManaless end, function(v) db().skipManaless = not v end)
    Check(p, "Buff my target outside the group", "Once your group has everything.", 330, -336,
        function() return db().buffTarget end, function(v) db().buffTarget = v end)
    Check(p, "Cover the whole raid", "Off: only your own party in a raid.", 330, -386,
        function() return db().scanRaid end, function(v) db().scanRaid = v end)
    OnRefresh(function()
        melee:SetUsable(db().enabled.intellect)
        ab:SetUsable(db().enabled.intellect and db().useBrilliance)
    end)

    p:SetScript("OnShow", RefreshAll)
    return p
end

-- ---------------------------------------------------------------------------
-- Supplies page: how many to keep of each conjured item and reagent
-- ---------------------------------------------------------------------------

local function BuildSupplies()
    local p = CreateFrame("Frame")
    p.name = "Supplies"
    p.parent = "MageKit"
    p:Hide()

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("MageKit Supplies")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(600)
    sub:SetJustifyH("LEFT")
    sub:SetText("Once everyone has their buffs, Quick Buff conjures what you have less of than this, and shows your counts when all is set. 0 = off.")

    local function keepSlider(key, label, x, y, step)
        local S = ns.Supplies
        return Slider(p, label, x, y, 0, S.MAX_KEEP[key], step,
            function() return db().keep[key] or S.DEFAULT_KEEP[key] end,
            function(v) db().keep[key] = v end,
            function(v) return v == 0 and "off" or tostring(v) end)
    end

    Header(p, "Conjure below", 16, -84)
    keepSlider("gem", "Mana gems", 20, -112, 1)
    keepSlider("water", "Water", 20, -160, 5)
    keepSlider("food", "Food", 20, -208, 5)

    Header(p, "Buy below", 330, -84)
    keepSlider("powder", "Arcane Powder", 334, -112, 5)
    keepSlider("teleport", "Rune of Teleportation", 334, -160, 1)
    keepSlider("portal", "Rune of Portals", 334, -208, 1)
    Check(p, "Remind me in cities", "When you enter a capital with a reagent below its amount, once per visit.", 330, -262,
        function() return db().cityReminder end, function(v) db().cityReminder = v end)

    p:SetScript("OnShow", RefreshAll)
    return p
end

local buffsPanel, suppliesPanel

function Options:Init()
    panel = Build()
    buffsPanel = BuildBuffs()
    suppliesPanel = BuildSupplies()
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "MageKit")
        if Settings.RegisterCanvasLayoutSubcategory then
            Settings.RegisterCanvasLayoutSubcategory(category, buffsPanel, "Buffs")
            Settings.RegisterCanvasLayoutSubcategory(category, suppliesPanel, "Supplies")
        end
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        InterfaceOptions_AddCategory(buffsPanel)
        InterfaceOptions_AddCategory(suppliesPanel)
    end
end

function Options:Refresh()
    if panel and panel:IsShown() then RefreshAll() end
end

function Options:Open()
    if not panel then
        -- never built: MageKit stays off on characters that aren't mages
        Util.Print("MageKit only runs on mages.")
        return
    end
    if InCombatLockdown() then
        Util.Print("Options open after combat.")
        return
    end
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category.GetID and category:GetID() or category.ID)
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end

-- Addon compartment (the addons button by the minimap), if the client has it.
function MageKit_OpenOptions() Options:Open() end
