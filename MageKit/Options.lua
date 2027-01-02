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
    if ns.Range.frame then ns.Range:Apply() end
    if ns.Barrier.frame then ns.Barrier:Apply() end
    if ns.Blast.frame then ns.Blast:Apply() end
    if ns.Scrolls.created then ns.Scrolls:Apply() end
    if ns.Trade.created then ns.Trade:Apply() end
    if ns.Overlay.frame then ns.Overlay:Apply() end
    if ns.Curses.sample then ns.Curses:Apply() end
    if ns.Welcome then ns.Welcome:Refresh() end
    ns.FoodList:Refresh()
    if ns.Minimap.button then ns.Minimap:Apply() end
    ns.Theme:Apply()
end
Options.Changed = function() Changed() end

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
        -- Detail goes in a hover tooltip, to keep the page short.
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(text)
            GameTooltip:AddLine(desc, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); Changed() end)
    OnRefresh(function() cb:SetChecked(get() and true or false) end)
    function cb:SetUsable(on)
        self:SetEnabled(on)
        self.label:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
    end
    return cb
end

-- An on / off switch: a rounded track with a sliding knob, green when on, grey
-- when off, with its text on the right. font: the label's font object.
local DOT = "Interface\\AddOns\\MageKit\\Media\\Dot"
local function Switch(parent, text, desc, x, y, get, set, font, w, h)
    w, h = w or 36, h or 18
    local sw = CreateFrame("Button", nil, parent)
    sw:SetSize(w, h)
    sw:SetPoint("TOPLEFT", x, y)
    local parts = {}
    local function piece(layer)
        local t = sw:CreateTexture(nil, layer)
        parts[#parts + 1] = t
        return t
    end
    local l = piece("BACKGROUND") l:SetTexture(DOT) l:SetSize(h, h) l:SetPoint("LEFT")
    local r = piece("BACKGROUND") r:SetTexture(DOT) r:SetSize(h, h) r:SetPoint("RIGHT")
    local mid = piece("BACKGROUND") mid:SetTexture("Interface\\Buttons\\WHITE8x8")
    mid:SetPoint("TOPLEFT", h / 2, 0) mid:SetPoint("BOTTOMRIGHT", -h / 2, 0)
    local knob = sw:CreateTexture(nil, "ARTWORK")
    knob:SetTexture(DOT)
    knob:SetSize(h - 4, h - 4)
    sw.knob = knob
    sw.label = sw:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
    sw.label:SetPoint("LEFT", sw, "RIGHT", 8, 0)
    sw.label:SetText(text)
    sw:SetHitRectInsets(0, -math.max(sw.label:GetStringWidth() + 12, 120), -2, -2)
    sw:SetScript("OnClick", function()
        set(not get())
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
            pcall(PlaySound, get() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        end
        Changed()
    end)
    if desc then
        sw:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(text)
            GameTooltip:AddLine(desc, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        sw:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    OnRefresh(function()
        local on = get() and true or false
        sw.on = on
        for _, t in ipairs(parts) do
            if on then t:SetVertexColor(.30, .72, .42, 1) else t:SetVertexColor(.28, .28, .32, 1) end
        end
        knob:ClearAllPoints()
        knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
        knob:SetVertexColor(on and 1 or .75, on and 1 or .75, on and 1 or .78, 1)
    end)
    function sw:SetUsable(on) self:SetEnabled(on) self:SetAlpha(on and 1 or .45) end
    return sw
end
Options.Switch = Switch
Options.RefreshAll = function() RefreshAll() end

-- A row of checkboxes acting as radio buttons.
local function Radio(parent, label, x, y, choices, get, set)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(label)
    local parts, cx = { fs }, x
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
        parts[#parts + 1] = cb
    end
    return { SetShown = function(_, on) for _, part in ipairs(parts) do part:SetShown(on) end end }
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
    holder.slider = s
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

-- The theme picker, at the top right of the main options page and the welcome
-- window: a button per theme, three to a row, the current one lit.
local PICK_W, PICK_H, PICK_GAP, PICK_ROW = 68, 20, 4, 3
function Options.ThemePicker(parent, x, y, inline)   -- inline: the word "Theme" left of the buttons, not above
    local Glass = ns.Glass
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", x, y - (inline and 4 or 0))
    label:SetText("Theme")
    if inline then x, y = x + 52, y + 17 end
    local buttons = {}
    for i, c in ipairs(ns.Theme.Choices()) do
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(PICK_W, PICK_H)
        local col, row = (i - 1) % PICK_ROW, math.floor((i - 1) / PICK_ROW)
        b:SetPoint("TOPLEFT", x + col * (PICK_W + PICK_GAP), y - 17 - row * (PICK_H + PICK_GAP))
        b.panel = Glass.Panel(b)
        Glass.Panel(b, "HIGHLIGHT"):SetColors({ 1, 1, 1, .12 }, { 1, 1, 1, .12 }, PICK_H)
        b.outline = Glass.Outline(b)
        b.outline:SetColor(1, .82, 0, .8)
        b.text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        b.text:SetPoint("CENTER")
        b.text:SetText(c.text)
        b:SetScript("OnClick", function()
            db().theme = c.value
            Changed()
        end)
        OnRefresh(function()
            b.on = ns.Theme.Choice() == c.value
            if b.on then b.panel:SetColors({ .42, .34, .12, .9 }, { .26, .20, .06, .9 }, PICK_H)
            else b.panel:SetColors({ .20, .19, .24, .9 }, { .11, .10, .14, .9 }, PICK_H) end
            b.outline:SetShown(b.on)
            b.text:SetTextColor(1, b.on and .82 or 1, b.on and 0 or 1)
        end)
        buttons[i] = b
    end
    return buttons
end

local ICON_SIZE = 40

-- Every feature, in tab order. Each tab starts with its Enable switch; the main
-- page lists them all. get / set read the saved switch.
local FEATURES = {
    { name = "Macros", desc = "MK Portals, MK Health and MK Mana.",
      get = function() return db().macrosOn ~= false end, set = function(v) db().macrosOn = v end },
    { name = "Quick Buff", desc = "One button for curses, buffs, conjuring and XP bonuses, also for curses in combat.",
      get = function() return db().shown end, set = function(v) db().shown = v end },
    { name = "Reminder", desc = "In a capital, reminds you to buy reagents that are low.",
      get = function() return db().cityReminder end, set = function(v) db().cityReminder = v end },
    { name = "Range", desc = "How far your enemy target is, under your character.",
      get = function() return db().range.enabled end, set = function(v) db().range.enabled = v end },
    { name = "Barrier", desc = "A bar for Ice Barrier, Mana Shield and the wards.",
      get = function() return db().barrier.enabled end, set = function(v) db().barrier.enabled = v end },
    { name = "Arcane Blast", desc = "Your Arcane Blast stacks and the time before they drop.",
      get = function() return db().blast.enabled end, set = function(v) db().blast.enabled = v end },
    { name = "Scrolls", desc = "Right-click an untranslated scroll to comprehend it.",
      get = function() return db().scrolls.enabled end, set = function(v) db().scrolls.enabled = v end },
    { name = "Trade", desc = "Water and Food buttons on the trade window: each click puts a stack in.",
      get = function() return db().trade.enabled end, set = function(v) db().trade.enabled = v end },
    { name = "Spell Overlay", desc = "Proc art around your character that shrinks as the proc runs out.",
      get = function() return db().overlay.enabled end, set = function(v) db().overlay.enabled = v end },
}
ns.FEATURES = FEATURES
local FEATURE = {}
for _, ft in ipairs(FEATURES) do FEATURE[ft.name] = ft end

-- "Enable <feature>": the first thing on each tab.
-- "Enable <feature>" as the tab's header: a checkbox with the big title as its label,
-- top left on every tab. While it is off, everything else on the tab greys out and
-- can't be clicked (see FadeWhenOff).
local function EnableHeader(p, name)
    local ft = FEATURE[name]
    local cb = Switch(p, "Enable " .. name, ft.desc, 16, -18, ft.get, ft.set, "GameFontNormalHuge", 44, 22)
    function cb:SetUsable() end    -- the header itself never greys out
    p.enable = cb

    -- Reset to defaults, top right: only this tab's settings.
    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(130, 22)
    reset:SetPoint("TOPRIGHT", -16, -16)
    reset:SetText("Reset to defaults")
    reset:SetScript("OnClick", function()
        ns.ResetSettings(name)
        Changed()
    end)
    reset:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Reset to defaults")
        GameTooltip:AddLine("Puts every setting on this tab back. Other tabs stay as they are.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.reset = reset

    -- Covers the rest of the tab while it is off, so nothing under it reacts.
    local block = CreateFrame("Frame", nil, p)
    block:SetPoint("TOPLEFT", 0, -46)
    block:SetPoint("BOTTOMRIGHT", 0, 0)
    block:EnableMouse(true)
    block:EnableMouseWheel(true)
    block:SetScript("OnMouseWheel", function() end)
    block:Hide()
    p.block = block

    OnRefresh(function()
        local on = ft.get() and true or false
        local fade = on and 1 or 0.35
        for _, k in ipairs({ p:GetChildren() }) do
            if k ~= cb and k ~= block and k ~= reset then k:SetAlpha(fade) end
        end
        for _, r in ipairs({ p:GetRegions() }) do r:SetAlpha(fade) end
        block:SetFrameLevel((p:GetFrameLevel() or 0) + 200)
        block:SetShown(not on)
        p.faded = not on
    end)
    return cb
end

-- A tab: "Enable <feature>" as its header, a short line under it.
-- Content starts at y = -96.
local function Page(name, subText)
    local p = CreateFrame("Frame")
    p.name = name
    p:Hide()
    EnableHeader(p, name)
    if subText then
        local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", 16, -50)
        sub:SetText(subText)
    end
    p:SetScript("OnShow", RefreshAll)
    return p
end

-- Greys out `widgets` (anything with SetUsable) while the feature is off.
local function GreyWhenOff(name, widgets)
    OnRefresh(function()
        local on = FEATURE[name].get() and true or false
        for _, w in ipairs(widgets) do w:SetUsable(on) end
    end)
end

-- A macro as an icon to drag to an action bar (or click to pick up).
local function MacroIcon(parent, m, x, y)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ICON_SIZE, ICON_SIZE)
    b:SetPoint("TOPLEFT", x, y)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp")
    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    border:SetPoint("CENTER")
    border:SetSize(ICON_SIZE * 1.7, ICON_SIZE * 1.7)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    label:SetPoint("TOP", b, "BOTTOM", 0, -4)
    label:SetText(m.name)
    b.label = label
    local function pickup() ns.PickupMacro(m.key) end
    b:SetScript("OnDragStart", pickup)
    b:SetScript("OnClick", pickup)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(m.name)
        GameTooltip:AddLine(m.desc, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    OnRefresh(function()
        tex:SetTexture(m.icon() or 134400)
        tex:SetDesaturated(not ns.MacrosOn())
    end)
    return b
end

-- The macros in a row of icons, each with its name under it.
-- One row per macro: icon to drag, then its name and what it does.
local function Macros(parent, y)
    for i, m in ipairs(ns.MACRO_LIST) do
        local b = MacroIcon(parent, m, 26, y - (i - 1) * 64)
        b.label:Hide()
        local name = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        name:SetPoint("TOPLEFT", b, "TOPRIGHT", 16, -3)
        name:SetText(m.name)
        local what = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        what:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
        what:SetWidth(460)
        what:SetJustifyH("LEFT")
        what:SetText(m.desc)
    end
end

-- Main page: the welcome. Every feature with its icon, one line, its switch
-- and a Settings button that opens its tab.
local function Build()
    local p = CreateFrame("Frame")
    p.name = "MageKit"
    p:Hide()

    -- Everything on this page scrolls: the feature list is taller than the panel.
    local scroll = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", -28, 4)
    local c = CreateFrame("Frame", nil, scroll)
    c:SetSize(640, 10)
    scroll:SetScrollChild(c)
    p.scroll, p.content = scroll, c
    -- Smooth wheel, like the Quick Buff table.
    local target
    local function Glide(self, elapsed)
        local cur = self:GetVerticalScroll() or 0
        local diff = target - cur
        if math.abs(diff) < 0.5 then
            self:SetVerticalScroll(target)
            self:SetScript("OnUpdate", nil)
            target = nil
            return
        end
        self:SetVerticalScroll(cur + diff * math.min(1, (elapsed or 0.016) * 14))
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = self:GetVerticalScrollRange() or 0
        target = math.max(0, math.min(max, (target or self:GetVerticalScroll() or 0) - delta * 120))
        self:SetScript("OnUpdate", Glide)
    end)

    ns.Welcome.Title(c, 16, -12, "Each feature has its own tab on the left.")
    -- Minimap button on / off at the top, above the feature list.
    Switch(c, "Minimap button", "The MageKit logo on the edge of the minimap. Left-click: options. Right-click: welcome. Drag it around the edge.",
        20, -70, function() return not db().minimap.hide end, function(v) db().minimap.hide = not v end)


    local TOP = -128
    Header(c, "Features", 16, TOP + 26)
    local h, refresh = ns.Welcome.Rows(c, 16, TOP, 600, function(name) Options:Open(name) end)
    OnRefresh(refresh)

    local again = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
    again:SetSize(120, 22)
    again:SetPoint("TOPLEFT", 16, TOP - h - 18)
    again:SetText("Show welcome")
    again:SetScript("OnClick", function() ns.Welcome:Show() end)

    local note = c:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("LEFT", again, "RIGHT", 12, 0)
    note:SetText("Keybind: Keybindings > AddOns > MageKit.")
    c:SetHeight(-TOP + h + 18 + 22 + 30)

    p:SetScript("OnShow", RefreshAll)
    return p
end

-- ---------------------------------------------------------------------------
-- Quick Buff page: one table of every step. Each box is a step, in the order
-- Quick Buff does them (drag a box or use its arrows). Inside a box: where it
-- runs (Solo / Group / Dungeon / PvE raid / PvP raid) and its setting.
-- ---------------------------------------------------------------------------

-- Table geometry (x inside a step box).
local W = 600                 -- box width
local ROW_H, PAD, GAP = 26, 3, 0
local NUM_X, NAME_X = 29, 42   -- NUM_X: the middle of the order number
local COL_X, COL_W = 236, 52  -- Solo / Group / Dungeon / PvE raid / PvP raid checkboxes
local NAME_W = 138            -- room for a name after its icon; then a gap before Solo
local SET_X, SET_W = 474, 76   -- the setting (threshold); the move arrows start at 552

-- A row that only helps XP, ticked anyway at max level: a red warning on hover.
local function XPWarns(row)
    if not row.xpOnly or not ns.XP.Maxed() then return false end
    for _, ctx in ipairs(ns.CONTEXTS) do if row.get(ctx) then return true end end
    return false
end
local function AddXPWarning(row)
    if not row.xpOnly then return end
    if not XPWarns(row) then
        GameTooltip:AddLine(("Only helps XP, below level %d."):format(ns.XP.MaxLevel()), .7, .7, .7, true)
    else
        GameTooltip:AddLine(("This only helps XP. You are level %d, so you don't need it."):format(ns.XP.MaxLevel()), 1, .2, .2, true)
    end
end

-- Makes a name fit its column: the small font when it is too wide, "..." only if even
-- that doesn't fit (the tooltip has the full name).
local function FitName(fs)
    fs:SetWordWrap(false)
    fs:SetJustifyH("LEFT")
    local w = fs:GetStringWidth()
    if Util.Readable(w) and w and w > NAME_W then fs:SetFontObject("GameFontHighlightSmall") end
    fs:SetWidth(NAME_W)
end

-- A small spell (or item) icon with its name, for a row of the table.
local function RowLabel(parent, row, x, y)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(NAME_W + 28, 24)
    b:SetPoint("TOPLEFT", x, y)
    b:EnableMouse(true)
    local name, icon
    if row.icon then
        icon = row.icon
    elseif row.item then
        icon = ns.Supplies.ItemIcon(row.item)
    else
        name, icon = Util.SpellNameIcon(row.spell)
    end
    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetSize(22, 22)
    tex:SetPoint("LEFT", 0, 0)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:SetTexture(icon or 134400)
    local fs = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", tex, "RIGHT", 6, 0)
    fs:SetText(row.short or name or row.label)
    FitName(fs)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if row.desc then
            GameTooltip:AddLine(row.label)
            GameTooltip:AddLine(row.desc, 1, 1, 1, true)
        elseif row.item and GameTooltip.SetItemByID then GameTooltip:SetItemByID(row.item)
        elseif not row.item and row.spell and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(row.spell)
        else GameTooltip:AddLine(name or row.label) end
        AddXPWarning(row)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return tex, b
end

-- A number in the table: click it for a slider. tip(v) returns the title and the text
-- shown on hover.
local Menus                                  -- the page's sliders (Sliders)
local function Stepper(parent, x, y, minV, maxV, step, get, set, fmt, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SET_W, 24)
    b:SetPoint("TOPLEFT", x, y)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, .10)
    b.value = b:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    b.value:SetPoint("CENTER", -6, 0)
    local arrow = b:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetSize(12, 12)
    arrow:SetPoint("LEFT", b.value, "RIGHT", 4, 0)
    if arrow.SetRotation then arrow:SetRotation(-math.pi / 2) end
    Menus:Number(b, tip and function(v) return (tip(v)) end or fmt, minV, maxV, step, get, set)
    b:SetScript("OnClick", function(self) GameTooltip:Hide() Menus:Open(Menus.open ~= self and self or nil) end)
    b:SetScript("OnEnter", function(self)
        if not tip then return end
        local title, text = tip(get())
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    OnRefresh(function() b.value:SetText(fmt and fmt(get()) or tostring(get())) end)
    return b
end

local ARROW = "Interface\\Buttons\\UI-ScrollBar-Scroll%sButton-%s"
local function Arrow(parent, dir, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(24, 24)
    b:SetNormalTexture(ARROW:format(dir, "Up"))
    b:SetPushedTexture(ARROW:format(dir, "Down"))
    b:SetDisabledTexture(ARROW:format(dir, "Disabled"))
    b:SetHighlightTexture(ARROW:format(dir, "Highlight"), "ADD")
    b:SetScript("OnClick", onClick)
    return b
end

local ROW_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

local function gemSet(key, ctx, on)
    db().gemWhen[key] = db().gemWhen[key] or {}
    db().gemWhen[key][ctx] = on or nil
end
local function foodSet(key, ctx, on)
    if ns.XP.XP_ONLY[key] and ns.XP.Maxed() then return ns.XP.SetAtMax(key, ctx, on) end
    db().foodWhen[key] = db().foodWhen[key] or {}
    db().foodWhen[key][ctx] = on or nil
end
local function xpSet(key, ctx, on)
    if ns.XP.Maxed() then return ns.XP.SetAtMax(key, ctx, on) end
    db().xpWhen[key] = db().xpWhen[key] or {}
    db().xpWhen[key][ctx] = on or nil
end

local function keepStepper(key, step)
    local S = ns.Supplies
    return function(box, y)
        box.stepper = Stepper(box, SET_X, y, 0, S.MAX_KEEP[key], step,
            function() return db().keep[key] or S.DEFAULT_KEEP[key] end,
            function(v) db().keep[key] = v end,
            nil,
            function(v)
                if v == 0 then return "Off", ("Quick Buff doesn't conjure %s. Set how many to carry to turn it on."):format(key) end
                return ("Keep %d %s"):format(v, key), ("Quick Buff conjures %s when you carry fewer than %d. 0 = off."):format(key, v)
            end)
    end
end

-- The rows of a step. A row has get(ctx) / set(ctx, on) for the columns
-- and an optional setting(box, y). Buff rows sit in the
-- Quick Buff table; the other steps' rows sit on their own tab.
local function FeatureRows(st)
    local rows = {}
    if st.kind == "buff" then
        for _, r in ipairs(ns.ROWS) do
            if r.buff == st.key then
                local row = { key = r.key, spell = r.spell, label = r.label,
                    get = function(ctx) return db().when[r.key] and db().when[r.key][ctx] end,
                    set = function(ctx, on) ns.SetWhen(db(), r.key, ctx, on) end }
                if r.key == "brilliance" then
                    row.setting = function(box, y)
                        box.stepper = Stepper(box, SET_X, y, 1, 5, 1,
                            function() return db().groupThreshold end,
                            function(v) db().groupThreshold = v end,
                            nil,
                            function(v)
                                return ("%d missing"):format(v), v == 1
                                    and "Casts Arcane Brilliance when anyone needs it."
                                    or ("Casts Arcane Brilliance when %d or more people in your party or raid need it."):format(v)
                            end)
                        return box.stepper
                    end
                end
                rows[#rows + 1] = row
                if r.buff == "magic" then
                    -- The Group tick is for a group with a healer; this row is for one without.
                    row.tips = { group = "In a group with a healer" }
                    rows[#rows + 1] = { sub = "Group without healer", only = "group",
                        tips = { group = r.label .. " in a group without a healer" },
                        get = function() return db().when[r.key] and db().when[r.key].nohealer end,
                        set = function(_, on) ns.SetWhen(db(), r.key, "nohealer", on) end }
                end
            end
        end
    elseif st.kind == "conjure" then
        local def
        for _, d in ipairs(ns.Supplies.CONJURE) do if d.key == st.key then def = d end end
        if def and def.gems then
            for _, g in ipairs(def.gems) do
                rows[#rows + 1] = { item = g.item, label = g.label,
                    get = function(ctx) return ns.Supplies.GemWanted(g.key, ctx) end,
                    set = function(ctx, on) gemSet(g.key, ctx, on) end }
            end
        elseif def then
            rows[1] = { item = def.items[1], label = def.label, short = "Conjure " .. def.label:lower(),
                get = function(ctx) return ns.Supplies.Wanted(def.key, ctx) end,
                set = function(ctx, on)
                    db().supplyWhen[def.key] = db().supplyWhen[def.key] or {}
                    db().supplyWhen[def.key][ctx] = on or nil
                end,
                setting = keepStepper(def.key, 5) }
        end
    elseif st.kind == "decurse" then
        rows[1] = { spell = ns.Decurse.SPELL, label = ns.Decurse.LABEL,
            get = function(ctx) return ns.Decurse.Wanted(ctx) end,
            set = function(ctx, on) ns.Decurse.Set(db(), ctx, on) end }
    elseif st.kind == "xp" and st.key == "food" then
        for _, g in ipairs(ns.XP.FOOD_GROUPS) do
            rows[#rows + 1] = { item = g.item, label = g.label, desc = g.desc, xpOnly = g.key == "other" and "other" or nil,
                get = function(ctx) return ns.XP.FoodWanted(g.key, ctx) end,
                set = function(ctx, on) foodSet(g.key, ctx, on) end }
        end
        rows[1].setting = function(box, y)
            local b = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
            b:SetSize(SET_W, 22)
            b:SetPoint("TOPLEFT", SET_X, y - 1)
            b:SetText("Food list")
            b:SetScript("OnClick", function() ns.FoodList:Toggle() end)
            box.foodList = b
        end
    elseif st.kind == "xp" then
        for _, r in ipairs(ns.XP.ROWS) do
            if r.key == st.key then
                rows[1] = { icon = r.icon, label = r.label, desc = r.desc, xpOnly = r.key,
                    get = function(ctx) return ns.XP.Wanted(r.key, ctx) end,
                    set = function(ctx, on) xpSet(r.key, ctx, on) end }
            end
        end
    end
    return rows
end

-- Is a row doing anything: a tick set, and for water / food also a keep amount above 0?
local function RowOn(st, row)
    if st.kind == "conjure" and st.key ~= "gem"
        and (db().keep[st.key] or ns.Supplies.DEFAULT_KEEP[st.key] or 0) == 0 then return false end
    for _, ctx in ipairs(ns.CONTEXTS) do if row.get(ctx) then return true end end
    if row.key and ns.db.when[row.key] and ns.db.when[row.key].nohealer then return true end   -- its second Group tick
    return false
end

local StepRows = FeatureRows

-- A grey line under a row's name, for a second set of ticks.
local function SubLabel(parent, text, x, y)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(NAME_W + 28, 24)
    b:SetPoint("TOPLEFT", x, y)
    b:EnableMouse(true)
    local fs = b:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    fs:SetPoint("LEFT", 28, 0)
    fs:SetText(text)
    return b
end

-- Draws rows into `parent` (a step box, or a table on a feature tab): icon and name,
-- Solo / Group / Dungeon / PvE raid / PvP raid ticks, then the row's setting.
local function DrawRows(parent, rows)
    local icons, labels = {}, {}
    for r, row in ipairs(rows) do
        local y = -PAD - (r - 1) * ROW_H - 1
        local boxes = {}
        if row.sub then labels[r] = SubLabel(parent, row.sub, NAME_X, y)
        else icons[r], labels[r] = RowLabel(parent, row, NAME_X, y) end
        for i, ctx in ipairs(ns.CONTEXTS) do
            if not row.only or row.only == ctx then
                local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
                cb:SetSize(24, 24)
                cb:SetPoint("TOPLEFT", COL_X + (i - 1) * COL_W, y)
                boxes[#boxes + 1] = cb
                cb:SetScript("OnClick", function(self)
                    row.set(ctx, self:GetChecked() and true or false)
                    Changed()
                end)
                if row.xpOnly or (row.tips and row.tips[ctx]) then
                    cb:SetScript("OnEnter", function(self)
                        local tip = row.tips and row.tips[ctx]
                        if not tip and not XPWarns(row) then return end
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        if tip then GameTooltip:AddLine(tip, 1, 1, 1, true) end
                        AddXPWarning(row)
                        GameTooltip:Show()
                    end)
                    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
                end
                OnRefresh(function() cb:SetChecked(row.get(ctx) and true or false) end)
            end
        end
        if row.setting then row.setting(parent, y) end
        if row.xpOnly then
            -- Only good for XP: at max level its ticks start empty, and one you set
            -- yourself is red.
            row.boxes = boxes
            OnRefresh(function()
                local maxed = ns.XP.Maxed()
                for _, cb in ipairs(boxes) do
                    local t = cb.GetCheckedTexture and cb:GetCheckedTexture()
                    if t then
                        t:SetDesaturated(maxed)
                        t:SetVertexColor(1, maxed and .15 or 1, maxed and .15 or 1)
                    end
                end
            end)
        end
    end
    return icons, labels
end

-- Solo / Group / Dungeon / PvE raid / PvP raid in the bar over a table. The one you
-- are in now is gold.
local function ColumnHeaders(bar)
    for i, ctx in ipairs(ns.CONTEXTS) do
        local h = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        h:SetPoint("CENTER", bar, "LEFT", COL_X + (i - 1) * COL_W + 12, 0)
        h:SetText(ns.CONTEXT_LABELS[ctx])
        OnRefresh(function()
            if ns.Context() == ctx then h:SetTextColor(1, .82, 0) else h:SetTextColor(.81, .79, .86) end
        end)
    end
end

-- A faint gold strip down the column of where you are now.
local function NowColumn(parent)
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetColorTexture(1, .82, 0, .08)
    t:SetWidth(COL_W)
    OnRefresh(function()
        for i, ctx in ipairs(ns.CONTEXTS) do
            if ns.Context() == ctx then
                local x = COL_X + (i - 1) * COL_W + 12 - COL_W / 2
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", x, 0)
                t:SetPoint("BOTTOMLEFT", x, 0)
            end
        end
    end)
    return t
end

-- The dark bar with the column names on top of a table.
local function TableBar(parent, text)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT")
    bar:SetSize(W, 26)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(.17, .15, .21, .95)
    local fs = bar:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("LEFT", NAME_X, 0)
    fs:SetText(text)
    bar.title = fs
    ColumnHeaders(bar)
    return bar
end

-- The table's numbers: each opens a slider under it. A click anywhere else on the page
-- closes it.
local function Sliders(p)
    local all = { menus = {} }
    local catcher = CreateFrame("Button", nil, p)
    catcher:SetAllPoints(p)
    catcher:Hide()
    all.catcher = catcher
    function all:Open(b)
        self.open = b
        for _, o in ipairs(self.menus) do o.menu:SetShown(o == b) end
        catcher:SetShown(b ~= nil)
        if b then
            local base = p:GetFrameLevel() or 0
            catcher:SetFrameLevel(base + 100)
            b.menu:SetFrameLevel(base + 110)
        end
    end
    function all:Number(b, fmt, minV, maxV, step, get, set)
        local menu = CreateFrame("Frame", nil, p, BACKDROP_TEMPLATE)
        menu:SetSize(260, 54)
        menu:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -2)
        if menu.SetBackdrop then
            menu:SetBackdrop(ROW_BACKDROP)
            menu:SetBackdropColor(.10, .09, .13, .99)
            menu:SetBackdropBorderColor(.72, .56, .26, 1)
        end
        menu:EnableMouse(true)
        menu:Hide()
        menu.slider = Slider(menu, "", 10, -8, minV, maxV, step, get, set, fmt)
        b.menu = menu
        self.menus[#self.menus + 1] = b
    end
    catcher:SetScript("OnClick", function() all:Open(nil) end)
    return all
end

-- ---------------------------------------------------------------------------
-- Quick Buff's settings: a tile each, with a picture of what it changes and a switch.
-- ---------------------------------------------------------------------------
local TILE_W, TILE_H, PIC_H = (W - 8) / 2, 48, 36
local ICONS = "Interface\\Icons\\"
local INTELLECT, ARMOR = ICONS .. "Spell_Holy_MagicalSentry", ICONS .. "Spell_Frost_FrostArmor02"

local function PicIcon(pic, file, size, x, y)
    local t = pic:CreateTexture(nil, "ARTWORK")
    t:SetTexture(file)
    t:SetSize(size, size)
    t:SetPoint("LEFT", x, y or 0)
    t:SetTexCoord(.08, .92, .08, .92)
    return t
end

local function PicBar(pic, x, y, w, h, r, g, b)
    local t = pic:CreateTexture(nil, "ARTWORK")
    t:SetPoint("TOPLEFT", x, y)
    t:SetSize(w, h)
    t:SetColorTexture(r, g, b, 1)
    return t
end

-- The whole Quick Buff box, with a part joined to its right end. fight: as it looks in
-- combat (grey, locked).
local function PicBox(pic, fight, icon, top, bottom, more)
    local TXT, colors = ns.Glass.text, ns.Glass.colors
    local box, part = CreateFrame("Frame", nil, pic), CreateFrame("Frame", nil, pic)
    box:SetSize(116, PIC_H)
    box:SetPoint("LEFT")
    part:SetSize(38, PIC_H)
    part:SetPoint("LEFT", box, "RIGHT")
    local l, r = ns.Glass.Panel(box), ns.Glass.Panel(part)
    l:SetRound(true, true, nil, "RIGHT")
    r:SetRound(true, true, nil, "LEFT")
    local c = fight and colors.combat or colors.normal
    l:SetColors(c[1], c[2], PIC_H)
    r:SetColors(top, bottom, PIC_H)
    local own = PicIcon(box, ARMOR, 28, 4)
    own:SetDesaturated(fight)
    local who = box:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    who:SetPoint("TOPLEFT", own, "TOPRIGHT", 6, -2)
    who:SetPoint("RIGHT", fight and -20 or -4, 0)
    who:SetJustifyH("LEFT")
    who:SetWordWrap(false)
    who:SetText(UnitName("player") or "You")
    local sub = box:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("BOTTOMLEFT", own, "BOTTOMRIGHT", 6, 2)
    sub:SetText(fight and "In combat" or "Ice Armor")
    local t = fight and TXT.combat or TXT.sub
    sub:SetTextColor(t[1], t[2], t[3])
    if fight then
        local lock = box:CreateTexture(nil, "ARTWORK")
        lock:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon")
        lock:SetSize(14, 14)
        lock:SetPoint("RIGHT", -5, 0)
    end
    PicIcon(part, icon, 28, 5)
    if more then
        local n = CreateFrame("Frame", nil, part)
        n:SetSize(19, 14)
        n:SetPoint("BOTTOMRIGHT", -1, 1)
        ns.Glass.Panel(n):SetColors({ .05, .03, .08, .92 }, nil, 14)
        local fs = n:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        fs:SetPoint("CENTER")
        fs:SetText(more)
    end
end

local PICTURE = {
    party = { 54, function(pic)              -- party frames, the box under them
        for i = 0, 1 do
            PicBar(pic, 6, -3 - i * 9, 7, 7, .55, .52, .62)
            PicBar(pic, 15, -3 - i * 9, 33, 3, .30, .72, .42)
            PicBar(pic, 15, -7 - i * 9, 33, 3, .25, .50, .90)
        end
        PicBar(pic, 6, -22, 42, 11, 1, .82, 0)
        PicBar(pic, 7, -23, 40, 9, .20, .18, .25)
        PicIcon(pic, INTELLECT, 7, 9, -9.5)
    end },
    raid = { 54, function(pic)               -- the raid's groups; only yours lit for "Party"
        local others = {}
        for col = 0, 3 do
            for row = 0, 3 do
                local bar = PicBar(pic, 2 + col * 13, -3 - row * 8, 11, 6, .30, .72, .42)
                if col > 0 then others[#others + 1] = bar end
            end
        end
        function pic:Lit(raid) for _, bar in ipairs(others) do bar:SetAlpha(raid and 1 or .2) end end
    end },
    target = { 154, function(pic)
        PicBox(pic, false, INTELLECT, { .30, .46, .72, 1 }, { .18, .28, .48, 1 })
    end },
    curse = { 154, function(pic)
        PicBox(pic, true, ICONS .. "Spell_Shadow_CurseOfTounges", { .52, .26, .76, 1 }, { .32, .14, .50, 1 }, "+1")
    end },
}

-- Two words side by side, the one in use lit: get() true = the first.
local PAIR_W = 50
local function Pair(tile, def)
    local pair = {}
    for i, word in ipairs(def.pair) do
        local b = CreateFrame("Button", nil, tile)
        b:SetSize(PAIR_W, 22)
        b:SetPoint("RIGHT", -8 - (2 - i) * PAIR_W, 0)
        b.panel = ns.Glass.Panel(b)
        b.panel:SetRound(true, true, nil, i == 1 and "RIGHT" or "LEFT")
        b.text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        b.text:SetPoint("CENTER")
        b.text:SetText(word)
        b:SetScript("OnClick", function() def.set(i == 1) Changed() end)
        pair[i] = b
    end
    function pair:Paint()
        local first = def.get()
        for i, b in ipairs(self) do
            b.on = (i == 1) == first
            if b.on then b.panel:SetColors({ .30, .72, .42, 1 }, { .22, .56, .32, 1 }, 22)
            else b.panel:SetColors({ .28, .28, .32, 1 }, { .22, .22, .26, 1 }, 22) end
            b.text:SetTextColor(b.on and 1 or .72, b.on and 1 or .70, b.on and 1 or .76)
        end
        tile.pic:Lit(first)
    end
    return pair
end

-- def: picture, text, tip, get, set, over(on) (optional), pair = two words (optional: a
-- choice of two; else an on / off switch, and the whole tile is the switch).
local function Tile(p, def, x, y)
    local tile = CreateFrame("Frame", nil, p)
    tile:SetSize(TILE_W, TILE_H)
    tile:SetPoint("TOPLEFT", x, y)
    tile.panel = ns.Glass.Panel(tile)
    local pic = CreateFrame("Frame", nil, tile)
    pic:SetSize(PICTURE[def.picture][1], PIC_H)
    pic:SetPoint("LEFT", 8, 0)
    PICTURE[def.picture][2](pic)
    tile.pic = pic
    local fs = tile:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", pic, "RIGHT", 7, 0)
    fs:SetPoint("RIGHT", def.pair and -12 - 2 * PAIR_W or -44, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(def.text)
    tile.text = fs
    local sw
    if def.pair then tile.pair = Pair(tile, def)
    else
        sw = Switch(tile, "", nil, TILE_W - 8 - 32, -(TILE_H - 16) / 2, def.get, def.set, nil, 32, 16)
        sw:SetHitRectInsets(-(TILE_W - 8 - 32), -8, -(TILE_H - 16) / 2, -(TILE_H - 16) / 2)
        tile.switch = sw
    end
    local buttons = tile.pair or { sw }
    local function Paint()
        local on, over = not sw or sw.on, tile.over
        local up = over and .06 or 0
        if on then tile.panel:SetColors({ .24 + up, .22 + up, .31 + up, .95 }, { .16 + up, .15 + up, .21 + up, .95 }, TILE_H)
        else tile.panel:SetColors({ .14 + up, .13 + up, .17 + up, .8 }, { .10 + up, .09 + up, .12 + up, .8 }, TILE_H) end
        pic:SetAlpha(on and 1 or .35)
        fs:SetTextColor(on and 1 or .62, on and 1 or .60, on and 1 or .66)
    end
    function tile:Over(on)
        if self.over == on then return end
        self.over = on
        Paint()
        if def.over then def.over(on) end
    end
    for _, b in ipairs(buttons) do
        b:SetScript("OnEnter", function(self)
            tile:Over(true)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(def.text)
            GameTooltip:AddLine(def.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() tile:Over(false) GameTooltip:Hide() end)
    end
    function tile:SetUsable(on) for _, b in ipairs(buttons) do b:SetEnabled(on) end end
    OnRefresh(function()
        if tile.pair then tile.pair:Paint() end
        Paint()
    end)
    return tile
end

local function BuildQuickBuff()
    local p = Page("Quick Buff")
    p.parent = "MageKit"
    local sliders = Sliders(p)
    p.sliders, Menus = sliders, sliders
    p.themes = Options.ThemePicker(p, 290, -17, true)      -- on the title's line

    -- The settings that are not steps: two tiles in a row, over the table.
    local tiles = {
        { id = "target", picture = "target", text = "Target button", 
          get = function() return db().targetButton and true or false end,
          set = function(v) db().targetButton = v end,
          tip = "Select a friend: a button slides out that casts Arcane Intellect on them.",
          over = function(on) if on ~= (ns.TargetBuff.preview or false) then ns.TargetBuff:SetPreview(on) end end },
        { id = "curse", picture = "curse", text = "Curse button",
          tip = "Someone cursed in combat: a button comes out that removes it.",
          get = function() return db().curses.enabled end,
          set = function(v)
              local c = db().curses
              c.enabled = v
              if v then c.alone, c.raid = true, true end
          end,
          -- A sample slides out of the real box while the mouse is here.
          over = function(on) if on ~= (ns.Curses.preview or false) then ns.Curses:SetPreview(on) end end },
        { id = "party", picture = "party", text = "Lock to party frames",
          tip = "Always under your party frames. Off: Shift+drag it anywhere.",
          get = function() return db().anchor == "party" end,
          set = function(v) db().anchor = v and "party" or "free" end },
        { id = "raid", picture = "raid", text = "Who gets buffs", pair = { "Raid", "Party" },
          tip = "In a raid: everyone, or only your own party.",
          get = function() return db().scanRaid and true or false end,
          set = function(v) db().scanRaid = v end },
    }
    p.tiles = {}
    local list = {}
    for i, def in ipairs(tiles) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local tile = Tile(p, def, 16 + col * (TILE_W + 8), -49 - row * (TILE_H + 6))
        p.tiles[def.id], list[i] = tile, tile
    end
    GreyWhenOff("Quick Buff", list)
    -- The table: a bar with the column names, the steps scrolling under it.
    local frame = CreateFrame("Frame", nil, p, BACKDROP_TEMPLATE)
    frame:SetPoint("TOPLEFT", 15, -161)
    frame:SetPoint("BOTTOMLEFT", 15, 27)
    frame:SetWidth(W + 2)
    if frame.SetBackdrop then
        frame:SetBackdrop(ROW_BACKDROP)
        frame:SetBackdropColor(0, 0, 0, .35)
        frame:SetBackdropBorderColor(.30, .28, .35, 1)
    end
    local holder = CreateFrame("Frame", nil, p)
    holder:SetPoint("TOPLEFT", 16, -162)
    holder:SetSize(W, 26)
    local bar = TableBar(holder, "Cast order")
    p.orderTitle = bar.title
    local reset = CreateFrame("Button", nil, bar)
    reset:SetSize(90, 24)
    reset:SetPoint("RIGHT", -6, 0)
    reset.text = reset:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    reset.text:SetPoint("RIGHT")
    reset.text:SetText("Reset order")
    reset.text:SetTextColor(.64, .62, .69)
    reset:SetScript("OnEnter", function() reset.text:SetTextColor(1, .82, 0) end)
    reset:SetScript("OnLeave", function() reset.text:SetTextColor(.64, .62, .69) end)
    reset:SetScript("OnClick", function() ns.QuickBuff.ResetOrder(); Changed() end)

    local hint = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", 16, 9)
    hint:SetTextColor(.64, .62, .69)
    hint:SetText("Top goes first: drag a step by its dots. The gold column is where you are now.")

    local scroll = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -188)
    scroll:SetPoint("BOTTOMRIGHT", -30, 28)
    local c = CreateFrame("Frame", nil, scroll)
    c:SetSize(W, 10)
    scroll:SetScrollChild(c)
    p.content = c
    NowColumn(c)

    -- Smooth wheel: each notch glides about two rows instead of jumping half a page.
    local target
    local function Glide(self, elapsed)
        local cur = self:GetVerticalScroll() or 0
        local diff = target - cur
        if math.abs(diff) < 0.5 then
            self:SetVerticalScroll(target)
            self:SetScript("OnUpdate", nil)
            target = nil
            return
        end
        self:SetVerticalScroll(cur + diff * math.min(1, (elapsed or 0.016) * 14))
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = self:GetVerticalScrollRange() or 0
        target = math.max(0, math.min(max, (target or self:GetVerticalScroll() or 0) - delta * ROW_H * 2))
        self:SetScript("OnUpdate", Glide)
    end)
    p.scroll = scroll

    local QB = ns.QuickBuff
    local boxes = {}    -- [step id] = box
    local dragging      -- step id being dragged

    local function Paint(box)
        if not box.SetBackdropColor then return end
        if not box.step then return end
        local held = dragging == box.step.id
        local hover = box:IsMouseOver() and not dragging
        if held then
            -- The step you are dragging lights up, and the rest dim a little.
            box:SetBackdropColor(0.30, 0.20, 0.55, 0.95)
            box:SetBackdropBorderColor(0.85, 0.72, 1, 1)
        elseif hover then
            box:SetBackdropColor(1, 1, 1, 0.07)
            box:SetBackdropBorderColor(0.72, 0.56, 0.26, 1)
        elseif dragging then
            box:SetBackdropColor(0, 0, 0, 0.45)
            box:SetBackdropBorderColor(0, 0, 0, 0)
        else
            -- Every other step a touch lighter, so its rows read as one.
            box:SetBackdropColor(1, 1, 1, (box.index or 0) % 2 == 0 and 0.035 or 0)
            box:SetBackdropBorderColor(0, 0, 0, 0)
        end
        -- The arrows only show on the step under the mouse.
        for _, b in ipairs({ box.up, box.down }) do b:SetAlpha(hover and 1 or 0) end
        if box.glow then box.glow:SetShown(held) end
        for _, d in ipairs(box.grip or {}) do
            if held then d:SetVertexColor(1, 1, 1, 1)
            elseif hover then d:SetVertexColor(1, 0.82, 0, 1)
            else d:SetVertexColor(0.6, 0.6, 0.6, 0.9) end
        end
    end

    -- Every box has a place it belongs (goal) and where it is drawn now (y), both
    -- measured down from the top of the table. Boxes glide to their goal; the one you
    -- drag follows the cursor.
    local grab = 0      -- how far below its top edge you hold the dragged box
    local function Place(box, y)
        box.y = y
        box:SetPoint("TOPLEFT", 0, -y)
    end
    local function Layout()
        local y, list = 0, QB.Order()
        for i, st in ipairs(list) do
            local box = boxes[st.id]
            box.index, box.goal = i, y
            box.num:SetText(i)
            box.up:SetEnabled(i > 1)
            box.down:SetEnabled(i < #list)
            y = y + box.h + GAP
        end
        p.tableH = y
        c:SetHeight(y)
    end

    local function CursorY()
        local _, y = GetCursorPosition()
        return y / (p:GetEffectiveScale() or 1)
    end

    -- Near the top or bottom edge of the table, dragging scrolls it.
    local EDGE, SPEED = 36, 500
    local function EdgeScroll(cy, elapsed)
        local top, bottom = scroll:GetTop(), scroll:GetBottom()
        if not top or not bottom then return end
        local push = 0
        if cy > top - EDGE then push = -math.min(1, (cy - (top - EDGE)) / EDGE)
        elseif cy < bottom + EDGE then push = math.min(1, ((bottom + EDGE) - cy) / EDGE) end
        if push == 0 then return end
        target = nil
        scroll:SetScript("OnUpdate", nil)
        local at, max = scroll:GetVerticalScroll() or 0, scroll:GetVerticalScrollRange() or 0
        scroll:SetVerticalScroll(math.max(0, math.min(max, at + push * SPEED * elapsed)))
    end

    -- The dragged box follows the cursor. It takes the place of a neighbour once its own
    -- edge passes that neighbour's middle, so a short step can't flip over a tall one.
    local function Follow(elapsed)
        local cy = CursorY()
        EdgeScroll(cy, elapsed)
        local top = c:GetTop()
        if not top then return end
        local box = boxes[dragging]
        Place(box, math.max(0, math.min(p.tableH - GAP - box.h, top - cy - grab)))
        for _ = 1, #QB.Steps() do
            local list = QB.Order()
            local above, below = list[box.index - 1], list[box.index + 1]
            above, below = above and boxes[above.id], below and boxes[below.id]
            local delta
            if above and box.y < above.goal + above.h / 2 then delta = -1
            elseif below and box.y + box.h > below.goal + below.h / 2 then delta = 1 end
            if not delta or not QB.MoveStep(dragging, delta) then break end
            Layout()
        end
    end

    local StopDrag
    local function Animate(_, elapsed)
        elapsed = elapsed or 0.016
        if dragging then
            if IsMouseButtonDown and IsMouseButtonDown("LeftButton") then Follow(elapsed) else StopDrag() end
        end
        local moving = dragging ~= nil
        local k = 1 - math.exp(-elapsed * 16)
        for id, box in pairs(boxes) do
            if id ~= dragging and box.y ~= box.goal then
                local d = box.goal - box.y
                if math.abs(d) < 0.5 then Place(box, box.goal)
                else
                    Place(box, box.y + d * k)
                    moving = true
                end
            end
        end
        if not moving then p:SetScript("OnUpdate", nil) end
    end

    -- The box you hold is drawn over the others.
    local function Raise(box, on)
        local base = c:GetFrameLevel()
        if base then box:SetFrameLevel(base + (on and 30 or 1)) end
    end

    function StopDrag()
        if not dragging then return end
        Raise(boxes[dragging], false)
        dragging = nil
        Changed()
    end

    for _, st in ipairs(QB.Steps()) do
        local rows = StepRows(st)
        local box = CreateFrame("Frame", nil, c, BACKDROP_TEMPLATE)
        box.step = st
        box.h = #rows * ROW_H + PAD * 2
        box:SetSize(W, box.h)
        if box.SetBackdrop then box:SetBackdrop(ROW_BACKDROP) end
        box:EnableMouse(true)

        -- Glow around the step while it is dragged.
        box.glow = box:CreateTexture(nil, "BACKGROUND")
        box.glow:SetTexture("Interface\\Buttons\\WHITE8X8")
        box.glow:SetVertexColor(0.66, 0.49, 1, 0.35)
        box.glow:SetPoint("TOPLEFT", -3, 3)
        box.glow:SetPoint("BOTTOMRIGHT", 3, -3)
        box.glow:Hide()

        -- A thin line between steps.
        box.line = box:CreateTexture(nil, "ARTWORK")
        box.line:SetColorTexture(.32, .29, .38, 1)
        box.line:SetHeight(1)
        box.line:SetPoint("BOTTOMLEFT")
        box.line:SetPoint("BOTTOMRIGHT")

        -- Drag handle: two columns of dots down the left edge.
        box.grip = {}
        for gx = 0, 1 do
            for gy = -1, 1 do
                local d = box:CreateTexture(nil, "OVERLAY")
                d:SetTexture("Interface\\Buttons\\WHITE8X8")
                d:SetVertexColor(0.6, 0.6, 0.6, 0.9)
                d:SetSize(3, 3)
                d:SetPoint("CENTER", box, "LEFT", 8 + gx * 5, gy * 6)
                box.grip[#box.grip + 1] = d
            end
        end

        -- In the middle of the step. No fixed width: the game shows "..." for text wider than its space.
        box.num = box:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        box.num:SetPoint("CENTER", box, "LEFT", NUM_X, 0)

        local icons, labels = DrawRows(box, rows)
        box.rows = rows
        OnRefresh(function()
            for r, row in ipairs(rows) do
                if icons[r] then icons[r]:SetDesaturated(not RowOn(st, row)) end
            end
        end)

        box.down = Arrow(box, "Down", function()
            if QB.MoveStep(st.id, 1) then Changed() end
        end)
        box.down:SetPoint("RIGHT", -2, 0)
        box.up = Arrow(box, "Up", function()
            if QB.MoveStep(st.id, -1) then Changed() end
        end)
        box.up:SetPoint("RIGHT", box.down, "LEFT", 2, 0)

        -- (watched while the mouse is on it: leaving over a checkbox sends no OnLeave)
        box:SetScript("OnEnter", function()
            Paint(box)
            box:SetScript("OnUpdate", function(self)
                if not self:IsMouseOver() then self:SetScript("OnUpdate", nil) Paint(self) end
            end)
        end)
        box:SetScript("OnLeave", function() Paint(box) end)
        function box._down(btn)
            if btn ~= "LeftButton" then return end
            local top = c:GetTop()
            grab = top and (top - CursorY() - (box.y or 0)) or 0
            dragging = st.id
            Raise(box, true)
            for _, b in pairs(boxes) do Paint(b) end
            p:SetScript("OnUpdate", Animate)
        end
        box:SetScript("OnMouseDown", function(_, btn) box._down(btn) end)
        box:SetScript("OnMouseUp", StopDrag)
        -- Grabbing a step by its name drags it too.
        for _, l in ipairs(labels) do
            l:SetScript("OnMouseDown", function(_, btn) box._down(btn) end)
            l:SetScript("OnMouseUp", StopDrag)
        end
        boxes[st.id] = box
    end
    p:SetScript("OnHide", function() 
        StopDrag()
        sliders:Open(nil)
        for _, tile in ipairs(list) do tile:Over(false) end
    end)
    p.boxes = boxes

    -- Put the boxes in your order: at once when the page opens, else they glide there.
    local snap = true
    OnRefresh(function()
        Layout()
        local moved
        for id, box in pairs(boxes) do
            if id ~= dragging then
                if snap or not box.y or not p:IsShown() then Place(box, box.goal)
                elseif box.y ~= box.goal then moved = true end
            end
            Paint(box)
        end
        if moved then p:SetScript("OnUpdate", Animate) end
    end)

    p:SetScript("OnShow", function()
        snap = true
        RefreshAll()
        snap = false
    end)
    return p
end

-- ---------------------------------------------------------------------------
-- Range page: the label that says how far your enemy target is.
-- ---------------------------------------------------------------------------

local function BuildRange()
    local p = CreateFrame("Frame")
    p.name = "Range"
    p:Hide()
    local Range, Glass = ns.Range, ns.Glass
    local function rdb() return db().range end
    local ICON = "Interface\\Icons\\"
    local GOLD = { 1, .82, 0 }
    local RDOWN = -34
    p.showRange = EnableHeader(p, "Range")

    -- Every control is an icon; what it does lives in its tooltip.
    local function Tip(f, title, text, spellID)
        f:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if spellID and GameTooltip.SetSpellByID then
                GameTooltip:SetSpellByID(spellID)
            else
                GameTooltip:AddLine(title)
                if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
            end
            GameTooltip:Show()
            if self.onEnter then self:onEnter() end
        end)
        f:SetScript("OnLeave", function(self)
            GameTooltip:Hide()
            if self.onLeave then self:onLeave() end
        end)
    end

    -- A Glass card with its section name above it.
    local function Card(x, y, w, h, badge, title, text)
        y = y + RDOWN   -- under the Enable header
        local c = CreateFrame("Frame", nil, p)
        c:SetSize(w, h)
        c:SetPoint("TOPLEFT", x, y)
        local panel = Glass.Panel(c)
        panel:SetColors({ .20, .18, .26, .55 }, { .08, .07, .11, .55 }, h)
        c.header = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        c.header:SetPoint("BOTTOMLEFT", c, "TOPLEFT", 4, 4)
        c.header:SetText(title)
        return c
    end

    -- A square framed button: gold frame when on, grey when off.
    local function Framed(parent, size)
        local f = CreateFrame("Button", nil, parent, BACKDROP_TEMPLATE)
        f:SetSize(size, size)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
            f:SetBackdropColor(.06, .05, .09, .9)
        end
        f:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        function f:SetFrameColor(on)
            if not self.SetBackdropBorderColor then return end
            if on then self:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1) else self:SetBackdropBorderColor(.3, .3, .36, 1) end
        end
        return f
    end

    -- An on/off switch drawn as an icon: full color + gold frame + green dot when on,
    -- grey when off. `face` is an icon path, or a function that draws into the button.
    local function Toggle(parent, size, face, title, text, get, set)
        local t = Framed(parent, size)
        if type(face) ~= "function" then
            t.icon = t:CreateTexture(nil, "ARTWORK")
            t.icon:SetPoint("TOPLEFT", 3, -3)
            t.icon:SetPoint("BOTTOMRIGHT", -3, 3)
            t.icon:SetTexture(face)
            t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        else
            face(t)
        end
        t.dot = t:CreateTexture(nil, "OVERLAY")
        t.dot:SetSize(9, 9)
        t.dot:SetPoint("BOTTOMRIGHT", 3, -3)
        t.dot:SetTexture("Interface\\AddOns\\MageKit\\Media\\Circle")
        t.usable = true
        t:SetScript("OnClick", function()
            if not t.usable then return end
            set(not get()) Changed()
        end)
        Tip(t, title, text)
        function t:SetUsable(on)
            self.usable = on and true or false
            self:SetAlpha(on and 1 or .35)
        end
        OnRefresh(function()
            local on = get() and true or false
            t.on = on
            t:SetFrameColor(on)
            if t.icon then t.icon:SetDesaturated(not on) t.icon:SetAlpha(on and 1 or .55) end
            if t.paint then t:paint(on) end
            if on then t.dot:SetVertexColor(.45, .95, .5) else t.dot:SetVertexColor(.45, .45, .5) end
        end)
        return t
    end

    local function IconButton(parent, size, icon, title, text, onClick)
        local b = Framed(parent, size)
        b:SetFrameColor(false)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 3, -3)
        b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
        b.icon:SetTexture(icon)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b:SetScript("OnClick", onClick)
        Tip(b, title, text)
        return b
    end

    local SAMPLE = { .55, .90, .60 }

    -- Profiles: one click fills the distance colors for your spec ---------------------
    local prof = Card(10, -86, 620, 48, nil, "Profiles")
    local presets = {}
    local SCHOOL = { arcane = "Spell_Nature_WispSplode", fire = "Spell_Fire_FlameBolt", frost = "Spell_Frost_FrostBolt02" }
    for i, pr in ipairs(Range.PRESETS) do
        local b = Framed(prof, 0)
        b:SetSize(150, 38)
        b:SetPoint("LEFT", 10 + (i - 1) * 160, 0)
        b:SetFrameColor(false)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(30, 30)
        b.icon:SetPoint("LEFT", 4, 0)
        b.icon:SetTexture(ICON .. SCHOOL[pr.key])
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 8, -2)
        b.name:SetText(pr.text)
        local w = 100 / #pr.bands
        for j, band in ipairs(pr.bands) do
            local t = b:CreateTexture(nil, "OVERLAY")
            t:SetSize(w, 5)
            t:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 8 + (j - 1) * w, 2)
            t:SetColorTexture(band.color[1], band.color[2], band.color[3], 1)
        end
        b:SetScript("OnClick", function() Range.ApplyPreset(pr.key) Changed() end)
        Tip(b, pr.text, pr.tip .. "\nClick to use it.")
        presets[i] = b
    end
    p.presets = presets

    -- A. Show: plain checkboxes ------------------------------------------------------
    local show = Card(10, -28, 620, 36, nil, "Show")
    local combat = Check(show, "Only in combat", "Hidden out of combat.", 10, -6,
        function() return rdb().combatOnly end, function(v) rdb().combatOnly = v end)
    local yards = Check(show, "Show yards", "The distance as text, like 8-30 yd. Off: only the color shows.", 170, -6,
        function() return rdb().showText ~= false end, function(v) rdb().showText = v end)
    local glow = Check(show, "Soft glow", "A soft glow in the distance color around the label.", 330, -6,
        function() return rdb().glow ~= false end, function(v) rdb().glow = v end)
    OnRefresh(function()
        local en = rdb().enabled and true or false
        combat:SetUsable(en) yards:SetUsable(en) glow:SetUsable(en)
    end)
    p.onlyCombat, p.showYards, p.softGlow = combat, yards, glow

    -- B. Close range: one icon switch per spell --------------------------------------
    local cc = Card(10, -254, 620, 72, nil, "Close range")
    local DESC = {
        novaCount = "How many enemies are within Frost Nova range (8 yd, 10 with Arctic Reach 2/2).",
        aeCount = "How many enemies are within Arcane Explosion range (10 yd).",
        coneCount = "How many enemies are within Cone of Cold range (8 yd, 10 with Arctic Reach 2/2; all around you, not only in front).",
    }
    p.counts = {}
    for i, c in ipairs(Range.COUNTS) do
        local name, icon = Util.SpellNameIcon(c.spell)
        local t = Toggle(cc, 40, icon or (ICON .. "INV_Misc_QuestionMark"), name or c.key,
            DESC[c.key] .. " Shows only when at least one is. Reads enemy nameplates.",
            function() return rdb()[c.key] end, function(v) rdb()[c.key] = v end)
        t:SetPoint("TOPLEFT", 14 + (i - 1) * 74, -8)
        t.yd = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t.yd:SetPoint("TOP", t, "BOTTOM", 0, -4)
        t.yd:SetText(c.yards .. " yd")
        p.counts[c.key] = t
    end
    p.novaCount = p.counts.novaCount
    -- Shown only while enemy nameplates are off: the counts can't see anyone then.
    local warn = Framed(cc, 40)
    warn:SetPoint("TOPLEFT", 14 + #Range.COUNTS * 74 + 10, -8)
    warn:SetFrameColor(false)
    if warn.SetBackdropBorderColor then warn:SetBackdropBorderColor(.9, .35, .3, 1) end
    warn.icon = warn:CreateTexture(nil, "ARTWORK")
    warn.icon:SetPoint("TOPLEFT", 4, -4)
    warn.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    warn.icon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertOther")
    warn.key = warn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    warn.key:SetPoint("TOP", warn, "BOTTOM", 0, -3)
    warn.key:SetText("[V]")
    Tip(warn, "Enemy nameplates are off", "Press V. The counts read enemy nameplates.")
    local function plates()
        if not GetCVarBool then return true end
        local ok, v = pcall(GetCVarBool, "nameplateShowEnemies")
        return not ok or v and true or false
    end
    OnRefresh(function() warn:SetShown(Range.AnyCount(rdb()) and not plates()) end)
    p.plateWarning = warn
    cc:RegisterEvent("CVAR_UPDATE")
    cc:SetScript("OnEvent", function() if p:IsShown() then RefreshAll() end end)

    -- C. Look: style pictures, size, move, reset ------------------------------------
    local look = Card(10, -156, 620, 76, ICON .. "INV_Misc_Gem_Variety_02", "Look", "How it looks and where it sits.")
    for i, st in ipairs(Range.STYLES) do
        local card = Framed(look, 0)
        card:SetSize(84, 62)
        card:SetPoint("LEFT", 16 + (i - 1) * 92, 0)
        if st.value == "text" then
            local pill = CreateFrame("Frame", nil, card)
            pill:SetSize(70, 24)
            pill:SetPoint("CENTER")
            local panel = Glass.Panel(pill)
            panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], 24)
            local halo = Glass.Halo(pill)
            halo:SetAllPoints(pill)
            halo:SetColor(SAMPLE[1], SAMPLE[2], SAMPLE[3], .45)
            local t = pill:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            t:SetPoint("CENTER")
            t:SetText("8-30 yd")
            t:SetTextColor(SAMPLE[1], SAMPLE[2], SAMPLE[3])
        else
            local ring = card:CreateTexture(nil, "ARTWORK")
            local up = st.value == "top"
            ring:SetSize(70, 20)
            ring:SetPoint("CENTER", 0, up and -10 or 10)
            ring:SetTexture("Interface\\AddOns\\MageKit\\Media\\Circle")
            ring:SetTexCoord(0, 1, up and 0 or 0.5, up and 0.5 or 1)
            ring:SetVertexColor(SAMPLE[1], SAMPLE[2], SAMPLE[3])
            local t = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            if up then t:SetPoint("BOTTOM", ring, "TOP", 0, -2) else t:SetPoint("TOP", ring, "BOTTOM", 0, 2) end
            t:SetText("8-30")
            t:SetTextColor(SAMPLE[1], SAMPLE[2], SAMPLE[3])
        end
        card:SetScript("OnClick", function() rdb().style = st.value Changed() end)
        Tip(card, st.text, st.value == "text" and "A small label under your character."
            or st.value == "top" and "An upside-down half ring over your head, with the yards above it."
            or "A half ring under your feet, with the yards below it.")
        OnRefresh(function() card:SetFrameColor(Range.Style() == st.value) end)
        p["card_" .. st.value] = card
    end
    local size = Slider(look, "", 310, -22, 70, 150, 10,
        function() return math.floor((rdb().scale or 1) * 100 + 0.5) end,
        function(v) rdb().scale = v / 100 end,
        function(v) return v .. "%" end)
    size:SetWidth(130)
    local small = look:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    small:SetPoint("RIGHT", size, "LEFT", -4, -6)
    small:SetText("A")
    local big = look:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    big:SetPoint("LEFT", size, "RIGHT", 4, -6)
    big:SetText("A")
    size:EnableMouse(true)
    Tip(size, "Size", "How big the label (or ring) is.")
    local move = CreateFrame("Button", nil, look, "UIPanelButtonTemplate")
    move:SetSize(124, 24)
    move:SetText("Move on screen")
    Tip(move, "Move on screen",
        "Closes the options. Drag the label (and the count) where you like, then right-click to lock. You can also drag the sample while this page is open.")
    move:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel)
        elseif InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        Range:SetUnlocked(true)
    end)
    move:SetPoint("TOPRIGHT", -14, -10)
    local reset = CreateFrame("Button", nil, look, "UIPanelButtonTemplate")
    reset:SetSize(124, 24)
    reset:SetText("Reset position")
    Tip(reset, "Reset position", "Puts the label (and the count) back under your character.")
    reset:SetScript("OnClick", function()
        for _, key in ipairs({ "point", "arcPoint", "topPoint", "novaPoint" }) do
            local d = Range.DEFAULTS[key]
            rdb()[key] = { d[1], d[2], d[3], d[4], d[5] }
        end
        Changed()
    end)
    reset:SetPoint("TOPRIGHT", move, "BOTTOMRIGHT", 0, -6)

    -- D. Distance ruler ----------------------------------------------------------------
    local dist = Card(10, -348, 620, 196, ICON .. "Ability_Hunter_SniperShot", "Colors by distance",
        "The label takes the color of the part of this ruler your target is in.")
    local help = Framed(dist, 22)
    help:SetPoint("TOPRIGHT", -10, -10)
    help:SetFrameColor(false)
    help.q = help:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    help.q:SetPoint("CENTER")
    help.q:SetText("?")
    Tip(help, "Colors by distance",
        "Click a part of the ruler: change its color.\n+ on a part: split it in two.\nDrag a gold diamond: move where a part ends (mouse wheel steps it).\nRight-click a diamond: join the two parts.\nSpell icons above show your spells' ranges.\n\nParts can only end where the game can tell the distance: 8 and 28 yd, your spells' ranges and item ranges.")

    local RX, RW, RY, RH = 30, 560, -76, 26      -- the bar inside the card
    local function maxYards()
        local m = 45
        for _, e in ipairs(Range.Edges()) do if e.yards + 5 > m then m = e.yards + 5 end end
        return m
    end
    local MAXY = 45
    local function X(yards) return RX + RW * math.min(yards, MAXY) / MAXY end
    local function YardsAt(x) return (x - RX) / RW * MAXY end

    local function pick(band)
        local c = band.color
        local r, g, b = c[1], c[2], c[3]
        local function set(nr, ng, nb) band.color = { nr, ng, nb } Changed() end
        local function cur() return ColorPickerFrame:GetColorRGB() end
        if ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
                swatchFunc = function() set(cur()) end, cancelFunc = function() set(r, g, b) end })
        else
            ColorPickerFrame.hasOpacity = false
            ColorPickerFrame.previousValues = { r, g, b }
            ColorPickerFrame.func = function() set(cur()) end
            ColorPickerFrame.cancelFunc = function() set(r, g, b) end
            ColorPickerFrame:SetColorRGB(r, g, b)
            ColorPickerFrame:Hide()
            ColorPickerFrame:Show()
        end
    end
    -- The readable yards next to band i's end, between its neighbours, going `dir`.
    local function nextEdge(i, dir)
        local bands = Range.Bands()
        local cur = bands[i].to
        local low = bands[i - 1] and bands[i - 1].to or 0
        local high = bands[i + 1] and bands[i + 1].to
        local best
        for _, e in ipairs(Range.Edges()) do
            local y = e.yards
            if y > low and (not high or y < high) then
                if dir < 0 and y < cur and (not best or y > best) then best = y end
                if dir > 0 and y > cur and (not best or y < best) then best = y end
            end
        end
        return best
    end
    -- The readable yards nearest to `yards` that band i's end may take.
    local function snap(i, yards)
        local bands = Range.Bands()
        local low = bands[i - 1] and bands[i - 1].to or 0
        local high = bands[i + 1] and bands[i + 1].to
        local best, bd
        for _, e in ipairs(Range.Edges()) do
            local y = e.yards
            if y > low and (not high or y < high) then
                local dd = math.abs(y - yards)
                if not bd or dd < bd then best, bd = y, dd end
            end
        end
        return best
    end
    p.Step = function(i, dir)
        local v = nextEdge(i, dir)
        if v then Range.Bands()[i].to = v Changed() end
    end

    local MAX = Range.MAX_BANDS
    local segs, markers, ticks, pins = {}, {}, {}, {}
    for i = 1, MAX do
        local s = CreateFrame("Button", nil, dist)
        s:SetHeight(RH)
        s.fill = s:CreateTexture(nil, "ARTWORK")
        s.fill:SetAllPoints()
        s.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
        s.hl = s:CreateTexture(nil, "HIGHLIGHT")
        s.hl:SetAllPoints()
        s.hl:SetColorTexture(1, 1, 1, .12)
        s:SetScript("OnClick", function() pick(Range.Bands()[i]) end)
        -- + : split this part in two.
        s.split = CreateFrame("Button", nil, dist)
        s.split:SetSize(18, 18)
        s.split:SetFrameLevel((s:GetFrameLevel() or 1) + 3)
        s.split.bg = s.split:CreateTexture(nil, "BACKGROUND")
        s.split.bg:SetAllPoints()
        s.split.bg:SetTexture("Interface\\AddOns\\MageKit\\Media\\Circle")
        s.split.bg:SetVertexColor(0, 0, 0, .7)
        s.split.t = s.split:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        s.split.t:SetPoint("CENTER", 0, 1)
        s.split.t:SetText("+")
        s.split:SetAlpha(.35)
        s.split:SetScript("OnClick", function() if Range.SplitBand(i) then Changed() end end)
        Tip(s.split, "Split", "Adds a part here, with a color of its own.")
        s.split.onEnter = function(self) self:SetAlpha(1) end
        s.split.onLeave = function(self) self:SetAlpha(.35) end
        Tip(s, "Part", "Click: change its color.")
        s.onEnter = function() s.split:SetAlpha(1) end
        s.onLeave = function() s.split:SetAlpha(.35) end
        segs[i] = s

        -- Marker at the end of part i: a line through the bar and a gold diamond.
        local m = CreateFrame("Button", nil, dist)
        m:SetSize(20, RH + 34)
        m:SetFrameLevel((s:GetFrameLevel() or 1) + 2)
        m.line = m:CreateTexture(nil, "OVERLAY")
        m.line:SetSize(2, RH + 6)
        m.line:SetPoint("TOP", 0, 3)
        m.line:SetColorTexture(1, 1, 1, .9)
        m.dia = m:CreateTexture(nil, "OVERLAY")
        m.dia:SetSize(11, 11)
        m.dia:SetPoint("TOP", m.line, "BOTTOM", 0, -3)
        m.dia:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        if m.dia.SetRotation then m.dia:SetRotation(math.pi / 4) end
        m.label = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        m.label:SetPoint("TOP", m.dia, "BOTTOM", 0, -3)
        m:RegisterForClicks("AnyUp")
        m:EnableMouseWheel(true)
        m:SetScript("OnMouseWheel", function(_, delta) p.Step(i, delta > 0 and 1 or -1) end)
        m:SetScript("OnClick", function(_, button)
            if button == "RightButton" and #Range.Bands() > 2 then
                table.remove(Range.Bands(), i)
                Changed()
            end
        end)
        m:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" then return end
            self:SetScript("OnUpdate", function()
                local cx = GetCursorPosition() / (dist:GetEffectiveScale() or 1)
                local left = dist:GetLeft() or 0
                local v = snap(i, YardsAt(cx - left))
                local b = Range.Bands()[i]
                if v and b and b.to ~= v then b.to = v Changed() end
            end)
        end)
        m:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
        m:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
        Tip(m, "Edge", "Drag to move (snaps to distances the game can tell). Mouse wheel steps it. Right-click: join the two parts.")
        markers[i] = m
    end
    for i = 1, 16 do
        local t = dist:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        ticks[i] = t
    end
    local zero = dist:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    zero:SetPoint("TOP", dist, "TOPLEFT", RX, RY - RH - 6)
    zero:SetText("0")
    -- Spell pins: your spells' icons above the ruler at their ranges. Spells
    -- with the same range share one pin (first icon, "+N", all names in its tooltip).
    local PIN_MAX = #Range.AROUND + #Range.SPELLS
    for i = 1, PIN_MAX do
        local pin = CreateFrame("Frame", nil, dist)
        pin:SetSize(24, 24)
        pin:EnableMouse(true)
        pin.icon = pin:CreateTexture(nil, "ARTWORK")
        pin.icon:SetAllPoints()
        pin.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        Glass.RoundIcon(pin, pin.icon)
        pin.more = pin:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pin.more:SetPoint("BOTTOMRIGHT", 6, -2)
        pin.stem = dist:CreateTexture(nil, "BORDER")
        pin.stem:SetWidth(1)
        pin.stem:SetColorTexture(1, 1, 1, .25)
        pin:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine((self.yards or 0) .. " yd")
            for _, sp in ipairs(self.spells or {}) do
                GameTooltip:AddLine("|T" .. (sp.icon or "") .. ":16|t " .. (sp.name or ""), 1, 1, 1)
            end
            GameTooltip:Show()
        end)
        pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pins[i] = pin
    end
    p.segs, p.markers, p.pins = segs, markers, pins

    local function KnownSpell(id)
        if IsPlayerSpell and IsPlayerSpell(id) then return true end
        if IsSpellKnown and IsSpellKnown(id) then return true end
        return false
    end

    OnRefresh(function()
        MAXY = maxYards()
        local bands = Range.Bands()
        local n = math.min(#bands, MAX)
        local from = 0
        local markerAt = {}
        for i = 1, MAX do
            local b = i <= n and bands[i]
            local s, m = segs[i], markers[i]
            if b then
                local x1, x2 = X(from), X(b.to or MAXY)
                s:ClearAllPoints()
                s:SetPoint("TOPLEFT", dist, "TOPLEFT", x1, RY)
                s:SetWidth(math.max(2, x2 - x1))
                s.fill:SetVertexColor(b.color[1], b.color[2], b.color[3], b.to and .9 or .55)
                s:Show()
                local pts = Range.SplitPoints(i)
                local canSplit = #bands < MAX and #pts > 0
                if canSplit then
                    local at = b.to and pts[math.ceil(#pts / 2)] or pts[1]
                    s.split:ClearAllPoints()
                    s.split:SetPoint("CENTER", dist, "TOPLEFT", X(at), RY - RH / 2)
                end
                s.split:SetShown(canSplit)
                if b.to then
                    m:ClearAllPoints()
                    m:SetPoint("TOP", dist, "TOPLEFT", X(b.to), RY)
                    m.label:SetText(tostring(b.to))
                    m:Show()
                    markerAt[b.to] = true
                else
                    m:Hide()
                end
                from = b.to or from
            else
                s:Hide() s.split:Hide() m:Hide()
            end
        end
        -- Small grey numbers at the other readable yards.
        local ti = 0
        for _, e in ipairs(Range.Edges()) do
            if not markerAt[e.yards] and ti < #ticks then
                ti = ti + 1
                local t = ticks[ti]
                t:ClearAllPoints()
                t:SetPoint("TOP", dist, "TOPLEFT", X(e.yards), RY - RH - 6)
                t:SetText(tostring(e.yards))
                t:Show()
            end
        end
        for i = ti + 1, #ticks do ticks[i]:Hide() end
        -- Spell pins: group your known spells by range, then place one pin per
        -- range, staggered when two sit close together.
        local groups, order = {}, {}
        local function addSpell(id, yards)
            if not (KnownSpell(id) and yards) then return end
            local name, icon = Util.SpellNameIcon(id)
            if not name then return end
            if not groups[yards] then groups[yards] = {} order[#order + 1] = yards end
            for _, sp in ipairs(groups[yards]) do if sp.name == name then return end end
            table.insert(groups[yards], { name = name, icon = icon })
        end
        for _, sp in ipairs(Range.AROUND) do addSpell(sp.id, sp.frost and Range.FrostReach() or sp.yards) end
        local edges = Range.Edges()
        for _, sp in ipairs(Range.SPELLS) do
            local yards = sp.yards
            local name = Util.SpellNameIcon(sp.id)
            for _, e in ipairs(edges) do if e.spell and name and e.spell == name then yards = e.yards end end
            addSpell(sp.id, yards)
        end
        table.sort(order)
        local lastX, row = -100, 0
        for i, pin in ipairs(pins) do
            local yards = order[i]
            if yards then
                local list = groups[yards]
                local x = X(yards)
                row = (x - lastX < 26) and (1 - row) or 0
                lastX = x
                pin:ClearAllPoints()
                pin:SetPoint("BOTTOM", dist, "TOPLEFT", x, RY + 10 + row * 28)
                pin.icon:SetTexture(list[1].icon or (ICON .. "INV_Misc_QuestionMark"))
                pin.more:SetText(#list > 1 and ("+" .. (#list - 1)) or "")
                pin.stem:ClearAllPoints()
                pin.stem:SetPoint("TOP", pin, "BOTTOM", 0, 0)
                pin.stem:SetPoint("BOTTOM", dist, "TOPLEFT", x, RY)
                pin.yards, pin.spells = yards, list
                pin:Show() pin.stem:Show()
            else
                pin:Hide() pin.stem:Hide()
                pin.yards, pin.spells = nil, nil
            end
        end
    end)

    p:SetScript("OnShow", function() Range:SetPreview(true) RefreshAll() end)
    p:SetScript("OnHide", function() Range:SetPreview(false) end)
    return p
end

-- ---------------------------------------------------------------------------
-- Barrier page: the curved bar for Ice Barrier, Mana Shield and the wards.
-- ---------------------------------------------------------------------------

-- Opens the game's color picker for the color table `c` ({ r, g, b }), changed in place.
local function PickColor(c)
    local r, g, b = c[1], c[2], c[3]
    local function set(nr, ng, nb) c[1], c[2], c[3] = nr, ng, nb Changed() end
    local function cur() return ColorPickerFrame:GetColorRGB() end
    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
            swatchFunc = function() set(cur()) end, cancelFunc = function() set(r, g, b) end })
    else
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = { r, g, b }
        ColorPickerFrame.func = function() set(cur()) end
        ColorPickerFrame.cancelFunc = function() set(r, g, b) end
        ColorPickerFrame:SetColorRGB(r, g, b)
        ColorPickerFrame:Hide()
        ColorPickerFrame:Show()
    end
end

local function Tip(frame, title, text)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title)
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function BuildBarrier()
    local p = Page("Barrier", "Outer line: time left. Segments: damage it can still take.")
    local Barrier = ns.Barrier
    local function bdb() return db().barrier end
    local DOWN = -10  -- everything sits under the Enable header

    local L, R = 16, 330

    -- One table: a row per barrier with its side (Left / Right) and its color.
    Header(p, "Barriers", L, -62 + DOWN)
    local SIDE_X, COLOR_X = L + 150, L + 290
    local function ColLabel(text, x)
        local fs = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        fs:SetPoint("TOPLEFT", x, -70 + DOWN)
        fs:SetText(text)
    end
    ColLabel("Side", SIDE_X) ColLabel("Color", COLOR_X)
    -- (a barrier's own color, made from its group's the first time you change it)
    local function ColorFor(key)
        local c = bdb().colors
        if type(c[key]) ~= "table" then
            local cur = Barrier.ColorOf(key)
            c[key] = { cur[1], cur[2], cur[3] }
        end
        return c[key]
    end
    local resetColors = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    resetColors:SetSize(110, 22)
    resetColors:SetPoint("TOPLEFT", COLOR_X + 56, -88 + DOWN)
    resetColors:SetText("Reset colors")
    resetColors:SetScript("OnClick", function()
        local c = bdb().colors
        c.ice, c.mana = nil, nil
        for k, v in pairs(Barrier.DEFAULTS.colors) do c[k] = { v[1], v[2], v[3] } end
        Changed()
    end)
    local ROWS = {
        { key = "ice", id = 11426 }, { key = "mana", id = 1463 },
        { key = "fire", id = 543 }, { key = "frost", id = 6143 },
    }
    for i, row in ipairs(ROWS) do
        local y = -88 + DOWN - (i - 1) * 26
        local icon = p:CreateTexture(nil, "ARTWORK")
        icon:SetSize(20, 20)
        icon:SetPoint("TOPLEFT", L, y)
        local name, tex = Util.SpellNameIcon(row.id)
        icon:SetTexture(tex)
        local label = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        label:SetText(name or row.key)
        local buttons = {}
        for j, side in ipairs({ "left", "right" }) do
            local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
            b:SetSize(60, 20)
            b:SetPoint("TOPLEFT", SIDE_X + (j - 1) * 64, y)
            b:SetText(side == "left" and "Left" or "Right")
            b:SetScript("OnClick", function()
                bdb().sides = bdb().sides or {}
                bdb().sides[row.key] = side
                Changed()
            end)
            buttons[side] = b
        end
        local sw = CreateFrame("Button", nil, p)
        sw:SetSize(40, 18)
        sw:SetPoint("TOPLEFT", COLOR_X, y - 1)
        local edge = sw:CreateTexture(nil, "BACKGROUND")
        edge:SetAllPoints()
        edge:SetColorTexture(.5, .5, .5)
        local fill = sw:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
        fill:SetColorTexture(1, 1, 1)
        Tip(sw, "Color", "Click to change.")
        sw:SetScript("OnClick", function() PickColor(ColorFor(row.key)) end)
        OnRefresh(function()
            local c = Barrier.ColorOf(row.key)
            fill:SetVertexColor(c[1], c[2], c[3])
        end)
        OnRefresh(function()
            local cur = Barrier.SideOf(row.key)
            for side, b in pairs(buttons) do
                local fs = b.GetFontString and b:GetFontString()
                if side == cur then
                    if fs then fs:SetTextColor(1, .82, 0) end
                    if b.LockHighlight then b:LockHighlight() end
                else
                    if fs then fs:SetTextColor(.6, .6, .6) end
                    if b.UnlockHighlight then b:UnlockHighlight() end
                end
            end
        end)
    end

    local TOP = -182 + DOWN
    local checks = {}
    checks[1] = Check(p, "Show number", "Absorb left and the spell icon, under the bar.", L, TOP - 26,
        function() return bdb().showNumber ~= false end, function(v) bdb().showNumber = v end)
    checks[2] = Check(p, "Show time left", "Seconds left under the bar. They turn red in the last " .. Barrier.LOW_TIME .. " seconds.", L, TOP - 52,
        function() return bdb().showTimer ~= false end, function(v) bdb().showTimer = v end)
    local size = Slider(p, "Size", L + 4, TOP - 88, 70, 150, 10,
        function() return math.floor((bdb().scale or 1) * 100 + 0.5) end,
        function(v) bdb().scale = v / 100 end,
        function(v) return v .. "%" end)
    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(120, 22)
    reset:SetPoint("TOPLEFT", L + 4, TOP - 140)
    reset:SetText("Reset position")
    reset:SetScript("OnClick", function()
        bdb().point = Barrier.DefaultPoint(bdb().side)
        Changed()
    end)
    local move = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    move:SetSize(130, 22)
    move:SetPoint("LEFT", reset, "RIGHT", 8, 0)
    move:SetText("Move on screen")
    move:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel)
        elseif InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        Barrier:SetUnlocked(true)
    end)
    OnRefresh(function()
        local on = bdb().enabled and true or false
        for _, cb in ipairs(checks) do cb:SetUsable(on) end
        size:SetUsable(on)
    end)

    p:SetScript("OnShow", function() Barrier:SetPreview(true) RefreshAll() end)
    p:SetScript("OnHide", function() Barrier:SetPreview(false) end)
    return p
end

-- ---------------------------------------------------------------------------
-- Arcane Blast page: the stacks bar.
-- ---------------------------------------------------------------------------

local function TextButton(parent, text, w, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- A small color box; click opens the color picker for the table get() returns.
local function Swatch(parent, x, y, tip, get, current)
    local sw = CreateFrame("Button", nil, parent)
    sw:SetSize(34, 16)
    sw:SetPoint("TOPLEFT", x, y)
    local edge = sw:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    edge:SetColorTexture(.5, .5, .5)
    local fill = sw:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(1, 1, 1)
    Tip(sw, tip, "Click to change.")
    sw:SetScript("OnClick", function() PickColor(get()) end)
    OnRefresh(function()
        local c = current()
        fill:SetVertexColor(c[1], c[2], c[3])
    end)
    return sw
end

local function BuildBlast()
    local p = Page("Arcane Blast", "Segments: your stacks (up to 4). Line: time before they drop (18 s from the first cast).")
    local Blast = ns.Blast
    local function bd() return db().blast end
    local L, R = 16, 340

    -- Show
    Header(p, "Show", L, -72)
    Radio(p, "When", L + 4, -98, {
        { text = "With stacks", value = "stacks" },
        { text = "Stacks or combat", value = "combat" },
        { text = "Always", value = "always" },
    }, function() return bd().show end, function(v) bd().show = v end)
    local y = -142
    local function check(text, desc, key, x)
        local cb = Check(p, text, desc, x or L, y, function() return bd()[key] end, function(v) bd()[key] = v end)
        y = y - 24
        return cb
    end
    check("Only in dungeons and raids", "Keeps the bar out of the open world.", "instancesOnly")
    check("Stack number", "A big number by the bar.", "number")
    check("Seconds left", "Next to the bar.", "seconds")
    check("Decimals under 10 seconds", "7.4 instead of 8.", "decimals", L + 20)
    check("Cast time mark", "A small mark on the line for your Arcane Blast cast time. Once the line is shorter than the mark, another cast won't land in time.", "castMark")
    check("Glow at 4 stacks", nil, "glow")

    Header(p, "Arcane Wrath", L, y - 10)
    y = y - 36
    check("Arcane Wrath icon", "Next to the bar, glowing when Arcane Wrath is ready.", "wrath")
    Radio(p, "", L + 20, y + 14, {
        { text = "Only when ready", value = false },
        { text = "Always, with its cooldown", value = true },
    }, function() return bd().wrathAlways and true or false end, function(v) bd().wrathAlways = v end)

    Radio(p, "Style", L + 4, -382, {
        { text = "Straight", value = "bar" },
        { text = "Curved, like the barrier", value = "arc" },
    }, function() return Blast.Curved() and "arc" or "bar" end, function(v) bd().style = v end)

    -- Warning and sounds
    Header(p, "Warning", R, -72)
    Slider(p, "Warn before the stacks drop", R + 4, -98, 1, 8, 1,
        function() return bd().warn or 3 end, function(v) bd().warn = v end,
        function(v) return v .. " s" end)
    Header(p, "Sounds", R, -150)
    y = -176
    check("At 4 stacks", nil, "sound4", R)
    check("When the warning starts", nil, "soundWarn", R)
    check("When Arcane Wrath is ready", nil, "soundWrath", R)

    -- Look
    Header(p, "Look", R, -258)
    for i, t in ipairs(Blast.THEMES) do
        local b = TextButton(p, t.name, 70, function()
            bd().theme, bd().custom = t.key, nil
            Changed()
        end)
        b:SetPoint("TOPLEFT", R + ((i - 1) % 3) * 74, -284 - math.floor((i - 1) / 3) * 24)
        OnRefresh(function()
            local fs = b.GetFontString and b:GetFontString()
            local on = bd().theme == t.key and type(bd().custom) ~= "table"
            if fs then fs:SetTextColor(on and 1 or .6, on and .82 or .6, on and 0 or .6) end
            if on and b.LockHighlight then b:LockHighlight() elseif b.UnlockHighlight then b:UnlockHighlight() end
        end)
    end
    local customLabel = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    customLabel:SetPoint("TOPLEFT", R + 2, -338)
    customLabel:SetText("Your own color")
    Swatch(p, R + 110, -336, "Your own color",
        function()
            if type(bd().custom) ~= "table" then
                local _, light = Blast.Colors()
                bd().custom = { light[1], light[2], light[3] }
            end
            return bd().custom
        end,
        function() local _, light = Blast.Colors() return light end)
    local line = Radio(p, "Time line", R + 4, -362, {
        { text = "Below", value = "below" },
        { text = "Above", value = "above" },
    }, function() return bd().linePos end, function(v) bd().linePos = v end)
    -- (curved: which side of you instead of the line's place)
    local side = Radio(p, "Side", R + 4, -362, {
        { text = "Left", value = "left" },
        { text = "Right", value = "right" },
    }, function() return bd().side == "left" and "left" or "right" end, Blast.SetSide)
    local width = Slider(p, "Width", R + 4, -406, 100, 300, 10,
        function() return bd().width or 160 end, function(v) bd().width = v end)
    Slider(p, "Size", R + 4, -450, 70, 150, 10,
        function() return math.floor((bd().scale or 1) * 100 + 0.5) end,
        function(v) bd().scale = v / 100 end,
        function(v) return v .. "%" end)
    y = -496
    local castBar = check("Above the cast bar", "Sits just above the game's cast bar instead of where you moved it.", "castBar", R)
    -- only what the chosen style uses
    OnRefresh(function()
        local curved = Blast.Curved()
        for _, w in ipairs({ line, width, castBar }) do w:SetShown(not curved) end
        side:SetShown(curved)
    end)

    -- Test / move / reset
    local test = TextButton(p, "Test", 90, function(self)
        Blast:Test()
        Changed()
    end)
    test:SetPoint("TOPLEFT", L + 4, -440)
    Tip(test, "Test", "Plays four casts and the full countdown, so you can set the bar up out of combat. Click again to stop.")
    OnRefresh(function() test:SetText(Blast.test and "Stop test" or "Test") end)
    local reset = TextButton(p, "Reset position", 120, function()
        Blast.ResetPoint()
        Changed()
    end)
    reset:SetPoint("LEFT", test, "RIGHT", 8, 0)
    local move = TextButton(p, "Move on screen", 130, function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel)
        elseif InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        if not Blast.Curved() then bd().castBar = false end
        Blast:SetUnlocked(true)
    end)
    move:SetPoint("TOPLEFT", test, "BOTTOMLEFT", 0, -6)

    p:SetScript("OnShow", function() Blast:SetPreview(true) RefreshAll() end)
    p:SetScript("OnHide", function() Blast:SetPreview(false) end)
    return p
end

-- ---------------------------------------------------------------------------
-- Scrolls page: right-click to comprehend.
-- ---------------------------------------------------------------------------

local function BuildScrolls()
    local p = Page("Scrolls", "Right-click an untranslated scroll in your bags to cast Comprehend Scroll on it.")
    local S = ns.Scrolls
    local function sd() return db().scrolls end
    local L = 16
    local y = -122
    local function check(text, desc, key, x)
        local cb = Check(p, text, desc, x or L, y, function() return sd()[key] end, function(v) sd()[key] = v end)
        y = y - 24
        return cb
    end

    Header(p, "Bags", L, -96)
    check("Right-click to comprehend",
        "Right-click an untranslated scroll in your bags: MageKit casts Comprehend Scroll on it. Left-click and drag work as usual. Out of combat only: in combat your bags behave as normal.",
        "rightClick")
    check("Tooltip hint", "Adds \"Right-click: Comprehend Scroll\" to the scroll's tooltip.", "hint")
    local colorLabel = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    colorLabel:SetPoint("TOPLEFT", L + 4, y - 6)
    colorLabel:SetText("Color")
    Swatch(p, L + 90, y - 4, "Color",
        function()
            if type(sd().color) ~= "table" then sd().color = { unpack(S.DEFAULTS.color) } end
            return sd().color
        end,
        function() return sd().color or S.DEFAULTS.color end)
    local resetColor = TextButton(p, "Reset color", 100, function()
        sd().color = { unpack(S.DEFAULTS.color) }
        Changed()
    end)
    resetColor:SetPoint("TOPLEFT", L + 134, y - 1)
    y = y - 40

    Header(p, "Your scrolls", L, y)
    local status = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    status:SetPoint("TOPLEFT", L + 4, y - 28)
    status:SetJustifyH("LEFT")
    OnRefresh(function()
        local n = #S.Find()
        local known = S.CanTry()
        local text = n == 0 and "No untranslated scrolls in your bags." or
            (n == 1 and "1 untranslated scroll in your bags." or n .. " untranslated scrolls in your bags.")
        if not known then text = text .. "\n|cffff8040Learn Comprehend Scroll from a mage trainer (level 6) first.|r" end
        status:SetText(text)
    end)
    local list = TextButton(p, "List in chat", 110, function() S.Report() end)
    list:SetPoint("TOPLEFT", L + 4, y - 64)
    Tip(list, "List in chat", "Prints every untranslated scroll in your bags with the Comprehension skill it needs.")

    local note = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", L + 4, y - 104)
    note:SetWidth(560)
    note:SetJustifyH("LEFT")
    note:SetText("Using Baganator? Right-click works there too. For the scroll mark, turn on "
        .. "\"MageKit: Untranslated scrolls\" under Baganator > Icon Corners.")
    return p
end

-- Trade: its switch, then what it does, with the picture from the What's new scroll.
local function BuildTrade()
    local p = Page("Trade")
    local about = ns.Trade.ABOUT
    local file, w, h, right, bottom = unpack(about.picture)
    local edge = p:CreateTexture(nil, "ARTWORK")
    edge:SetColorTexture(.35, .23, .09, 1)
    edge:SetSize(w + 4, h + 4)
    edge:SetPoint("TOPLEFT", 16, -64)
    local pic = p:CreateTexture(nil, "ARTWORK", nil, 1)
    pic:SetTexture(file)
    pic:SetTexCoord(0, right, 0, bottom)
    pic:SetSize(w, h)
    pic:SetPoint("CENTER", edge)
    p.picture = pic
    local name = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    name:SetPoint("TOPLEFT", edge, "BOTTOMLEFT", 0, -14)
    name:SetText(about.name)
    local text = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)
    text:SetWidth(w + 4)
    text:SetJustifyH("LEFT")
    text:SetText(about.text)
    p.text = text
    local levels = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    levels:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -14)
    levels:SetText("Lower level players")
    local more = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    more:SetPoint("TOPLEFT", levels, "BOTTOMLEFT", 0, -6)
    more:SetWidth(w + 4)
    more:SetJustifyH("LEFT")
    more:SetText(about.levels)
    p.levels = more
    return p
end

-- ---------------------------------------------------------------------------
-- Spell Overlay page: proc art around your character, with a countdown.
-- ---------------------------------------------------------------------------

local function BuildOverlay()
    local p = Page("Spell Overlay", "Big art around your character when a proc is up, shrinking as it runs out.")
    local O = ns.Overlay
    local function od() return db().overlay end
    local L, R = 16, 340
    local y
    local function check(text, desc, get, set, x)
        local cb = Check(p, text, desc, x or L, y, get, set)
        y = y - 24
        return cb
    end

    -- Procs
    Header(p, "Procs", L, -72)
    y = -98
    for _, pr in ipairs(O.PROCS) do
        local cb = check(pr.name, pr.desc,
            function() return od().procs[pr.key] ~= false end,
            function(v) od().procs[pr.key] = v end)
        OnRefresh(function()
            local known = Util.KnowsAny(type(pr.talent) == "table" and pr.talent or { pr.talent })
            if cb.label then cb.label:SetTextColor(known and 1 or .6, known and 1 or .6, known and 1 or .6) end
        end)
    end
    Slider(p, "Heating Up art from", L + 4, y - 10, 1, 3, 1,
        function() return od().heatingFrom or 1 end, function(v) od().heatingFrom = v end,
        function(v) return v == 1 and "1 stack" or v .. " stacks" end)
    local note = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", L + 4, y - 60)
    note:SetWidth(300)
    note:SetJustifyH("LEFT")
    note:SetText("Grey names: you don't have that talent yet. Hot Streak, Brain Freeze and Impact procs "
        .. "aren't in WoW Forever, so they aren't here.")

    -- Show
    Header(p, "Show", R, -72)
    y = -98
    check("Art around your character", "The game's own proc art, left and right of your character (Presence of Mind above).",
        function() return od().art end, function(v) od().art = v end, R)
    check("Countdown", "A brighter layer over the art shrinks toward its middle as the proc runs out; the art stays whole. "
        .. "In combat, when the game hides the buff, it counts from when the proc came up.",
        function() return od().timer ~= false end, function(v) od().timer = v end, R)
    check("Only in combat", "Keeps the art away while you're out of combat.",
        function() return od().combatOnly end, function(v) od().combatOnly = v end, R)
    check("Don't draw it twice", "When the game shows its own spell alert for a proc, MageKit leaves that one to the game.",
        function() return od().leaveGame end, function(v) od().leaveGame = v end, R)

    -- Look
    Header(p, "Look", R, -232)
    Slider(p, "Size", R + 4, -258, 50, 150, 10,
        function() return math.floor((od().scale or .8) * 100 + 0.5) end,
        function(v) od().scale = v / 100 end,
        function(v) return v .. "%" end)
    Slider(p, "Opacity", R + 4, -302, 20, 100, 5,
        function() return math.floor((od().alpha or O.DEFAULTS.alpha) * 100 + 0.5) end,
        function(v) od().alpha = v / 100 end,
        function(v) return v .. "%" end)
    Slider(p, "Height", R + 4, -346, -300, 300, 10,
        function() return od().y or 0 end, function(v) od().y = v end,
        function(v) return v == 0 and "middle" or (v > 0 and "+" or "") .. v end)

    -- Test / reset
    local test = TextButton(p, "Test", 90, function()
        O:Test()
        Changed()
    end)
    test:SetPoint("TOPLEFT", L + 4, -420)
    Tip(test, "Test", "Shows each proc's art for a moment, one after the other. Click again to stop.")
    OnRefresh(function() test:SetText(O.test and "Stop test" or "Test") end)
    local reset = TextButton(p, "Reset look", 110, function()
        local def = O.DEFAULTS
        od().scale, od().alpha, od().y = def.scale, def.alpha, def.y
        Changed()
    end)
    reset:SetPoint("LEFT", test, "RIGHT", 8, 0)

    p:SetScript("OnShow", function() O:SetPreview(true) RefreshAll() end)
    p:SetScript("OnHide", function() O:SetPreview(false) end)
    return p
end

-- Reminder tab (reagents): how many to carry; reminded in capitals when low.
local function BuildReagents()
    local p = Page("Reminder", "Reminds you in a capital when a reagent is low. Once per visit.")
    Header(p, "Keep", 16, -96)
    local S = ns.Supplies
    local function keepSlider(key, label, x, y, step)
        return Slider(p, label, x, y, 0, S.MAX_KEEP[key], step,
            function() return db().keep[key] or S.DEFAULT_KEEP[key] end,
            function(v) db().keep[key] = v end,
            function(v) return v == 0 and "off" or tostring(v) end)
    end
    GreyWhenOff("Reminder", {
        keepSlider("powder", "Arcane Powder", 20, -124, 5),
        keepSlider("teleport", "Rune of Teleportation", 20, -172, 1),
        keepSlider("portal", "Rune of Portals", 20, -220, 1),
    })
    return p
end

-- Macros: the three macros as icons to drag, at the top of the list.
local function BuildMacros()
    local p = Page("Macros", "Drag an icon to your action bars. Each one picks the right spell or item for you.")
    Macros(p, -86)
    return p
end

-- Tabs in the order they show under MageKit.
local pages = {}

function Options:Init()
    panel = Build()
    local subs = {
        BuildMacros(), BuildQuickBuff(), BuildReagents(), BuildRange(), BuildBarrier(), BuildBlast(), BuildScrolls(), BuildTrade(), BuildOverlay(),
    }
    pages = { panel }
    for _, sp in ipairs(subs) do pages[#pages + 1] = sp end
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "MageKit")
        if Settings.RegisterCanvasLayoutSubcategory then
            for _, sp in ipairs(subs) do
                sp.category = Settings.RegisterCanvasLayoutSubcategory(category, sp, sp.name)
            end
        end
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        for _, sp in ipairs(subs) do
            sp.parent = "MageKit"
            InterfaceOptions_AddCategory(sp)
        end
    end
end

function Options:Refresh()
    for _, pg in ipairs(pages) do
        if pg:IsShown() then RefreshAll() return end
    end
end

-- Opens the options; with a tab name ("Range"), straight to that tab.
function Options:Open(tab)
    if not panel then
        -- never built: MageKit stays off on characters that aren't mages
        Util.Print("MageKit only runs on mages.")
        return
    end
    local page, cat = panel, category
    for _, pg in ipairs(pages) do
        if tab and pg.name == tab then page, cat = pg, pg.category or category end
    end
    local function ID(c) return c.GetID and c:GetID() or c.ID end
    if cat and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(ID(cat))
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(page)
        InterfaceOptionsFrame_OpenToCategory(page)
    end
end

-- Addon compartment (the addons button by the minimap), if the client has it.
function MageKit_OpenOptions() Options:Open() end
