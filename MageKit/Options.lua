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

local function Build()
    local p = CreateFrame("Frame")
    p.name = "MageKit"
    p:Hide()

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("MageKit")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("Quick Buff: one button that casts your next missing mage buff on you or your party.")

    local L, R = 16, 330

    -- Left column: the button
    Header(p, "Button", L, -70)
    Check(p, "Show Quick Buff", nil, L, -96,
        function() return db().shown end, function(v) db().shown = v end)
    local pin = Check(p, "Pin under party frames", "Sits under your bottom party frame, or your player frame when solo.", L, -122,
        function() return db().anchor == "party" end,
        function(v) db().anchor = v and "party" or "free"; if not v then db().locked = false end end)
    local lock = Check(p, "Lock position", "Unpin and unlock to drag the button anywhere.", L, -172,
        function() return db().locked end, function(v) db().locked = v end)
    Check(p, "Hide when everyone is buffed", nil, L, -222,
        function() return db().hideWhenDone end, function(v) db().hideWhenDone = v end)
    Slider(p, "Button size", L + 4, -256, 24, 80, 2,
        function() return db().size end, function(v) db().size = v end)
    local ox = Slider(p, "Offset X (pinned)", L + 4, -302, -200, 200, 1,
        function() return db().anchorX end, function(v) db().anchorX = v end)
    local oy = Slider(p, "Offset Y (pinned)", L + 4, -348, -200, 200, 1,
        function() return db().anchorY end, function(v) db().anchorY = v end)
    OnRefresh(function()
        local pinned = db().anchor == "party"
        lock:SetUsable(not pinned)
        ox:SetUsable(pinned)
        oy:SetUsable(pinned)
    end)

    -- Right column: the buffs
    Header(p, "Buffs", R, -70)
    local ai = Check(p, "Arcane Intellect", nil, R, -96,
        function() return db().enabled.intellect end, function(v) db().enabled.intellect = v end)
    local melee = Check(p, "Also warriors and rogues", nil, R + 20, -120,
        function() return not db().skipManaless end, function(v) db().skipManaless = not v end)
    local ab = Slider(p, "Arcane Brilliance when this many need it", R + 4, -150, 0, 5, 1,
        function() return db().groupThreshold end, function(v) db().groupThreshold = v end,
        function(v) return v == 0 and "never" or tostring(v) end)
    OnRefresh(function()
        local on = db().enabled.intellect
        melee:SetUsable(on)
        ab:SetUsable(on)
    end)

    Radio(p, "Armor to keep up", R, -198, {
        { text = "Mage", value = "mage" }, { text = "Ice", value = "ice" },
        { text = "Frost", value = "frost" }, { text = "Off", value = "off" },
    }, function() return db().enabled.armor and db().choice.armor or "off" end,
       function(v)
           if v == "off" then db().enabled.armor = false
           else db().enabled.armor = true; db().choice.armor = v end
       end)

    Radio(p, "Amplify / Dampen Magic on the group", R, -246, {
        { text = "Amplify", value = "amplify" }, { text = "Dampen", value = "dampen" }, { text = "Off", value = "off" },
    }, function() return db().enabled.magic and db().choice.magic or "off" end,
       function(v)
           if v == "off" then db().enabled.magic = false
           else db().enabled.magic = true; db().choice.magic = v end
       end)

    Slider(p, "Counts as missing with less than", R + 4, -298, 0, 30, 1,
        function() return db().expireMinutes end, function(v) db().expireMinutes = v end,
        function(v) return v == 0 and "only when gone" or (v .. " min") end)
    Check(p, "Buff my target outside the group", "Once your group has everything.", R, -344,
        function() return db().buffTarget end, function(v) db().buffTarget = v end)
    Check(p, "Cover the whole raid", "Off: only your own party in a raid.", R, -394,
        function() return db().scanRaid end, function(v) db().scanRaid = v end)

    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(140, 22)
    reset:SetPoint("TOPLEFT", L, -450)
    reset:SetText("Reset to defaults")
    reset:SetScript("OnClick", function()
        if InCombatLockdown() then return end
        ns.ResetSettings()
        Changed()
    end)

    local note = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", L, -482)
    note:SetText("Keybind: Options > Keybindings > AddOns > MageKit > Quick Buff. Quick Buff works out of combat only.")

    p:SetScript("OnShow", RefreshAll)
    return p
end

function Options:Init()
    panel = Build()
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "MageKit")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function Options:Refresh()
    if panel and panel:IsShown() then RefreshAll() end
end

function Options:Open()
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
