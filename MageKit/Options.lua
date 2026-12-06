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
    sub:SetText("Quick Buff: one button for your missing buffs. Right-click it for options.")

    local L = 16

    -- Left column: the button
    Header(p, "Button", L, -70)
    Check(p, "Show Quick Buff", "In combat it casts what it had ready at the pull.", L, -96,
        function() return db().shown end, function(v) db().shown = v end)
    local pin = Check(p, "Pin under party frames", "Under your last party frame, or your player frame when solo.", L, -122,
        function() return db().anchor == "party" end,
        function(v) db().anchor = v and "party" or "free" end)

    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(140, 22)
    reset:SetPoint("TOPLEFT", L, -156)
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
    hint:SetText("Drag to an action bar.")
    for i, m in ipairs(ns.MACRO_LIST) do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(ICON_SIZE, ICON_SIZE)
        b:SetPoint("TOPLEFT", R + (i - 1) * 72 + 20, -116)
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
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        OnRefresh(function() tex:SetTexture(m.icon() or 134400) end)
    end

    local note = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", L, -200)
    note:SetText("Keybind: Keybindings > AddOns > MageKit.")

    p:SetScript("OnShow", RefreshAll)
    return p
end

-- ---------------------------------------------------------------------------
-- Buffs page: a table of buffs by Solo / Group / Dungeon / Raid
-- ---------------------------------------------------------------------------


-- A small spell (or item) icon with its name, for a row of a table.
local function RowLabel(parent, row, x, y)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(170, 24)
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
    fs:SetText(name or row.label)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if row.desc then
            GameTooltip:AddLine(row.label)
            GameTooltip:AddLine(row.desc, 1, 1, 1, true)
        elseif row.item and GameTooltip.SetItemByID then GameTooltip:SetItemByID(row.item)
        elseif not row.item and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(row.spell)
        else GameTooltip:AddLine(name or row.label) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return tex
end

-- A table of rows by None / Solo / Group / Dungeon / Raid.
--   get(row, ctx) -> bool, set(row, ctx, on). None clears the row.
--   row.group: rows with different groups get a small gap between them.
-- Returns the y below the last row.
local function ContextTable(p, rows, top, get, set)
    local NAME_X, COL_X, COL_W, ROW_H = 20, 210, 70, 28
    local cols = { { none = true, label = "None" } }
    for _, ctx in ipairs(ns.CONTEXTS) do cols[#cols + 1] = { ctx = ctx, label = ns.CONTEXT_LABELS[ctx] } end
    for i, c in ipairs(cols) do
        local h = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        h:SetPoint("TOP", p, "TOPLEFT", COL_X + (i - 1) * COL_W + 11, top)
        h:SetText(c.label)
    end
    local here = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    here:SetPoint("TOPLEFT", NAME_X, top)
    OnRefresh(function() here:SetText("Now: |cffffd100" .. ns.CONTEXT_LABELS[ns.Context()] .. "|r") end)

    local function any(row)
        for _, ctx in ipairs(ns.CONTEXTS) do if get(row, ctx) then return true end end
        return false
    end

    local y, lastGroup = top - 22, nil
    for _, row in ipairs(rows) do
        if lastGroup and row.group ~= lastGroup then y = y - 8 end
        lastGroup = row.group
        local icon = RowLabel(p, row, NAME_X, y)
        for i, c in ipairs(cols) do
            local cb = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
            cb:SetSize(24, 24)
            cb:SetPoint("TOPLEFT", COL_X + (i - 1) * COL_W, y)
            if c.none then
                cb:SetScript("OnClick", function()
                    if InCombatLockdown() then return end
                    for _, ctx in ipairs(ns.CONTEXTS) do set(row, ctx, false) end
                    Changed()
                end)
                OnRefresh(function() cb:SetChecked(not any(row)) end)
            else
                cb:SetScript("OnClick", function(self)
                    if InCombatLockdown() then return end
                    set(row, c.ctx, self:GetChecked() and true or false)
                    Changed()
                end)
                OnRefresh(function() cb:SetChecked(get(row, c.ctx) and true or false) end)
            end
        end
        OnRefresh(function() icon:SetDesaturated(not any(row)) end)
        y = y - ROW_H
    end
    return y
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
    sub:SetWidth(600)
    sub:SetJustifyH("LEFT")
    sub:SetText("Where to keep each buff up. Armor, Amplify / Dampen: one per column.")

    local rows = {}
    for _, r in ipairs(ns.ROWS) do
        rows[#rows + 1] = { key = r.key, spell = r.spell, label = r.label, group = r.buff }
    end
    local y = ContextTable(p, rows, -70,
        function(row, ctx) return db().when[row.key] and db().when[row.key][ctx] end,
        function(row, ctx, on) ns.SetWhen(db(), row.key, ctx, on) end)

    -- Details
    local D = y - 16
    Header(p, "Details", 16, D)
    Slider(p, "Brilliance at", 20, D - 28, 1, 5, 1,
        function() return db().groupThreshold end, function(v) db().groupThreshold = v end,
        function(v) return v .. " missing" end)
    Slider(p, "Rebuff under", 20, D - 76, 0, 30, 1,
        function() return db().expireMinutes end, function(v) db().expireMinutes = v end,
        function(v) return v == 0 and "when gone" or (v .. " min") end)
    Check(p, "Intellect on warriors, rogues", nil, 330, D - 26,
        function() return not db().skipManaless end, function(v) db().skipManaless = not v end)
    Check(p, "Buff my target", "Outside your group, once the group is done.", 330, D - 52,
        function() return db().buffTarget end, function(v) db().buffTarget = v end)
    Check(p, "Buff the whole raid", "Off: only your own party.", 330, D - 78,
        function() return db().scanRaid end, function(v) db().scanRaid = v end)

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
    sub:SetText("Conjured when below. 0 = off.")

    local function keepSlider(key, label, x, y, step)
        local S = ns.Supplies
        return Slider(p, label, x, y, 0, S.MAX_KEEP[key], step,
            function() return db().keep[key] or S.DEFAULT_KEEP[key] end,
            function(v) db().keep[key] = v end,
            function(v) return v == 0 and "off" or tostring(v) end)
    end

    Header(p, "Mana gems", 16, -70)
    local gemRows = {}
    for _, g in ipairs(ns.Supplies.CONJURE[1].gems) do
        gemRows[#gemRows + 1] = { key = g.key, item = g.item, label = g.label }
    end
    local y = ContextTable(p, gemRows, -96,
        function(row, ctx) return ns.Supplies.GemWanted(row.key, ctx) end,
        function(row, ctx, on)
            db().gemWhen[row.key] = db().gemWhen[row.key] or {}
            db().gemWhen[row.key][ctx] = on or nil
        end)

    local Y = y - 16
    Header(p, "Keep conjured", 16, Y)
    keepSlider("water", "Water", 20, Y - 28, 5)
    keepSlider("food", "Food", 20, Y - 76, 5)

    Header(p, "Keep reagents", 330, Y)
    keepSlider("powder", "Arcane Powder", 334, Y - 28, 5)
    keepSlider("teleport", "Rune of Teleportation", 334, Y - 76, 1)
    keepSlider("portal", "Rune of Portals", 334, Y - 124, 1)
    Check(p, "Remind me in cities", "In a capital, when a reagent is low. Once per visit.", 16, Y - 124,
        function() return db().cityReminder end, function(v) db().cityReminder = v end)

    p:SetScript("OnShow", RefreshAll)
    return p
end

-- ---------------------------------------------------------------------------
-- XP bonus page: which XP buffs Quick Buff reminds you of while you level
-- ---------------------------------------------------------------------------

local function BuildXP()
    local p = CreateFrame("Frame")
    p.name = "XP bonus"
    p.parent = "MageKit"
    p:Hide()

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("MageKit XP bonus")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(600)
    sub:SetJustifyH("LEFT")
    sub:SetText("While leveling.")

    local rows = {}
    for _, r in ipairs(ns.XP.ROWS) do
        rows[#rows + 1] = { key = r.key, label = r.label, icon = r.icon, desc = r.desc }
    end
    ContextTable(p, rows, -70,
        function(row, ctx) return ns.XP.Wanted(row.key, ctx) end,
        function(row, ctx, on)
            db().xpWhen[row.key] = db().xpWhen[row.key] or {}
            db().xpWhen[row.key][ctx] = on or nil
        end)

    p:SetScript("OnShow", RefreshAll)
    return p
end

-- ---------------------------------------------------------------------------
-- Order page: what Quick Buff does first, moved with up / down arrows
-- ---------------------------------------------------------------------------

local ARROW = "Interface\\Buttons\\UI-ScrollBar-Scroll%sButton-%s"

local function StepIcon(st)
    if st.icon then return st.icon end
    if st.kind == "buff" then
        for _, b in ipairs(ns.BUFFS) do
            if b.key == st.key then
                local id = b.ranks and b.ranks[1]
                if not id and b.choices then
                    local c = b.choices[db().choice and db().choice[b.key]] or b.choices[b.fallbackOrder and b.fallbackOrder[1]]
                    if not c then for _, any in pairs(b.choices) do c = any; break end end
                    id = c and c.ranks[1]
                end
                local _, icon = Util.SpellNameIcon(id)
                return icon
            end
        end
    elseif st.kind == "conjure" and ns.Supplies then
        for _, def in ipairs(ns.Supplies.CONJURE) do
            if def.key == st.key then
                local item = def.gems and def.gems[1].item or def.items[1]
                return ns.Supplies.ItemIcon(item)
            end
        end
    end
end

local function Arrow(parent, dir, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(30, 30)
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

local function BuildOrder()
    local p = CreateFrame("Frame")
    p.name = "Order"
    p.parent = "MageKit"
    p:Hide()

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("MageKit Order")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("Drag to reorder. Top goes first.")

    local QB = ns.QuickBuff
    local ROW_H, TOP = 38, -70
    local rows = {}
    local dragging   -- step id being dragged

    local function Paint(row)
        local held = dragging and row.step and row.step.id == dragging
        local hover = row:IsMouseOver() and not dragging
        if held then
            row:SetBackdropColor(0.66, 0.49, 1, 0.35)
            row:SetBackdropBorderColor(0.66, 0.49, 1, 1)
        elseif hover then
            row:SetBackdropColor(1, 1, 1, 0.10)
            row:SetBackdropBorderColor(0.72, 0.56, 0.26, 1)
        else
            row:SetBackdropColor(0, 0, 0, 0.35)
            row:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
        end
    end

    -- Which place the cursor is over (1..#rows).
    local function CursorIndex()
        local _, y = GetCursorPosition()
        y = y / (p:GetEffectiveScale() or 1)
        local top = rows[1]:GetTop()
        if not top then return nil end
        return math.max(1, math.min(#rows, math.floor((top - y) / ROW_H) + 1))
    end

    local function StopDrag()
        if not dragging then return end
        dragging = nil
        p:SetScript("OnUpdate", nil)
        Changed()
    end

    for i = 1, #QB.Steps() do
        local row = CreateFrame("Frame", nil, p, BACKDROP_TEMPLATE)
        row:SetSize(380, ROW_H - 4)
        row:SetPoint("TOPLEFT", 16, TOP - (i - 1) * ROW_H)
        if row.SetBackdrop then row:SetBackdrop(ROW_BACKDROP) end
        row:EnableMouse(true)
        row.grip = row:CreateFontString(nil, "ARTWORK", "GameFontDisableLarge")
        row.grip:SetPoint("LEFT", 8, 0)
        row.grip:SetText("=")
        row.num = row:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        row.num:SetPoint("LEFT", 22, 0)
        row.num:SetWidth(22)
        row.num:SetJustifyH("RIGHT")
        row.num:SetText(i .. ".")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(28, 28)
        row.icon:SetPoint("LEFT", 50, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 10, 0)
        row.down = Arrow(row, "Down", function()
            if row.step and QB.MoveStep(row.step.id, 1) then Changed() end
        end)
        row.down:SetPoint("RIGHT", -4, 0)
        row.up = Arrow(row, "Up", function()
            if row.step and QB.MoveStep(row.step.id, -1) then Changed() end
        end)
        row.up:SetPoint("RIGHT", row.down, "LEFT", 0, 0)

        row:SetScript("OnEnter", function() Paint(row) end)
        row:SetScript("OnLeave", function() Paint(row) end)
        row:SetScript("OnMouseDown", function(_, btn)
            if btn ~= "LeftButton" or not row.step then return end
            dragging = row.step.id
            RefreshAll()
            -- The list reorders live while the cursor moves over other rows.
            p:SetScript("OnUpdate", function()
                if not IsMouseButtonDown or not IsMouseButtonDown("LeftButton") then return StopDrag() end
                local at = CursorIndex()
                if at and QB.MoveStepTo(dragging, at) then RefreshAll() end
            end)
        end)
        row:SetScript("OnMouseUp", StopDrag)
        rows[i] = row
    end
    p:SetScript("OnHide", StopDrag)

    OnRefresh(function()
        local list = QB.Order()
        for i, row in ipairs(rows) do
            local st = list[i]
            row.step = st
            row.icon:SetTexture(st and StepIcon(st) or 134400)
            row.label:SetText(st and st.label or "")
            row.up:SetEnabled(i > 1)
            row.down:SetEnabled(i < #list)
            Paint(row)
        end
    end)

    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(120, 24)
    reset:SetPoint("TOPLEFT", 16, TOP - #rows * ROW_H - 6)
    reset:SetText("Reset order")
    reset:SetScript("OnClick", function() QB.ResetOrder(); Changed() end)

    p:SetScript("OnShow", RefreshAll)
    p.rows = rows
    return p
end

local buffsPanel, suppliesPanel, xpPanel, orderPanel

function Options:Init()
    panel = Build()
    buffsPanel = BuildBuffs()
    suppliesPanel = BuildSupplies()
    xpPanel = BuildXP()
    orderPanel = BuildOrder()
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "MageKit")
        if Settings.RegisterCanvasLayoutSubcategory then
            Settings.RegisterCanvasLayoutSubcategory(category, buffsPanel, "Buffs")
            Settings.RegisterCanvasLayoutSubcategory(category, suppliesPanel, "Supplies")
            Settings.RegisterCanvasLayoutSubcategory(category, xpPanel, "XP bonus")
            Settings.RegisterCanvasLayoutSubcategory(category, orderPanel, "Order")
        end
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        InterfaceOptions_AddCategory(buffsPanel)
        InterfaceOptions_AddCategory(suppliesPanel)
        InterfaceOptions_AddCategory(xpPanel)
        InterfaceOptions_AddCategory(orderPanel)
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
