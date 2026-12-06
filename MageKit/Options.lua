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
    local ICON = "Interface\\Icons\\"
    local GOLD = { 1, .82, 0 }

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
        if type(face) == "string" then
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

    -- A. Show: master switch, then what it shows -------------------------------------
    local show = Card(10, -30, 362, 104, ICON .. "INV_Misc_Spyglass_02", "Show", "When and how the range label shows.")
    local on = Toggle(show, 64, ICON .. "INV_Misc_Spyglass_02", "Show range",
        "How far your enemy target is. Click to turn it on or off.",
        function() return rdb().enabled end, function(v) rdb().enabled = v end)
    on:SetPoint("LEFT", 18, -2)
    local bracket = show:CreateTexture(nil, "ARTWORK")
    bracket:SetSize(16, 1)
    bracket:SetPoint("LEFT", on, "RIGHT", 6, 0)
    bracket:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], .6)
    local combat = Toggle(show, 46, ICON .. "Ability_DualWield", "Only in combat",
        "Hidden out of combat.",
        function() return rdb().combatOnly end, function(v) rdb().combatOnly = v end)
    combat:SetPoint("LEFT", on, "RIGHT", 30, 0)
    local yards = Toggle(show, 46, function(t)
        t.text = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t.text:SetPoint("CENTER")
        t.text:SetText("8-30")
        function t:paint(v)
            if v then self.text:SetTextColor(SAMPLE[1], SAMPLE[2], SAMPLE[3]) else self.text:SetTextColor(.45, .45, .5) end
        end
    end, "Show yards", "The distance as text, like 8-30 yd. Off: only the color shows.",
        function() return rdb().showText ~= false end, function(v) rdb().showText = v end)
    yards:SetPoint("LEFT", combat, "RIGHT", 12, 0)
    local glow = Toggle(show, 46, function(t)
        local pill = CreateFrame("Frame", nil, t)
        pill:SetSize(26, 12)
        pill:SetPoint("CENTER")
        local panel = Glass.Panel(pill)
        panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], 12)
        t.halo = Glass.Halo(pill)
        t.halo:SetAllPoints(pill)
        function t:paint(v)
            if v then self.halo:SetColor(SAMPLE[1], SAMPLE[2], SAMPLE[3], .7) else self.halo:SetColor(0, 0, 0, 0) end
        end
    end, "Soft glow", "A soft glow in the distance color around the label.",
        function() return rdb().glow ~= false end, function(v) rdb().glow = v end)
    glow:SetPoint("LEFT", yards, "RIGHT", 12, 0)
    OnRefresh(function()
        local en = rdb().enabled and true or false
        combat:SetUsable(en) yards:SetUsable(en) glow:SetUsable(en)
        bracket:SetAlpha(en and 1 or .3)
    end)
    p.showRange, p.onlyCombat, p.showYards, p.softGlow = on, combat, yards, glow

    -- B. Nova and Cone count ---------------------------------------------------------
    local cc = Card(382, -30, 248, 104, ICON .. "Spell_Frost_FrostNova", "Close range",
        "How many enemies are near you, for Frost Nova and Cone of Cold.")
    local count = Toggle(cc, 0, function(t)
        t:SetSize(140, 64)
        t.parts = {}
        for i, it in ipairs({ { "Spell_Frost_FrostNova", "8", "2" }, { "Spell_Frost_Glacier", "10", "3" } }) do
            local ic = t:CreateTexture(nil, "ARTWORK")
            ic:SetSize(48, 48)
            ic:SetPoint("TOPLEFT", 12 + (i - 1) * 68, -4)
            ic:SetTexture(ICON .. it[1])
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            local yd = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            yd:SetPoint("TOP", ic, "BOTTOM", 0, -1)
            yd:SetText(it[2])
            local badge = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            badge:SetPoint("CENTER", ic, "TOPRIGHT", -4, -4)
            badge:SetText(it[3])
            t.parts[i] = { icon = ic, badge = badge }
        end
        t:SetHeight(72)
        function t:paint(v)
            for _, part in ipairs(self.parts) do
                part.icon:SetDesaturated(not v)
                part.icon:SetAlpha(v and 1 or .55)
                part.badge:SetShown(v)
            end
        end
    end, "Nova and Cone count", "A small label: how many enemies are within Frost Nova range (8 yd) and Cone of Cold range (10 yd, all around you, not only in front). Only shows when at least one is. Reads enemy nameplates.",
        function() return rdb().novaCount end, function(v) rdb().novaCount = v end)
    count:SetPoint("LEFT", 14, -4)
    p.novaCount = count
    -- Shown only while enemy nameplates are off: the count can't see anyone then.
    local warn = Framed(cc, 40)
    warn:SetPoint("LEFT", count, "RIGHT", 14, 6)
    warn:SetFrameColor(false)
    if warn.SetBackdropBorderColor then warn:SetBackdropBorderColor(.9, .35, .3, 1) end
    warn.icon = warn:CreateTexture(nil, "ARTWORK")
    warn.icon:SetPoint("TOPLEFT", 4, -4)
    warn.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    warn.icon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertOther")
    warn.key = warn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    warn.key:SetPoint("TOP", warn, "BOTTOM", 0, -3)
    warn.key:SetText("[V]")
    Tip(warn, "Enemy nameplates are off", "Press V. The count reads enemy nameplates.")
    local function plates()
        if not GetCVarBool then return true end
        local ok, v = pcall(GetCVarBool, "nameplateShowEnemies")
        return not ok or v and true or false
    end
    OnRefresh(function() warn:SetShown(rdb().novaCount and not plates()) end)
    p.plateWarning = warn
    cc:RegisterEvent("CVAR_UPDATE")
    cc:SetScript("OnEvent", function() if p:IsShown() then RefreshAll() end end)

    -- C. Look: style pictures, size, move, reset ------------------------------------
    local look = Card(10, -162, 620, 90, ICON .. "INV_Misc_Gem_Variety_02", "Look", "How it looks and where it sits.")
    for i, st in ipairs(Range.STYLES) do
        local card = Framed(look, 0)
        card:SetSize(112, 68)
        card:SetPoint("LEFT", 16 + (i - 1) * 124, 0)
        if st.value == "text" then
            local pill = CreateFrame("Frame", nil, card)
            pill:SetSize(76, 24)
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
            ring:SetSize(96, 26)
            ring:SetPoint("CENTER", 0, 12)
            ring:SetTexture("Interface\\AddOns\\MageKit\\Media\\Circle")
            ring:SetTexCoord(0, 1, 0.5, 1)
            ring:SetVertexColor(SAMPLE[1], SAMPLE[2], SAMPLE[3])
            local t = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            t:SetPoint("TOP", ring, "BOTTOM", 0, 2)
            t:SetText("8-30")
            t:SetTextColor(SAMPLE[1], SAMPLE[2], SAMPLE[3])
        end
        card:SetScript("OnClick", function() rdb().style = st.value Changed() end)
        Tip(card, st.text, st.value == "text" and "A small label under your character." or "A half ring under your feet, with the yards below it.")
        OnRefresh(function() card:SetFrameColor(Range.Style() == st.value) end)
        p["card_" .. st.value] = card
    end
    local size = Slider(look, "", 290, -22, 70, 150, 10,
        function() return math.floor((rdb().scale or 1) * 100 + 0.5) end,
        function(v) rdb().scale = v / 100 end,
        function(v) return v .. "%" end)
    size:SetWidth(190)
    local small = look:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    small:SetPoint("RIGHT", size, "LEFT", -4, -6)
    small:SetText("A")
    local big = look:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    big:SetPoint("LEFT", size, "RIGHT", 4, -6)
    big:SetText("A")
    size:EnableMouse(true)
    Tip(size, "Size", "How big the label (or ring) is.")
    local move = IconButton(look, 40, "Interface\\CURSOR\\UI-Cursor-Move", "Move on screen",
        "Closes the options. Drag the label (and the count) where you like, then right-click to lock. You can also drag the sample while this page is open.",
        function()
            if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel)
            elseif InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
            Range:SetUnlocked(true)
        end)
    move:SetPoint("RIGHT", -64, 0)
    move.icon:SetTexCoord(0, 1, 0, 1)
    local reset = IconButton(look, 40, ICON .. "INV_Misc_Rune_01", "Reset position", "Back under your character.", function()
        for _, key in ipairs({ "point", "arcPoint", "novaPoint" }) do
            local d = Range.DEFAULTS[key]
            rdb()[key] = { d[1], d[2], d[3], d[4], d[5] }
        end
        Changed()
    end)
    reset:SetPoint("RIGHT", -14, 0)

    -- D. Distance ruler ----------------------------------------------------------------
    local dist = Card(10, -280, 620, 266, ICON .. "Ability_Hunter_SniperShot", "Colors by distance",
        "The label takes the color of the part of this ruler your target is in.")
    local help = Framed(dist, 22)
    help:SetPoint("TOPRIGHT", -10, -10)
    help:SetFrameColor(false)
    help.q = help:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    help.q:SetPoint("CENTER")
    help.q:SetText("?")
    Tip(help, "Colors by distance",
        "Click a part of the ruler: change its color.\n+ on a part: split it in two.\nDrag a gold diamond: move where a part ends (mouse wheel steps it).\nRight-click a diamond: join the two parts.\nSpell icons above show your spells' ranges.\n\nParts can only end where the game can tell the distance: 8 and 28 yd, your spells' ranges and item ranges.")

    local RX, RW, RY, RH = 30, 560, -96, 26      -- the bar inside the card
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
        for _, sp in ipairs(Range.AROUND) do addSpell(sp.id, sp.yards) end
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

    -- Presets: one school icon each, with a strip of its colors under it.
    local presets = {}
    local SCHOOL = { arcane = "Spell_Nature_WispSplode", fire = "Spell_Fire_FlameBolt", frost = "Spell_Frost_FrostBolt02" }
    for i, pr in ipairs(Range.PRESETS) do
        local b = IconButton(dist, 44, ICON .. SCHOOL[pr.key], pr.text, pr.tip .. "\nClick to use it.", function()
            Range.ApplyPreset(pr.key) Changed()
        end)
        b:SetPoint("BOTTOMLEFT", 30 + (i - 1) * 58, 26)
        local w = 40 / #pr.bands
        for j, band in ipairs(pr.bands) do
            local t = b:CreateTexture(nil, "OVERLAY")
            t:SetSize(w, 4)
            t:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 2 + (j - 1) * w, -4)
            t:SetColorTexture(band.color[1], band.color[2], band.color[3], 1)
        end
        presets[i] = b
    end
    p.presets = presets
    local resetBands = IconButton(dist, 32, ICON .. "Spell_Nature_Reincarnation", "Reset colors",
        "Back to blue up to 8 yd, green to 30, red to 35, grey beyond.", function() Range.ResetBands() Changed() end)
    resetBands:SetPoint("BOTTOMLEFT", 30 + #Range.PRESETS * 58 + 12, 32)

    p:SetScript("OnShow", function() Range:SetPreview(true) RefreshAll() end)
    p:SetScript("OnHide", function() Range:SetPreview(false) end)
    return p
end

local qbPanel, rangePanel

function Options:Init()
    panel = Build()
    qbPanel = BuildQuickBuff()
    rangePanel = BuildRange()
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "MageKit")
        if Settings.RegisterCanvasLayoutSubcategory then
            Settings.RegisterCanvasLayoutSubcategory(category, qbPanel, "Quick Buff")
            Settings.RegisterCanvasLayoutSubcategory(category, rangePanel, "Range")
        end
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        InterfaceOptions_AddCategory(qbPanel)
        rangePanel.parent = "MageKit"
        InterfaceOptions_AddCategory(rangePanel)
    end
end

function Options:Refresh()
    if (panel and panel:IsShown()) or (rangePanel and rangePanel:IsShown()) then RefreshAll() end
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
