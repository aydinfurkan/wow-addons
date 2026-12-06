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
    local Range = ns.Range
    local function rdb() return db().range end

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Range")
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("How far your enemy target is. Shift+drag it to move it while this page is open.")

    local L, R = 16, 330
    Header(p, "Show", L, -70)
    Check(p, "Show range", "When you target an enemy.", L, -96,
        function() return rdb().enabled end, function(v) rdb().enabled = v end)
    Radio(p, "Style", L, -124, Range.STYLES,
        function() return Range.Style() end, function(v) rdb().style = v end)
    local opts = {
        Check(p, "Only in combat", nil, L, -170,
            function() return rdb().combatOnly end, function(v) rdb().combatOnly = v end),
        Check(p, "Warn when too close", "0-8 yd, inside Frost Nova.", L, -196,
            function() return rdb().close end, function(v) rdb().close = v end),
        Slider(p, "Size", L + 4, -232, 70, 150, 10,
            function() return math.floor((rdb().scale or 1) * 100 + 0.5) end,
            function(v) rdb().scale = v / 100 end,
            function(v) return v .. "%" end),
    }
    local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    reset:SetSize(120, 22)
    reset:SetPoint("TOPLEFT", L + 4, -284)
    reset:SetText("Reset position")
    reset:SetScript("OnClick", function()
        for _, key in ipairs({ "point", "arcPoint" }) do
            local d = Range.DEFAULTS[key]
            rdb()[key] = { d[1], d[2], d[3], d[4], d[5] }
        end
        Changed()
    end)
    opts[#opts + 1] = { SetUsable = function(_, v) reset:SetEnabled(v) end }
    OnRefresh(function()
        for _, w in ipairs(opts) do w:SetUsable(rdb().enabled and true or false) end
    end)

    -- Colors: click a swatch to pick.
    Header(p, "Colors", R, -70)
    local function pick(key)
        local r, g, b = Range.Color(key)
        local function set(nr, ng, nb)
            rdb().colors[key] = { nr, ng, nb }
            Changed()
        end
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
    for i, c in ipairs(Range.COLOR_KEYS) do
        local y = -96 - (i - 1) * 24
        local sw = CreateFrame("Button", nil, p)
        sw:SetSize(18, 18)
        sw:SetPoint("TOPLEFT", R + 4, y - 2)
        local edge = sw:CreateTexture(nil, "BACKGROUND")
        edge:SetAllPoints()
        edge:SetColorTexture(.5, .5, .5)
        local fill = sw:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
        fill:SetColorTexture(1, 1, 1)
        sw:SetScript("OnClick", function() pick(c.key) end)
        local fs = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        fs:SetPoint("LEFT", sw, "RIGHT", 8, 0)
        fs:SetText(c.text)
        OnRefresh(function() fill:SetVertexColor(Range.Color(c.key)) end)
        p["swatch_" .. c.key] = sw
    end
    local resetColors = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    resetColors:SetSize(120, 22)
    resetColors:SetPoint("TOPLEFT", R + 4, -96 - #Range.COLOR_KEYS * 24 - 4)
    resetColors:SetText("Reset colors")
    resetColors:SetScript("OnClick", function() wipe(rdb().colors) Changed() end)

    -- Yard bands: which of your spells set the edges, with their real range.
    local bandsY = -96 - #Range.COLOR_KEYS * 24 - 44
    Header(p, "Yard bands", R, bandsY)
    local rows = {}
    for i = 1, #Range.SPELLS do
        local cb = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("TOPLEFT", R, bandsY - 26 - (i - 1) * 24)
        cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb:SetHitRectInsets(0, -160, 0, 0)
        cb:SetScript("OnClick", function(self)
            rdb().skip[self.spell] = (not self:GetChecked()) or nil
            Changed()
        end)
        rows[i] = cb
    end
    OnRefresh(function()
        local known = Range.KnownSpells()
        for i, cb in ipairs(rows) do
            local s = known[i]
            if s then
                cb.spell = s.id
                cb.label:SetText(s.name .. "  |cff9c96aa" .. s.yards .. " yd|r")
                cb:SetChecked(not rdb().skip[s.id])
            end
            cb:SetShown(s ~= nil)
        end
    end)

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
