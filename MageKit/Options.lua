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
    sub:SetText("Quick Buff: one button for your missing buffs. Steps and order: Quick Buff page.")

    local L = 16

    -- Left column: the button
    Header(p, "Button", L, -70)
    Check(p, "Show Quick Buff", "Paused in combat.", L, -96,
        function() return db().shown end, function(v) db().shown = v end)
    local pin = Check(p, "Pin under party frames", "Under your last party frame, or your player frame when solo.", L, -122,
        function() return db().anchor == "party" end,
        function(v) db().anchor = v and "party" or "free" end)

    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(140, 22)
    reset:SetPoint("TOPLEFT", L, -156)
    reset:SetText("Reset to defaults")
    reset:SetScript("OnClick", function()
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

    -- Reagents: how many to carry; reminded in capitals when low.
    Header(p, "Reagents", L, -206)
    local function keepSlider(key, label, x, y, step)
        local S = ns.Supplies
        return Slider(p, label, x, y, 0, S.MAX_KEEP[key], step,
            function() return db().keep[key] or S.DEFAULT_KEEP[key] end,
            function(v) db().keep[key] = v end,
            function(v) return v == 0 and "off" or tostring(v) end)
    end
    keepSlider("powder", "Arcane Powder", L + 4, -234, 5)
    keepSlider("teleport", "Rune of Teleportation", L + 4, -282, 1)
    keepSlider("portal", "Rune of Portals", R, -234, 1)
    Check(p, "Remind me in cities", "In a capital, when a reagent is low. Once per visit.", R, -284,
        function() return db().cityReminder end, function(v) db().cityReminder = v end)

    local note = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", L, -340)
    note:SetText("Keybind: Keybindings > AddOns > MageKit.")

    p:SetScript("OnShow", RefreshAll)
    return p
end

-- ---------------------------------------------------------------------------
-- Quick Buff page: one table of every step. Each box is a step, in the order
-- Quick Buff does them (drag a box or use its arrows). Inside a box: where it
-- runs (Solo / Group / Dungeon / Raid) and its setting.
-- ---------------------------------------------------------------------------

-- A small spell (or item) icon with its name, for a row of the table.
local function RowLabel(parent, row, x, y)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(150, 24)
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
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if row.desc then
            GameTooltip:AddLine(row.label)
            GameTooltip:AddLine(row.desc, 1, 1, 1, true)
        elseif row.item and GameTooltip.SetItemByID then GameTooltip:SetItemByID(row.item)
        elseif not row.item and row.spell and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(row.spell)
        else GameTooltip:AddLine(name or row.label) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return tex, b
end

-- "<  20  >": a small number picker that fits in a table row.
local PAGE = "Interface\\Buttons\\UI-SpellbookIcon-%sPage-%s"
local function Stepper(parent, x, y, minV, maxV, step, get, set, fmt, tip)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(112, 24)
    holder:SetPoint("TOPLEFT", x, y)
    local value = holder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    value:SetPoint("CENTER", 0, 0)
    value:SetWidth(72)
    local function button(dir, delta)
        local b = CreateFrame("Button", nil, holder)
        b:SetSize(22, 22)
        b:SetNormalTexture(PAGE:format(dir, "Up"))
        b:SetPushedTexture(PAGE:format(dir, "Down"))
        b:SetDisabledTexture(PAGE:format(dir, "Disabled"))
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b:SetScript("OnClick", function()
            local v = math.max(minV, math.min(maxV, get() + delta * step))
            if v ~= get() then set(v); Changed() end
        end)
        if tip then
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(tip, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b
    end
    holder.minus = button("Prev", -1)
    holder.minus:SetPoint("LEFT", 0, 0)
    holder.plus = button("Next", 1)
    holder.plus:SetPoint("RIGHT", 0, 0)
    OnRefresh(function()
        local v = get()
        value:SetText(fmt and fmt(v) or tostring(v))
        holder.minus:SetEnabled(v > minV)
        holder.plus:SetEnabled(v < maxV)
    end)
    holder.value = value
    return holder
end

local ARROW = "Interface\\Buttons\\UI-ScrollBar-Scroll%sButton-%s"
local function Arrow(parent, dir, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(28, 28)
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

-- Table geometry (x inside a step box).
local W = 600                 -- box width
local ROW_H, PAD, GAP = 26, 3, 4
local NUM_X, NAME_X = 14, 42
local COL_X, COL_W = 214, 52  -- Solo / Group / Dungeon / Raid checkboxes
local SET_X = 424             -- the setting (threshold)

local function gemSet(key, ctx, on)
    db().gemWhen[key] = db().gemWhen[key] or {}
    db().gemWhen[key][ctx] = on or nil
end
local function xpSet(key, ctx, on)
    db().xpWhen[key] = db().xpWhen[key] or {}
    db().xpWhen[key][ctx] = on or nil
end

local function keepStepper(key, step)
    local S = ns.Supplies
    return function(box, y)
        return Stepper(box, SET_X, y, 0, S.MAX_KEEP[key], step,
            function() return db().keep[key] or S.DEFAULT_KEEP[key] end,
            function(v) db().keep[key] = v end,
            function(v) return v == 0 and "off" or ("keep " .. v) end,
            "Conjured when you have fewer. 0 = off.")
    end
end

-- The rows inside each step's box. A row has get(ctx) / set(ctx, on) for the
-- columns (none = runs everywhere) and an optional setting(box, y).
local function StepRows(st)
    local rows = {}
    if st.kind == "buff" then
        for _, r in ipairs(ns.ROWS) do
            if r.buff == st.key then
                local row = { spell = r.spell, label = r.label,
                    get = function(ctx) return db().when[r.key] and db().when[r.key][ctx] end,
                    set = function(ctx, on) ns.SetWhen(db(), r.key, ctx, on) end }
                if r.key == "brilliance" then
                    row.setting = function(box, y)
                        return Stepper(box, SET_X, y, 1, 5, 1,
                            function() return db().groupThreshold end,
                            function(v) db().groupThreshold = v end,
                            function(v) return "at " .. v .. " missing" end,
                            "Cast when this many in your party need it.")
                    end
                end
                rows[#rows + 1] = row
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
                setting = keepStepper(def.key, 5) }
        end
    elseif st.kind == "decurse" then
        rows[1] = { spell = ns.Decurse.SPELL, label = ns.Decurse.LABEL,
            get = function(ctx) return ns.Decurse.Wanted(ctx) end,
            set = function(ctx, on) ns.Decurse.Set(db(), ctx, on) end }
    elseif st.kind == "xp" then
        for _, r in ipairs(ns.XP.ROWS) do
            if r.key == st.key then
                rows[1] = { icon = r.icon, label = r.label, desc = r.desc,
                    short = r.key == "food" and "Well Fed food" or nil,
                    get = function(ctx) return ns.XP.Wanted(r.key, ctx) end,
                    set = function(ctx, on) xpSet(r.key, ctx, on) end }
            end
        end
    end
    return rows
end

local function BuildQuickBuff()
    local p = CreateFrame("Frame")
    p.name = "Quick Buff"
    p.parent = "MageKit"
    p:Hide()

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("MageKit Quick Buff")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("Top goes first. Drag a step by its dots to move it. Tick where it runs.")

    -- Column headers stay put; the table scrolls under them.
    local here = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    here:SetPoint("TOPLEFT", 16 + NAME_X, -66)
    OnRefresh(function() here:SetText("Now: |cffffd100" .. ns.CONTEXT_LABELS[ns.Context()] .. "|r") end)
    for i, ctx in ipairs(ns.CONTEXTS) do
        local h = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        h:SetPoint("TOP", p, "TOPLEFT", 16 + COL_X + (i - 1) * COL_W + 12, -66)
        h:SetText(ns.CONTEXT_LABELS[ctx])
    end

    local scroll = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -84)
    scroll:SetPoint("BOTTOMRIGHT", -30, 8)
    local c = CreateFrame("Frame", nil, scroll)
    c:SetSize(W, 10)
    scroll:SetScrollChild(c)
    p.content = c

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
            box:SetBackdropColor(0.55, 0.36, 1, 0.55)
            box:SetBackdropBorderColor(0.85, 0.72, 1, 1)
        elseif hover then
            box:SetBackdropColor(1, 1, 1, 0.07)
            box:SetBackdropBorderColor(0.72, 0.56, 0.26, 1)
        elseif dragging then
            box:SetBackdropColor(0, 0, 0, 0.55)
            box:SetBackdropBorderColor(0.2, 0.2, 0.2, 1)
        else
            box:SetBackdropColor(0, 0, 0, 0.35)
            box:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
        end
        if box.glow then box.glow:SetShown(held) end
        for _, d in ipairs(box.grip or {}) do
            if held then d:SetVertexColor(1, 1, 1, 1)
            elseif hover then d:SetVertexColor(1, 0.82, 0, 1)
            else d:SetVertexColor(0.6, 0.6, 0.6, 0.9) end
        end
    end

    -- While dragging: move one place up when the cursor is above the middle of
    -- the step above, one down when below the middle of the step below. (Using
    -- the middle keeps a short step from flipping back and forth over a tall one.)
    local function DragStep()
        local _, y = GetCursorPosition()
        y = y / (p:GetEffectiveScale() or 1)
        local list = QB.Order()
        local at
        for i, st in ipairs(list) do if st.id == dragging then at = i end end
        if not at then return false end
        local function mid(b)
            local t, bo = b:GetTop(), b:GetBottom()
            return t and bo and (t + bo) / 2
        end
        local above, below = list[at - 1], list[at + 1]
        local m = above and mid(boxes[above.id])
        if m and y > m then return QB.MoveStep(dragging, -1) end
        m = below and mid(boxes[below.id])
        if m and y < m then return QB.MoveStep(dragging, 1) end
        return false
    end

    local function StopDrag()
        if not dragging then return end
        dragging = nil
        p:SetScript("OnUpdate", nil)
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

        box.num = box:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        box.num:SetPoint("TOPLEFT", NUM_X, -PAD - 5)
        box.num:SetWidth(22)
        box.num:SetJustifyH("RIGHT")

        local icons, labels = {}, {}
        for r, row in ipairs(rows) do
            local y = -PAD - (r - 1) * ROW_H - 1
            icons[r], labels[r] = RowLabel(box, row, NAME_X, y)
            if row.get then
                for i, ctx in ipairs(ns.CONTEXTS) do
                    local cb = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
                    cb:SetSize(24, 24)
                    cb:SetPoint("TOPLEFT", COL_X + (i - 1) * COL_W, y)
                    cb:SetScript("OnClick", function(self)
                        row.set(ctx, self:GetChecked() and true or false)
                        Changed()
                    end)
                    OnRefresh(function() cb:SetChecked(row.get(ctx) and true or false) end)
                end
            else
                local any = box:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
                any:SetPoint("TOPLEFT", COL_X, y - 6)
                any:SetWidth(COL_W * 4 - 28)
                any:SetText("everywhere")
            end
            if row.setting then row.setting(box, y) end
            OnRefresh(function()
                local on
                if row.get then
                    for _, ctx in ipairs(ns.CONTEXTS) do if row.get(ctx) then on = true end end
                else
                    on = (db().keep[st.key] or ns.Supplies.DEFAULT_KEEP[st.key] or 0) > 0
                end
                icons[r]:SetDesaturated(not on)
            end)
        end

        box.down = Arrow(box, "Down", function()
            if QB.MoveStep(st.id, 1) then Changed() end
        end)
        box.down:SetPoint("RIGHT", -2, 0)
        box.up = Arrow(box, "Up", function()
            if QB.MoveStep(st.id, -1) then Changed() end
        end)
        box.up:SetPoint("RIGHT", box.down, "LEFT", 2, 0)

        box:SetScript("OnEnter", function() Paint(box) end)
        box:SetScript("OnLeave", function() Paint(box) end)
        function box._down(btn)
            if btn ~= "LeftButton" then return end
            dragging = st.id
            RefreshAll()
            p:SetScript("OnUpdate", function()
                if not IsMouseButtonDown or not IsMouseButtonDown("LeftButton") then return StopDrag() end
                if DragStep() then RefreshAll() end
            end)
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
    p:SetScript("OnHide", StopDrag)
    p.boxes = boxes

    -- Below the table: settings for every buff.
    local more = CreateFrame("Frame", nil, c)
    more:SetSize(W, 150)
    Header(more, "All buffs", 0, -4)
    Slider(more, "Rebuff under", 4, -32, 0, 30, 1,
        function() return db().expireMinutes end, function(v) db().expireMinutes = v end,
        function(v) return v == 0 and "when gone" or (v .. " min") end)
    local reset = CreateFrame("Button", nil, more, "UIPanelButtonTemplate")
    reset:SetSize(120, 22)
    reset:SetPoint("TOPLEFT", 4, -84)
    reset:SetText("Reset order")
    reset:SetScript("OnClick", function() QB.ResetOrder(); Changed() end)
    Check(more, "Intellect on warriors, rogues", nil, 300, -28,
        function() return not db().skipManaless end, function(v) db().skipManaless = not v end)
    Check(more, "Buff my target", "Outside your group, once the group is done.", 300, -54,
        function() return db().buffTarget end, function(v) db().buffTarget = v end)
    Check(more, "Buff the whole raid", "Off: only your own party.", 300, -80,
        function() return db().scanRaid end, function(v) db().scanRaid = v end)

    -- Lay the boxes out in your order.
    OnRefresh(function()
        local y = 0
        for i, st in ipairs(QB.Order()) do
            local box = boxes[st.id]
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", 0, -y)
            box.index = i
            box.num:SetText(i .. ".")
            box.up:SetEnabled(i > 1)
            box.down:SetEnabled(i < #QB.Steps())
            Paint(box)
            y = y + box.h + GAP
        end
        more:ClearAllPoints()
        more:SetPoint("TOPLEFT", 0, -(y + 10))
        c:SetHeight(y + 10 + 120)
    end)

    p:SetScript("OnShow", RefreshAll)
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

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Range")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("How far your enemy target is. Move on screen, then drag it where you like.")

    local L, R = 16, 330

    -- Style: two picture cards, click one.
    local CARD_W, CARD_H = 220, 86
    local SAMPLE = { .55, .90, .60 }
    for i, st in ipairs(Range.STYLES) do
        local card = CreateFrame("Button", nil, p, BACKDROP_TEMPLATE)
        card:SetSize(CARD_W, CARD_H)
        card:SetPoint("TOPLEFT", L + (i - 1) * (CARD_W + 16), -62)
        if card.SetBackdrop then
            card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
            card:SetBackdropColor(.08, .08, .1, .9)
        end
        card:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        if st.value == "text" then
            local pill = CreateFrame("Frame", nil, card)
            pill:SetSize(84, 26)
            pill:SetPoint("CENTER", 0, 10)
            local panel = Glass.Panel(pill)
            panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], 26)
            local halo = Glass.Halo(pill)
            halo:SetAllPoints(pill)
            halo:SetColor(SAMPLE[1], SAMPLE[2], SAMPLE[3], .45)
            local t = pill:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            t:SetPoint("CENTER")
            t:SetText("8-30 yd")
            t:SetTextColor(SAMPLE[1], SAMPLE[2], SAMPLE[3])
        else
            local ring = card:CreateTexture(nil, "ARTWORK")
            ring:SetSize(120, 30)
            ring:SetPoint("CENTER", 0, 20)
            ring:SetTexture("Interface\\AddOns\\MageKit\\Media\\Circle")
            ring:SetTexCoord(0, 1, 0.5, 1)
            ring:SetVertexColor(SAMPLE[1], SAMPLE[2], SAMPLE[3])
            local t = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            t:SetPoint("TOP", ring, "BOTTOM", 0, 2)
            t:SetText("8-30")
            t:SetTextColor(SAMPLE[1], SAMPLE[2], SAMPLE[3])
        end
        local name = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        name:SetPoint("BOTTOM", 0, 8)
        name:SetText(st.text)
        card:SetScript("OnClick", function() rdb().style = st.value Changed() end)
        OnRefresh(function()
            local on = Range.Style() == st.value
            if card.SetBackdropBorderColor then
                if on then card:SetBackdropBorderColor(1, .82, 0, 1) else card:SetBackdropBorderColor(.35, .35, .4, 1) end
            end
            name:SetFontObject(on and "GameFontNormal" or "GameFontHighlight")
        end)
        p["card_" .. st.value] = card
    end

    -- Left: on/off, combat, size, position.
    local TOP = -170
    Check(p, "Show range", "When you target an enemy.", L, TOP,
        function() return rdb().enabled end, function(v) rdb().enabled = v end)
    Check(p, "Show text", "The yards. Off: only the color.", L, TOP - 26,
        function() return rdb().showText ~= false end, function(v) rdb().showText = v end)
    Check(p, "Show glow", "The soft colored glow around it.", L, TOP - 52,
        function() return rdb().glow ~= false end, function(v) rdb().glow = v end)
    Check(p, "Only in combat", nil, L, TOP - 78,
        function() return rdb().combatOnly end, function(v) rdb().combatOnly = v end)
    Slider(p, "Size", L + 4, TOP - 114, 70, 150, 10,
        function() return math.floor((rdb().scale or 1) * 100 + 0.5) end,
        function(v) rdb().scale = v / 100 end,
        function(v) return v .. "%" end)
    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(120, 22)
    reset:SetPoint("TOPLEFT", L + 4, TOP - 166)
    reset:SetText("Reset position")
    local move = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    move:SetSize(130, 22)
    move:SetPoint("LEFT", reset, "RIGHT", 8, 0)
    move:SetText("Move on screen")
    move:SetScript("OnClick", function()
        -- Close the options so the label (or ring) is free to drag.
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel)
        elseif InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        Range:SetUnlocked(true)
    end)
    reset:SetScript("OnClick", function()
        for _, key in ipairs({ "point", "arcPoint" }) do
            local d = Range.DEFAULTS[key]
            rdb()[key] = { d[1], d[2], d[3], d[4], d[5] }
        end
        Changed()
    end)

    -- Right: your yard ranges and their colors.
    Header(p, "Yard ranges", R, TOP + 4)
    local function pick(row)
        local c = row.color
        local r, g, b = c[1], c[2], c[3]
        local function set(nr, ng, nb) row.color = { nr, ng, nb } Changed() end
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
    -- The yards the game can tell next to a row's end, between its neighbours, going `dir` (-1 / 1).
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
    local MAX_ROWS, ROW = 8, 26
    local rows = {}
    for i = 1, MAX_ROWS do
        local y = TOP - 24 - (i - 1) * ROW
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(260, ROW)
        row:SetPoint("TOPLEFT", R, y)
        row.from = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.from:SetPoint("LEFT", 4, 0)
        row.from:SetWidth(34)
        row.from:SetJustifyH("RIGHT")
        local function arrow(dir)
            local b = CreateFrame("Button", nil, row)
            b:SetSize(20, 20)
            b:SetNormalTexture(PAGE:format(dir < 0 and "Prev" or "Next", "Up"))
            b:SetPushedTexture(PAGE:format(dir < 0 and "Prev" or "Next", "Down"))
            b:SetDisabledTexture(PAGE:format(dir < 0 and "Prev" or "Next", "Disabled"))
            b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
            b:SetScript("OnClick", function()
                local v = nextEdge(i, dir)
                if v then Range.Bands()[i].to = v Changed() end
            end)
            return b
        end
        row.minus = arrow(-1)
        row.minus:SetPoint("LEFT", 44, 0)
        row.to = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        row.to:SetPoint("LEFT", 4, 0)
        row.to:SetWidth(34)
        row.to:SetJustifyH("RIGHT")
        row.plus = arrow(1)
        row.plus:SetPoint("LEFT", 94, 0)
        row.yd = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.yd:SetPoint("LEFT", 118, 0)
        row.yd:SetText("yd")
        row.swatch = CreateFrame("Button", nil, row)
        row.swatch:SetSize(40, 18)
        row.swatch:SetPoint("LEFT", 148, 0)
        local edge = row.swatch:CreateTexture(nil, "BACKGROUND")
        edge:SetAllPoints()
        edge:SetColorTexture(.5, .5, .5)
        row.fill = row.swatch:CreateTexture(nil, "ARTWORK")
        row.fill:SetPoint("TOPLEFT", 1, -1)
        row.fill:SetPoint("BOTTOMRIGHT", -1, 1)
        row.fill:SetColorTexture(1, 1, 1)
        row.swatch:SetScript("OnClick", function() pick(Range.Bands()[i]) end)
        row.del = CreateFrame("Button", nil, row, "UIPanelCloseButton")
        row.del:SetSize(24, 24)
        row.del:SetPoint("LEFT", 196, 0)
        row.del:SetScript("OnClick", function()
            table.remove(Range.Bands(), i)
            Changed()
        end)
        rows[i] = row
    end
    local add = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    add:SetSize(110, 22)
    add:SetText("Add range")
    local function newEdge()
        local bands = Range.Bands()
        local last = bands[#bands - 1] and bands[#bands - 1].to or 0
        for _, e in ipairs(Range.Edges()) do
            if e.yards > last then return e.yards end
        end
    end
    add:SetScript("OnClick", function()
        local v = newEdge()
        if not v then return end
        local bands = Range.Bands()
        local c = bands[#bands].color
        table.insert(bands, #bands, { to = v, color = { c[1], c[2], c[3] } })
        Changed()
    end)
    local resetBands = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    resetBands:SetSize(110, 22)
    resetBands:SetPoint("LEFT", add, "RIGHT", 8, 0)
    resetBands:SetText("Reset ranges")
    resetBands:SetScript("OnClick", function() Range.ResetBands() Changed() end)
    local hint = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", add, "BOTTOMLEFT", 0, -8)
    hint:SetWidth(280)
    hint:SetJustifyH("LEFT")
    hint:SetText("Arrows step to yards the game can tell: 8, 28 and your spells' ranges.")

    OnRefresh(function()
        local bands = Range.Bands()
        local n = math.min(#bands, MAX_ROWS)
        local from = 0
        for i, row in ipairs(rows) do
            local b = i <= n and bands[i]
            if b then
                local last = not b.to
                row.from:SetText(last and "" or (from .. " -"))
                row.to:SetText(last and (from .. "+") or tostring(b.to))
                row.to:ClearAllPoints()
                row.to:SetPoint("LEFT", last and 4 or 64, 0)
                row.to:SetWidth(last and 34 or 30)
                row.to:SetJustifyH(last and "RIGHT" or "CENTER")
                row.minus:SetShown(not last)
                row.plus:SetShown(not last)
                row.minus:SetEnabled(not last and nextEdge(i, -1) ~= nil)
                row.plus:SetEnabled(not last and nextEdge(i, 1) ~= nil)
                row.yd:ClearAllPoints()
                row.yd:SetPoint("LEFT", last and 42 or 118, 0)
                row.fill:SetVertexColor(b.color[1], b.color[2], b.color[3])
                row.del:SetShown(not last and #bands > 2)
                from = b.to or from
            end
            row:SetShown(b and true or false)
        end
        add:ClearAllPoints()
        add:SetPoint("TOPLEFT", R + 4, TOP - 24 - n * ROW - 8)
        add:SetEnabled(#bands < MAX_ROWS and newEdge() ~= nil)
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
    local p = CreateFrame("Frame")
    p.name = "Barrier"
    p:Hide()
    local Barrier = ns.Barrier
    local function bdb() return db().barrier end

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Barrier")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("Outer line: time left. Segments: damage it can still take.")

    local L, R = 16, 330

    -- Which way it curves: two picture cards.
    local CARD_W, CARD_H = 90, 110
    local SIDES = {
        { value = "left", tip = "Curves to the left" },
        { value = "right", tip = "Curves to the right" },
    }
    for i, sd in ipairs(SIDES) do
        local card = CreateFrame("Button", nil, p, BACKDROP_TEMPLATE)
        card:SetSize(CARD_W, CARD_H)
        card:SetPoint("TOPLEFT", L + (i - 1) * (CARD_W + 12), -62)
        if card.SetBackdrop then
            card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
            card:SetBackdropColor(.08, .08, .1, .9)
        end
        card:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        local c = Barrier.DEFAULTS.colors.default
        local n, h = 10, 84
        for k = 1, n do
            local t = (k - 0.5) / n
            local x = Barrier.CurveX(t, sd.value) * 0.6
            local seg = card:CreateTexture(nil, "ARTWORK")
            seg:SetTexture("Interface\\Buttons\\WHITE8x8")
            seg:SetSize(9, h / n - 2)
            seg:SetPoint("CENTER", card, "CENTER", x, (t - 0.5) * h)
            seg:SetVertexColor(c[1], c[2], c[3], k <= 7 and .92 or .25)
            local line = card:CreateTexture(nil, "ARTWORK")
            line:SetTexture("Interface\\Buttons\\WHITE8x8")
            line:SetSize(2, h / n + .5)
            line:SetPoint("CENTER", card, "CENTER", x + (sd.value == "right" and 9 or -9), (t - 0.5) * h)
            line:SetVertexColor(.9, .96, .9, k <= 8 and .9 or 0)
        end
        Tip(card, sd.tip)
        card:SetScript("OnClick", function() bdb().side = sd.value Changed() end)
        OnRefresh(function()
            local on = (bdb().side == "right" and "right" or "left") == sd.value
            if card.SetBackdropBorderColor then
                if on then card:SetBackdropBorderColor(1, .82, 0, 1) else card:SetBackdropBorderColor(.35, .35, .4, 1) end
            end
        end)
    end

    local TOP = -190
    local checks = {}
    Check(p, "Show barrier bar", "While Ice Barrier, Mana Shield, Fire Ward or Frost Ward is up.", L, TOP,
        function() return bdb().enabled end, function(v) bdb().enabled = v end)
    checks[1] = Check(p, "Show number", "Absorb left and the spell icon, under the bar.", L + 20, TOP - 26,
        function() return bdb().showNumber ~= false end, function(v) bdb().showNumber = v end)
    local size = Slider(p, "Size", L + 4, TOP - 62, 70, 150, 10,
        function() return math.floor((bdb().scale or 1) * 100 + 0.5) end,
        function(v) bdb().scale = v / 100 end,
        function(v) return v .. "%" end)
    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(120, 22)
    reset:SetPoint("TOPLEFT", L + 4, TOP - 114)
    reset:SetText("Reset position")
    reset:SetScript("OnClick", function()
        local d = Barrier.DEFAULTS.point
        bdb().point = { d[1], d[2], d[3], d[4], d[5] }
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
        checks[1]:SetUsable(on)
        size:SetUsable(on)
    end)

    -- Right: colors, one row per color, its spells as icons.
    Header(p, "Colors", R, -62)
    local ROWS = {
        { color = "default", ids = { 11426, 1463 } },
        { color = "fire", ids = { 543 } },
        { color = "frost", ids = { 6143 } },
    }
    for i, row in ipairs(ROWS) do
        local y = -88 - (i - 1) * 34
        local x = R
        for _, id in ipairs(row.ids) do
            local b = CreateFrame("Button", nil, p)
            b:SetSize(26, 26)
            b:SetPoint("TOPLEFT", x, y)
            local icon = b:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints()
            local name, tex = Util.SpellNameIcon(id)
            icon:SetTexture(tex)
            Tip(b, name or "")
            x = x + 30
        end
        local sw = CreateFrame("Button", nil, p)
        sw:SetSize(40, 18)
        sw:SetPoint("TOPLEFT", R + 70, y - 4)
        local edge = sw:CreateTexture(nil, "BACKGROUND")
        edge:SetAllPoints()
        edge:SetColorTexture(.5, .5, .5)
        local fill = sw:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
        fill:SetColorTexture(1, 1, 1)
        Tip(sw, "Color", "Click to change.")
        sw:SetScript("OnClick", function() PickColor(bdb().colors[row.color]) end)
        OnRefresh(function()
            local c = bdb().colors[row.color]
            fill:SetVertexColor(c[1], c[2], c[3])
        end)
    end
    local resetColors = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    resetColors:SetSize(110, 22)
    resetColors:SetPoint("TOPLEFT", R, -88 - 3 * 34 - 4)
    resetColors:SetText("Reset colors")
    resetColors:SetScript("OnClick", function()
        for k, c in pairs(Barrier.DEFAULTS.colors) do bdb().colors[k] = { c[1], c[2], c[3] } end
        Changed()
    end)

    p:SetScript("OnShow", function() Barrier:SetPreview(true) RefreshAll() end)
    p:SetScript("OnHide", function() Barrier:SetPreview(false) end)
    return p
end

local qbPanel, rangePanel, barrierPanel

function Options:Init()
    panel = Build()
    qbPanel = BuildQuickBuff()
    rangePanel = BuildRange()
    barrierPanel = BuildBarrier()
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "MageKit")
        if Settings.RegisterCanvasLayoutSubcategory then
            Settings.RegisterCanvasLayoutSubcategory(category, qbPanel, "Quick Buff")
            Settings.RegisterCanvasLayoutSubcategory(category, rangePanel, "Range")
            Settings.RegisterCanvasLayoutSubcategory(category, barrierPanel, "Barrier")
        end
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        InterfaceOptions_AddCategory(qbPanel)
        rangePanel.parent = "MageKit"
        InterfaceOptions_AddCategory(rangePanel)
        barrierPanel.parent = "MageKit"
        InterfaceOptions_AddCategory(barrierPanel)
    end
end

function Options:Refresh()
    if (panel and panel:IsShown()) or (rangePanel and rangePanel:IsShown())
        or (barrierPanel and barrierPanel:IsShown()) then RefreshAll() end
end

function Options:Open()
    if not panel then
        -- never built: MageKit stays off on characters that aren't mages
        Util.Print("MageKit only runs on mages.")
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
