-- MageKit Trade: give water and food, from a strip under the trade window. Pick 1 or 2
-- stacks of each, then click the one button. It always says the next step: conjure, put
-- everything in the trade, accept.
-- Out of combat only: the button casts spells, and the game locks that in combat.
local _, ns = ...
local Util = ns.Util

local Trade = {}
ns.Trade = Trade

-- What was last picked, in stacks.
Trade.DEFAULTS = { enabled = true, stacks = 1, foodStacks = 0 }
-- What it is, for the What's new scroll and the Trade tab. The picture (428x179) sits at
-- the top left of its texture: { texture, width, height, right, bottom }.
Trade.ABOUT = {
    name = "Water and food on the trade window",
    text = "Pick 1 or 2 stacks of each. Then click the button until it is done: conjure, put in, accept.",
    picture = { "Interface\\AddOns\\MageKit\\Media\\NewsTrade", 428, 179, 428 / 512, 179 / 256 },
}
local STACK = 20
local MOST = 2           -- stacks of each
local SLOTS = 6          -- the 7th trade slot is "will not be traded"

-- The level it takes to eat or drink each rank, lowest first (the same for both).
local LEVEL = { 1, 5, 15, 25, 35, 45, 55 }
-- What you can give, left to right. saved: its key in db.trade.
local GOODS = {
    { key = "water", label = "Water", saved = "stacks" },
    { key = "food", label = "Food", saved = "foodStacks" },
}
for _, g in ipairs(GOODS) do
    for _, def in ipairs(ns.Supplies.CONJURE) do if def.key == g.key then g.def = def end end
end
-- (def.items is biggest first)
local function RankItem(g, rank) return g.def.items[#g.def.items - rank + 1] end

local accepted

local function Stacks(g) return math.max(0, math.min(MOST, ns.db.trade[g.saved] or 0)) end

local function On() return ns.db and ns.db.trade and ns.db.trade.enabled end

-- The other person's level, or nil when the game doesn't say. In a trade they are "npc".
local function PartnerLevel()
    local level = UnitLevel("npc")
    if Util.Readable(level) and level and level > 0 then return level end
end

-- What they can use: item id -> rank. Everything when the level is unknown.
local function Usable(g)
    local level, out = PartnerLevel(), {}
    for rank, need in ipairs(LEVEL) do
        if not level or need <= level then out[RankItem(g, rank)] = rank end
    end
    return out
end

-- The best rank you can make that they can use: what the button casts.
local function ConjureSpell(g, usable)
    local best, highest
    for rank, id in ipairs(g.def.spells) do
        if Util.KnowsAny({ id }) then
            highest = rank
            if usable[RankItem(g, rank)] then best = rank end
        end
    end
    if not best then return end
    local id = g.def.spells[best]
    -- Your best rank by name, a lower one by spell id ("Name(Rank N)" doesn't cast).
    return best == highest and Util.SpellNameIcon(id) or id
end

local function Slot(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local i = C_Container.GetContainerItemInfo(bag, slot)
        if i then return i.itemID, i.stackCount, i.isLocked end
    elseif GetContainerItemInfo then
        local _, count, locked, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
        return id, count, locked
    end
end

-- Water (or food) in your bags they can use: stacks free to give (best rank first, then the
-- fullest), how much that is, and how much is locked (already in the trade or on its way).
local function InBags(usable)
    local stacks, free, locked = {}, 0, 0
    local slots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, slots(bag) or 0 do
            local id, count, isLocked = Slot(bag, slot)
            local rank = Util.Readable(id) and id and usable[id]
            if rank then
                count = count or 1
                if isLocked then
                    locked = locked + count
                else
                    free = free + count
                    stacks[#stacks + 1] = { bag = bag, slot = slot, count = count, rank = rank }
                end
            end
        end
    end
    table.sort(stacks, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        if a.count ~= b.count then return a.count > b.count end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return stacks, free, locked
end

-- Your side of the trade: how much of it they can use, and the empty slots.
local function InTrade(usable)
    local n, empty = 0, {}
    for i = 1, SLOTS do
        local link = GetTradePlayerItemLink(i)
        if link then
            local id = tonumber(link:match("item:(%d+)"))
            local _, _, count = GetTradePlayerItemInfo(i)
            if id and usable[id] then n = n + (count or 1) end
        else
            empty[#empty + 1] = i
        end
    end
    return n, empty
end

-- The next step -> { kind, text, goods = { key -> { want, have, done, cant } } }. have: how
-- much is there for them, in the trade and in your bags. kind:
--   "conjure", "put", "accept"   what a click does
--   "wait"                       on its way into the trade, or accepted
--   "off"                        nothing picked, or nothing you can make
function Trade.Next()
    local out = { kind = "off", text = "Pick 1 or 2", goods = {}, put = {} }
    local conjure, moving, done, picked
    for _, g in ipairs(GOODS) do
        local usable, want = Usable(g), Stacks(g) * STACK
        local inside, empty = InTrade(usable)
        local stacks, free, locked = InBags(usable)
        local spell = ConjureSpell(g, usable)
        local a = { want = want, have = math.max(inside, locked) + free }
        out.goods[g.key], out.empty = a, empty
        a.useful = a.have > 0 or spell ~= nil
        picked = picked or want > 0
        if want == 0 then
            -- none of this
        elseif not a.useful then
            a.cant = true
        elseif inside >= want or #empty == 0 then
            a.done, done = true, true
        elseif locked > inside then
            moving = true        -- put in a moment ago, the trade window doesn't show it yet
        elseif free > 0 and (a.have >= want or not spell) then
            out.put[#out.put + 1] = { stacks = stacks, need = want - inside }
        elseif spell then
            conjure = conjure or { g = g, spell = spell }
        else
            a.done, done = true, true      -- all there is
        end
    end
    if accepted then
        out.kind, out.text = "wait", "Waiting"
    elseif moving then
        out.kind, out.text = "wait", "Putting in"
    elseif conjure then
        out.kind, out.text, out.spell = "conjure", "Conjure " .. conjure.g.key, conjure.spell
    elseif #out.put > 0 then
        out.kind, out.text = "put", "Put in"
    elseif done then
        out.kind, out.text = "accept", "Accept"
    elseif picked then
        out.text = "Can't conjure"
    end
    return out
end

-- Whole stacks into the empty slots until the trade holds enough of each.
local function Put(a)
    local pickup = C_Container and C_Container.PickupContainerItem or PickupContainerItem
    local slot = 1
    ClearCursor()
    for _, p in ipairs(a.put) do
        local need = p.need
        for _, s in ipairs(p.stacks) do
            if need <= 0 or not a.empty[slot] then break end
            pickup(s.bag, s.slot)
            ClickTradeButton(a.empty[slot])
            slot, need = slot + 1, need - s.count
        end
    end
    ClearCursor()
end

-- The button casts and presses the game's own Trade button through its secure
-- attributes: an addon can't do either by itself.
local function Arm(b, a)
    local kind = a and a.kind
    b:SetAttribute("type", kind == "conjure" and "spell" or kind == "accept" and "click" or nil)
    b:SetAttribute("spell", kind == "conjure" and a.spell or nil)
    b:SetAttribute("clickbutton", kind == "accept" and TradeFrameTradeButton or nil)
end

local TIPS = {
    conjure = "Click: conjure it for them.",
    put = "Click: put it all in the trade.",
    accept = "Click: accept the trade.",
}

local function Tip(owner, title, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine(title)
    for _, l in ipairs(lines) do GameTooltip:AddLine(l, 1, 1, 1) end
    GameTooltip:Show()
end
local function HideTip() GameTooltip:Hide() end

local function ButtonTip(b)
    local a = b.action
    if not a then HideTip() return end
    local lines = {}
    for _, g in ipairs(GOODS) do
        local x = a.goods[g.key]
        if x.cant then lines[#lines + 1] = g.label .. ": you can't conjure any they can use."
        elseif x.want > 0 then lines[#lines + 1] = g.label .. ": " .. math.min(x.have, x.want) .. " of " .. x.want .. " ready." end
    end
    lines[#lines + 1] = TIPS[a.kind]
    Tip(b, a.text, lines)
end

local PAD, ICON, PICK_W, PICK_H, BUTTON_W, HEIGHT = 9, 30, 24, 18, 124, 48
local STRIP = {
    bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- "1" or "2": click for that many stacks, click the lit one for none.
local function Pick(panel, g, n)
    local p = CreateFrame("Button", nil, panel)
    p:SetSize(PICK_W, PICK_H)
    p.edge = p:CreateTexture(nil, "BACKGROUND")
    p.edge:SetAllPoints()
    p.fill = p:CreateTexture(nil, "BORDER")
    p.fill:SetPoint("TOPLEFT", 1, -1)
    p.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    p.label = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.label:SetPoint("CENTER")
    p.label:SetText(n)
    p:SetScript("OnClick", function()
        if accepted then return end
        ns.db.trade[g.saved] = Stacks(g) ~= n and n or 0
        Trade:Refresh()
    end)
    p:SetScript("OnEnter", function(self)
        Tip(self, g.label .. ": " .. n .. (n == 1 and " stack" or " stacks"), { "Click again for none." })
    end)
    p:SetScript("OnLeave", HideTip)
    return p
end

local function Build()
    local panel = CreateFrame("Frame", "MageKitTradeStrip", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:Hide()
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    if panel.SetBackdrop then
        panel:SetBackdrop(STRIP)
        panel:SetBackdropColor(.14, .13, .12, .97)
        panel:SetBackdropBorderColor(.72, .56, .26, 1)
    end
    Trade.goods = {}
    local x = PAD
    for _, g in ipairs(GOODS) do
        local w = { picks = {} }
        w.icon = panel:CreateTexture(nil, "ARTWORK")
        w.icon:SetSize(ICON, ICON)
        w.icon:SetPoint("LEFT", x, 0)
        w.icon:SetTexture(ns.Supplies.ItemIcon(g.def.items[1]) or 134400)
        w.icon:SetTexCoord(.07, .93, .07, .93)
        x = x + ICON + 5
        for n = 1, MOST do
            w.picks[n] = Pick(panel, g, n)
            w.picks[n]:SetPoint("TOPLEFT", x + (n - 1) * (PICK_W + 3), -8)
        end
        local wide = MOST * (PICK_W + 3) - 3
        w.note = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        w.note:SetPoint("TOP", panel, "TOPLEFT", x + wide / 2, -8 - PICK_H - 3)
        x = x + wide + 12
        Trade.goods[g.key] = w
    end

    local b = CreateFrame("Button", "MageKitTradeButton", panel, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    b:SetSize(BUTTON_W, 28)
    b:SetPoint("LEFT", x, 0)
    panel:SetSize(x + BUTTON_W + PAD, HEIGHT)
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetMotionScriptsWhileDisabled(true)   -- the tooltip also when a click does nothing
    -- The step may have changed since the button was drawn: then this click does
    -- nothing, so it never accepts while it says something else.
    b:SetScript("PreClick", function(self)
        self.run = nil
        if InCombatLockdown() then return end
        local was, now = self.action, Trade.Next()
        local same = was and was.kind == now.kind and was.text == now.text
        self.run = same and now or nil
        Arm(self, self.run)
    end)
    b:SetScript("PostClick", function(self)
        local a = self.run
        self.run = nil
        if a and a.kind == "put" then Put(a) end
        Trade:Refresh()
    end)
    b:SetScript("OnEnter", ButtonTip)
    b:SetScript("OnLeave", HideTip)
    Trade.panel, Trade.button = panel, b
end

local function Draw(a)
    local b = Trade.button
    b.action = a
    Arm(b, a)
    b:SetText(a.text)
    b:SetEnabled(TIPS[a.kind] ~= nil)
    for _, g in ipairs(GOODS) do
        local w, x = Trade.goods[g.key], a.goods[g.key]
        for n, p in ipairs(w.picks) do
            local lit = Stacks(g) == n
            if lit then
                p.edge:SetColorTexture(1, .82, 0)
                p.fill:SetColorTexture(.5, .05, .05)
                p.label:SetTextColor(1, .82, 0)
            else
                p.edge:SetColorTexture(.42, .34, .19)
                p.fill:SetColorTexture(.07, .06, .05)
                p.label:SetTextColor(.75, .68, .5)
            end
            p.lit = lit
        end
        w.icon:SetDesaturated(x.want == 0 or x.cant or false)
        w.note:SetText(x.cant and "can't" or x.done and "in trade" or "stacks")
        if x.cant then w.note:SetTextColor(1, .33, .33)
        elseif x.done then w.note:SetTextColor(.4, 1, .4)
        else w.note:SetTextColor(.6, .6, .6) end
    end
end

-- Taken off the trade window too: while a secure button hangs on it, the game
-- locks the whole window in combat.
function Trade:Hide()
    if InCombatLockdown() or not self.panel then return end
    self.panel:Hide()
    self.panel:ClearAllPoints()
    self.button.action = nil
end

function Trade:Refresh()
    if InCombatLockdown() then return end
    local a = self.open and On() and TradeFrame and TradeFrameTradeButton and Trade.Next()
    -- Nothing you could give them, now or after a conjure: no strip.
    if not a or not (a.goods.water.useful or a.goods.food.useful) then self:Hide() return end
    if not self.panel then Build() end
    Draw(a)
    if not self.panel:IsShown() then
        self.panel:ClearAllPoints()
        self.panel:SetPoint("TOP", TradeFrame, "BOTTOM", 0, -2)
        self.panel:Show()
    end
    if GameTooltip:IsOwned(self.button) then ButtonTip(self.button) end
end

local events = CreateFrame("Frame")
Trade.events = events

function Trade:Create()
    if self.created then return end
    self.created = true
    for _, e in ipairs({ "TRADE_SHOW", "TRADE_CLOSED", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE",
        "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "SPELLS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        pcall(events.RegisterEvent, events, e)
    end
    events:SetScript("OnEvent", function(_, event, arg1)
        if event == "PLAYER_REGEN_DISABLED" then
            Trade:Hide()   -- the last moment secure buttons may be hidden
            return
        elseif event == "TRADE_SHOW" then
            Trade.open, accepted = true, false
        elseif event == "TRADE_CLOSED" then
            Trade.open, accepted = false, false
        elseif event == "TRADE_ACCEPT_UPDATE" then
            accepted = arg1 == 1   -- back to 0 when either side changes something
        end
        Trade:Refresh()
    end)
end

-- Settings changed (or the feature turned off).
function Trade:Apply() self:Refresh() end
